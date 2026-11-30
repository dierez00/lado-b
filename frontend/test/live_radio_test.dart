import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:lado_b/app.dart';
import 'package:lado_b/features/catalog/catalog_repository.dart';
import 'package:lado_b/features/discovery/discovery_repository.dart';
import 'package:lado_b/features/discovery/live_radio.dart';
import 'package:lado_b/features/discovery/mini_player.dart';
import 'package:lado_b/features/discovery/on_air_view.dart';
import 'package:lado_b/features/discovery/radio_playback.dart';
import 'package:lado_b/features/readiness/health_repository.dart';
import 'package:material_ui/material_ui.dart';

const _short = Duration(milliseconds: 30);

RadioStream _stream(String name) => RadioStream(
  provider: 'Provider $name',
  streamUrl: 'https://$name.example.invalid/live',
  homepageUrl: 'https://$name.example.invalid/',
);

RadioStation _station(int id, String name, List<String> streams) =>
    RadioStation(
      id,
      name,
      '88.$id',
      'Fictional station',
      const Genre(5, 'Science fiction'),
      streams: [for (final stream in streams) _stream(stream)],
    );

enum _Mode { ok, fail, hang }

class _FakeLive implements LiveAudio {
  final modes = <String, _Mode>{};
  final started = <String>[];
  final titles = <String>[];
  var stops = 0;
  final signalController = StreamController<LiveSignal>.broadcast();
  final titleController = StreamController<String?>.broadcast();

  @override
  Stream<LiveSignal> get signals => signalController.stream;
  @override
  Stream<String?> get icyTitles => titleController.stream;
  final skipController = StreamController<int>.broadcast();
  @override
  Stream<int> get skips => skipController.stream;
  final neighbours = <String>[];

  @override
  Future<void> start(
    Uri url, {
    required String title,
    required String provider,
    LiveTrack? previous,
    LiveTrack? next,
  }) async {
    neighbours.add('${previous?.title} | ${next?.title}');
    started.add(url.host.split('.').first);
    titles.add('$title | $provider');
    switch (modes[url.host.split('.').first] ?? _Mode.ok) {
      case _Mode.ok:
        return;
      case _Mode.fail:
        throw StateError('Unreachable stream');
      case _Mode.hang:
        await Completer<void>().future;
    }
  }

  @override
  Future<void> stop() async => stops++;
}

class _FakeClips implements RadioAudio {
  @override
  Future<void> load(String asset) async {}
  @override
  Future<void> play() => Completer<void>().future;
  @override
  Future<void> pause() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
}

class _Permission implements NotificationPermission {
  var requests = 0;
  @override
  Future<void> request() async => requests++;
}

LiveRadio _radio(_FakeLive audio, [NotificationPermission? permission]) =>
    LiveRadio(
      audio: audio,
      clips: _FakeClips(),
      permission: permission,
      timeout: _short,
    );

Future<void> _settle() =>
    Future<void>.delayed(const Duration(milliseconds: 90));

class _Health implements HealthRepository {
  @override
  Future<bool> isReady() async => true;
}

