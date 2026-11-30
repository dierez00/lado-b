import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lado_b/core/network/api_client.dart';
import 'package:lado_b/features/accounts/account_repository.dart';
import 'package:lado_b/features/accounts/session_controller.dart';
import 'package:lado_b/features/accounts/session_store.dart';
import 'package:lado_b/features/catalog/catalog_repository.dart';
import 'package:lado_b/features/discovery/discovery_repository.dart';
import 'package:lado_b/features/discovery/frequency_view.dart';
import 'package:lado_b/features/discovery/live_radio.dart';
import 'package:lado_b/features/discovery/on_air_view.dart';
import 'package:lado_b/features/discovery/radio_playback.dart';
import 'package:material_ui/material_ui.dart';

final _origin = Uri.parse('https://example.invalid');
const _orbital = RadioStation(
  1,
  'Orbital Signal',
  '88.7',
  'Edge of the signal',
  Genre(5, 'Science fiction'),
);
const _intro = RadioSegment(
  id: 11,
  position: 1,
  title: 'Signal acquired',
  transcript: 'Listen to the story.',
  assetKey: 'orbital-intro',
  movie: null,
  soundtrack: null,
);

class _FakeAudio implements RadioAudio {
  final assets = <String>[];
  var plays = 0;
  var pauses = 0;
  var stops = 0;
  bool closed = false;
  bool failLoad = false;
  Completer<void>? holdLoad;
  Completer<void>? _completion;

  @override
  Future<void> load(String asset) async {
    assets.add(asset);
    if (failLoad) throw StateError('Broken audio');
    await holdLoad?.future;
  }

  @override
  Future<void> play() {
    plays++;
    return (_completion = Completer<void>()).future;
  }

  void _finish() {
    if (_completion case final pending? when !pending.isCompleted) {
      pending.complete();
    }
  }

  @override
  Future<void> pause() async {
    pauses++;
    _finish();
  }

  @override
  Future<void> stop() async {
    stops++;
    _finish();
  }

  @override
  Future<void> dispose() async => closed = true;
}

class _NoLive implements LiveAudio {
  @override
  Stream<LiveSignal> get signals => const Stream.empty();
  @override
  Stream<String?> get icyTitles => const Stream.empty();
  @override
  Stream<int> get skips => const Stream.empty();
  @override
  Future<void> start(
    Uri url, {
    required String title,
    required String provider,
    LiveTrack? previous,
    LiveTrack? next,
  }) async {}
  @override
  Future<void> stop() async {}
}

class _MemoryStore implements SessionStore {
  _MemoryStore(this.token);
  String? token;
  @override
  Future<void> clear() async => token = null;
  @override
  Future<String?> read() async => token;
  @override
  Future<void> write(String token) async => this.token = token;
}

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status);

Map<String, dynamic> _station(int id, String name, String fm) => {
  'id': id,
  'name': name,
  'frequency': fm,
  'tagline': 'Fictional cinema radio',
  'genre': {'id': 5, 'name': 'Science fiction'},
};

Map<String, dynamic> _segment(
  int id,
  String title,
  String? asset,
  String transcript, {
  int? movieId,
}) => {
  'id': id,
  'position': 1,
  'title': title,
  'transcript': transcript,
  'assetKey': asset,
  'movie': movieId == null ? null : {'id': movieId, 'title': 'Fallback film'},
  'soundtrack': null,
};

Map<String, dynamic> _account(int id) => {
  'id': id,
  'email': 'member$id@example.invalid',
  'displayName': 'Member $id',
  'role': 'member',
  'preferredGenreIds': <int>[],
};

Map<String, dynamic> _result(String name, {String? reason}) => {
  'data': {
    'mode': reason == null ? 'popular' : 'personalized',
    'items': [
      {
        'movie': {
          'id': 19,
          'title': name,
          'genres': <Object>[],
          'source': 'local',
        },
        'reason': reason == null ? null : {'text': reason},
      },
    ],
  },
};

void _viewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  testWidgets(
    'radio never autoplays and preserves a film link when its audio is unavailable',
    (tester) async {
      _viewport(tester);
      final audio = _FakeAudio();
      int? openedMovie;
      final client = MockClient(
        (request) async => switch (request.url.path) {
          '/radio/stations' => _json({
            'data': [
              _station(1, 'Orbital Signal', '88.7'),
              _station(2, 'After Dark', '94.3'),
            ],
          }),
          '/radio/stations/1/program' => _json({
            'data': {
              'segments': [
                _segment(
                  11,
                  'Signal acquired',
                  'orbital-intro',
                  'Listen to the story.',
                ),
                _segment(
                  12,
                  'Transcript only',
                  '../../unexpected.wav',
                  'Read this fallback.',
                  movieId: 98,
                ),
              ],
            },
          }),
          '/radio/stations/2/program' => _json({
            'data': {
              'segments': [
                _segment(
                  13,
                  'The line stays open',
                  'after-dark-intro',
                  'A new station.',
                ),
              ],
            },
          }),
          _ => throw StateError('Unexpected route ${request.url.path}'),
        },
      );
      addTearDown(client.close);
      final discovery = DiscoveryRepository(ApiClient(client, _origin));
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                OnAirView(
                  repository: discovery,
                  live: LiveRadio(audio: _NoLive(), clips: audio),
                  onMovie: (id) => openedMovie = id,
                  onFrequency: (_) {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(audio.plays, 0);
      expect(audio.assets, isEmpty);
      expect(find.text('Play introduction'), findsOneWidget);
      expect(find.text('Read this fallback.'), findsOneWidget);

      await tester.ensureVisible(find.text('Open Fallback film'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open Fallback film'));
      await tester.pumpAndSettle();
      expect(openedMovie, 98);
      expect(audio.assets, isEmpty);

      await tester.ensureVisible(find.text('Play introduction'));
      await tester.tap(find.text('Play introduction'));
      await tester.pumpAndSettle();
      expect(audio.assets, ['assets/radio/orbital-intro.wav']);
      expect(audio.plays, 1);
      expect(find.text('Pause introduction'), findsOneWidget);
      final stopsBeforeSwitch = audio.stops;
      final destination = find.widgetWithText(ChoiceChip, 'After Dark');
      await tester.ensureVisible(destination);
      await tester.tap(destination);
      await tester.pumpAndSettle();
      expect(audio.stops, greaterThan(stopsBeforeSwitch));
      expect(audio.plays, 1);
      expect(find.text('A new station.'), findsOneWidget);

      await tester.tap(find.text('Play introduction'));
      await tester.pumpAndSettle();
      final stopsBeforeLeaving = audio.stops;
      await tester.pumpWidget(const MaterialApp(home: Text('Left the tab')));
      await tester.pumpAndSettle();
      expect(audio.stops, greaterThan(stopsBeforeLeaving));
      expect(audio.closed, true);
    },
  );

  test('retunes during an asset load without starting a stale clip and supports a retry', () async {
    final audio = _FakeAudio()..holdLoad = Completer<void>();
    final playback = RadioPlayback(audio);
    playback.toggle(_intro);
    await Future<void>.delayed(Duration.zero);
    expect(audio.assets, ['assets/radio/orbital-intro.wav']);
    playback.silence();
    audio.holdLoad!.complete();
    await Future<void>.delayed(Duration.zero);
    expect(audio.plays, 0);
    expect(playback.state, RadioState.idle);

    audio.failLoad = true;
    playback.toggle(_intro);
    await Future<void>.delayed(Duration.zero);
    expect(audio.plays, 0);
    expect(playback.state, RadioState.failed);
    audio.failLoad = false;
    playback.toggle(_intro);
    await Future<void>.delayed(Duration.zero);
    expect(audio.plays, 1);
    expect(playback.state, RadioState.playing);
    playback.toggle(_intro);
    await Future<void>.delayed(Duration.zero);
    expect(audio.pauses, 1);
    expect(playback.state, RadioState.paused);
    playback.dispose();
    await Future<void>.delayed(Duration.zero);
    expect(audio.closed, true);
  });

  testWidgets(
    'station recommendations never display a stale result from another account',
    (tester) async {
      _viewport(tester);
      final previous = Completer<http.Response>();
      final requests = <(String?, String?)>[];
      final client = MockClient(
        (request) async => switch (request.url.path) {
          '/users/me' => _json({'data': _account(1)}),
          '/auth/logout' => http.Response('', 204),
          '/auth/login' => _json({
            'data': {'account': _account(2), 'token': 'fresh'},
          }),
          '/recommendations' => () {
            final auth = request.headers['authorization'];
            requests.add((auth, request.url.queryParameters['stationId']));
            if (auth == 'Bearer old') {
              return previous.future;
            }
            return Future.value(_json(_result('Movie for the second member')));
          }(),
          _ => throw StateError('Unexpected route ${request.url.path}'),
        },
      );
      addTearDown(client.close);
      final api = ApiClient(client, _origin);
      final session = SessionController(
        AccountRepository(api),
        _MemoryStore('old'),
      );
      addTearDown(session.dispose);
      await tester.runAsync(session.restore);
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                FrequencyView(
                  repository: DiscoveryRepository(api),
                  session: session,
                  station: _orbital,
                  onMovie: (_) async {},
                  onPreferences: () {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      unawaited(() async {
        await session.signOut();
        await session.authenticate(
          email: 'member2@example.invalid',
          password: 'new',
        );
      }());
      await tester.pumpAndSettle();
      expect(session.account?.id, 2);
      expect(requests, [('Bearer old', '1'), ('Bearer fresh', '1')]);
      expect(find.text('Popular picks'), findsOneWidget);
      expect(find.text('Movie for the second member'), findsOneWidget);
      previous.complete(
        _json(_result('Old member movie', reason: 'An old preference.')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Old member movie'), findsNothing);
      expect(find.text('An old preference.'), findsNothing);
    },
  );

  testWidgets('recommendations refresh after returning from a movie detail', (
    tester,
  ) async {
    _viewport(tester);
    var calls = 0;
    final client = MockClient(
      (request) async => switch (request.url.path) {
        '/users/me' => _json({'data': _account(1)}),
        '/recommendations' => _json(
          _result(++calls == 1 ? 'Saved during detail' : 'Next eligible pick'),
        ),
        _ => throw StateError('Unexpected route ${request.url.path}'),
      },
    );
    addTearDown(client.close);
    final api = ApiClient(client, _origin);
    final session = SessionController(
      AccountRepository(api),
      _MemoryStore('old'),
    );
    addTearDown(session.dispose);
    await tester.runAsync(session.restore);
    final detail = Completer<void>();
    final opened = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              FrequencyView(
                repository: DiscoveryRepository(api),
                session: session,
                onMovie: (id) {
                  opened.add(id);
                  return detail.future;
                },
                onPreferences: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Saved during detail'));
    await tester.pump();
    expect(opened, hasLength(1));
    expect(calls, 1);
    detail.complete();
    await tester.pumpAndSettle();
    expect(calls, 2);
    expect(find.text('Saved during detail'), findsNothing);
    expect(find.text('Next eligible pick'), findsOneWidget);
  });
}