void _viewport(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 1200);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  test('fails over in priority order past an error and a stall', () async {
    final audio = _FakeLive()
      ..modes['a'] = _Mode.fail
      ..modes['b'] = _Mode.hang;
    final radio = _radio(audio);
    addTearDown(radio.dispose);
    final permission = _Permission();
    final withPermission = _radio(audio, permission);
    addTearDown(withPermission.dispose);

    await radio.tune(_station(1, 'Orbital', ['a', 'b', 'c']));
    expect(audio.started, ['a', 'b', 'c']);
    expect(radio.state, LiveState.live);
    expect(radio.stream?.provider, 'Provider c');
    expect(audio.titles.last, 'Orbital | Provider c');

    await withPermission.tune(_station(1, 'Orbital', ['c']));
    expect(permission.requests, 1);
  });

  test(
    'shows an error when every stream fails and retries from the first',
    () async {
      final audio = _FakeLive()
        ..modes['a'] = _Mode.fail
        ..modes['b'] = _Mode.fail;
      final radio = _radio(audio);
      addTearDown(radio.dispose);

      await radio.tune(_station(1, 'Orbital', ['a', 'b']));
      expect(radio.state, LiveState.error);
      expect(audio.started, ['a', 'b']);
      expect(audio.stops, 1, reason: 'a failed session releases the player');

      audio.modes['a'] = _Mode.ok;
      await radio.retry();
      expect(audio.started, ['a', 'b', 'a']);
      expect(radio.state, LiveState.live);

      await radio.tune(_station(2, 'Empty', []));
      expect(radio.state, LiveState.error);
    },
  );

  test('fails over when a live stream errors or stalls', () async {
    final audio = _FakeLive();
    final radio = _radio(audio);
    addTearDown(radio.dispose);
    await radio.tune(_station(1, 'Orbital', ['a', 'b', 'c']));
    expect(audio.started, ['a']);

    audio.signalController.add(LiveSignal.failed);
    await _settle();
    expect(audio.started, ['a', 'b']);
    expect(radio.state, LiveState.live);

    audio.signalController.add(LiveSignal.buffering);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    audio.signalController.add(LiveSignal.ready);
    await _settle();
    expect(audio.started, ['a', 'b'], reason: 'a short rebuffer is tolerated');

    audio.signalController.add(LiveSignal.buffering);
    await _settle();
    expect(audio.started, ['a', 'b', 'c']);

    audio.signalController.add(LiveSignal.failed);
    await _settle();
    expect(radio.state, LiveState.error, reason: 'no stream is left');
  });

  test(
    'tracks now playing from ICY titles and falls back to the station name',
    () async {
      final audio = _FakeLive();
      final radio = _radio(audio);
      addTearDown(radio.dispose);
      await radio.tune(_station(1, 'Orbital', ['a']));
      expect(radio.nowPlaying, isNull);
      audio.titleController.add('  Artist - Track  ');
      await _settle();
      expect(radio.nowPlaying, 'Artist - Track');
      audio.titleController.add('');
      await _settle();
      expect(radio.nowPlaying, isNull);
    },
  );

  test(
    'stop releases the player and a pause from outside ends the session',
    () async {
      final audio = _FakeLive();
      final radio = _radio(audio);
      addTearDown(radio.dispose);
      await radio.tune(_station(1, 'Orbital', ['a']));
      await radio.stop();
      expect(radio.state, LiveState.idle);
      expect(radio.station, isNull);
      expect(audio.stops, 1);

      await radio.tune(_station(1, 'Orbital', ['a']));
      audio.signalController.add(LiveSignal.halted);
      await _settle();
      expect(radio.state, LiveState.idle);
      expect(audio.stops, 2);
    },
  );

  test(
    'a newer tune supersedes a connection that is still in progress',
    () async {
      final audio = _FakeLive()..modes['slow'] = _Mode.hang;
      final radio = LiveRadio(
        audio: audio,
        clips: _FakeClips(),
        timeout: const Duration(seconds: 5),
      );
      addTearDown(radio.dispose);
      unawaited(radio.tune(_station(1, 'Slow', ['slow'])));
      await Future<void>.delayed(Duration.zero);
      await radio.tune(_station(2, 'Fast', ['fast']));
      expect(audio.started, ['slow', 'fast']);
      expect(radio.station?.name, 'Fast');
      expect(radio.state, LiveState.live);
    },
  );

  test('parses streams and ignores non-HTTPS ones', () {
    final station = RadioStation.fromJson({
      'id': 1,
      'name': 'Orbital',
      'frequency': '88.7',
      'tagline': 'Fictional',
      'genre': {'id': 5, 'name': 'Science fiction'},
      'streams': [
        {
          'provider': 'Safe',
          'streamUrl': 'https://a.example.invalid/live',
          'homepageUrl': 'https://a.example.invalid/',
        },
        {
          'provider': 'Plain',
          'streamUrl': 'http://b.example.invalid/live',
          'homepageUrl': 'http://b.example.invalid/',
        },
      ],
    });
    expect(station.streams.map((stream) => stream.provider), ['Safe']);
  });

  testWidgets(
    'ON AIR shows state, attribution and now playing, and retunes on a station switch',
    (tester) async {
      _viewport(tester);
      final audio = _FakeLive();
      final radio = _radio(audio);
      addTearDown(radio.dispose);
      final opened = <Uri>[];
      final stations = [
        _station(1, 'Orbital Signal', ['a', 'b']),
        _station(2, 'After Dark', ['c']),
      ];
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                OnAirView(
                  repository: _Stations(stations),
                  live: radio,
                  openLink: (uri) async {
                    opened.add(uri);
                    return true;
                  },
                  onMovie: (_) {},
                  onFrequency: (_) {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(audio.started, isEmpty, reason: 'opening the tab never autoplays');
      expect(find.text('Streaming Provider a'), findsOneWidget);

      await tester.tap(find.text('Listen live'));
      await tester.pumpAndSettle();
      expect(audio.started, ['a']);
      expect(find.text('LIVE'), findsOneWidget);
      expect(find.text('Now playing: Orbital Signal'), findsOneWidget);
      audio.titleController.add('Fictional Artist - Fictional Track');
      await tester.pumpAndSettle();
      expect(
        find.text('Now playing: Fictional Artist - Fictional Track'),
        findsOneWidget,
      );

      await tester.tap(find.text('Visit Provider a'));
      expect(opened, [Uri.parse('https://a.example.invalid/')]);

      final other = find.widgetWithText(ChoiceChip, 'After Dark');
      await tester.ensureVisible(other);
      await tester.tap(other);
      await tester.pumpAndSettle();
      expect(audio.started, ['a', 'c'], reason: 'switching retunes');
      expect(radio.station?.id, 2);
      expect(find.text('Streaming Provider c'), findsOneWidget);

      await tester.tap(find.text('Stop'));
      await tester.pumpAndSettle();
      expect(radio.state, LiveState.idle);
      expect(find.text('Listen live'), findsOneWidget);
    },
  );

  testWidgets('ON AIR offers Retry after every stream fails', (tester) async {
    _viewport(tester);
    final audio = _FakeLive()..modes['a'] = _Mode.fail;
    final radio = _radio(audio);
    addTearDown(radio.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              OnAirView(
                repository: _Stations([
                  _station(1, 'Orbital Signal', ['a']),
                ]),
                live: radio,
                onMovie: (_) {},
                onFrequency: (_) {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Listen live'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Could not play this station'), findsWidgets);
    audio.modes['a'] = _Mode.ok;
    await tester.tap(find.widgetWithText(FilledButton, 'Retry'));
    await tester.pumpAndSettle();
    expect(find.text('LIVE'), findsOneWidget);
  });

  testWidgets(
    'the mini player stays above the navigation on every tab and stops the radio',
    (tester) async {
      _viewport(tester);
      final audio = _FakeLive();
      final radio = _radio(audio);
      addTearDown(radio.dispose);
      await tester.pumpWidget(
        LadoBApp(healthRepository: _Health(), liveRadio: radio),
      );
      await tester.pumpAndSettle();
      expect(find.byType(MiniPlayer), findsOneWidget);
      expect(find.text('Stop radio'), findsNothing, reason: 'hidden when idle');

      await radio.tune(_station(1, 'Orbital Signal', ['a']));
      await tester.pumpAndSettle();
      expect(find.text('Orbital Signal · 88.1 FM'), findsOneWidget);
      expect(find.text('Streaming Provider a'), findsOneWidget);
      final player = tester.getTopLeft(find.byType(MiniPlayer)).dy;
      final bar = tester.getTopLeft(find.byType(NavigationBar)).dy;
      expect(player, lessThan(bar));

      await tester.tap(find.text('Movies').last);
      await tester.pumpAndSettle();
      expect(find.text('Orbital Signal · 88.1 FM'), findsOneWidget);

      await tester.tap(find.byTooltip('Stop radio'));
      await tester.pumpAndSettle();
      expect(find.text('Orbital Signal · 88.1 FM'), findsNothing);
      expect(audio.stops, 1);
    },
  );
}

class _Stations implements DiscoveryRepository {
  _Stations(this.items);
  final List<RadioStation> items;

  @override
  Future<List<RadioStation>> stations() async => items;

  @override
  Future<List<RadioSegment>> program(int stationId) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
