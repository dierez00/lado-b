import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lado_b/core/network/api_client.dart';
import 'package:lado_b/features/accounts/account_repository.dart';
import 'package:lado_b/features/accounts/session_controller.dart';
import 'package:lado_b/features/accounts/session_store.dart';
import 'package:lado_b/features/catalog/catalog_controller.dart';
import 'package:lado_b/features/catalog/catalog_repository.dart';
import 'package:lado_b/features/catalog/catalog_view.dart';
import 'package:lado_b/features/cinema/cinema_pages.dart';
import 'package:lado_b/features/cinema/cinema_repository.dart';
import 'package:lado_b/features/discovery/discovery_repository.dart';
import 'package:lado_b/features/discovery/live_radio.dart';
import 'package:lado_b/features/discovery/on_air_view.dart';
import 'package:lado_b/features/discovery/radio_playback.dart';
import 'package:material_ui/material_ui.dart';

final _origin = Uri.parse('https://example.invalid');
const _offline = 'You seem to be offline. Check your connection and try again.';

class _Store implements SessionStore {
  @override
  Future<String?> read() async => null;
  @override
  Future<void> write(String token) async {}
  @override
  Future<void> clear() async {}
}

class _Audio implements RadioAudio {
  @override
  Future<void> load(String asset) async {}
  @override
  Future<void> play() async {}
  @override
  Future<void> pause() async {}
  @override
  Future<void> stop() async {}
  @override
  Future<void> dispose() async {}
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

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status);

Map<String, Object?> _movie(int id, String title) => {
  'id': id,
  'title': title,
  'synopsis': 'Synopsis of $title.',
  'classification': null,
  'runtimeMinutes': null,
  'releaseYear': 1975,
  'releaseDate': null,
  'posterUrl': null,
  'trailerUrl': null,
  'catalogRating': null,
  'daysUntilRelease': null,
  'genres': <Object>[],
  'source': 'tmdb',
};

Map<String, Object?> _suggestion(int? id, int tmdbId, String title) => {
  'id': id,
  'tmdbId': tmdbId,
  'title': title,
  'synopsis': null,
  'releaseYear': 1975,
  'posterUrl': null,
  'catalogRating': null,
  'source': 'tmdb',
};

Map<String, Object?> _showtime(int id) => {
  'id': id,
  'movieId': 5,
  'movieTitle': 'Signal at Midnight',
  'roomId': 10,
  'roomName': 'Auditorium 1',
  'cinemaId': 3,
  'cinemaName': 'Lumen Cinema',
  'timeZone': 'America/Monterrey',
  'startsAt': '2030-06-06T01:00:00.000Z',
  'localDate': '2030-06-05',
  'localTime': '19:00',
  'published': true,
};

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

ApiClient _api(
  WidgetTester tester,
  Future<http.Response> Function(http.Request) handler,
) {
  final client = MockClient(handler);
  addTearDown(client.close);
  return ApiClient(client, _origin);
}

Future<CatalogRepository> _catalog(
  WidgetTester tester,
  Future<http.Response> Function(http.Request) handler,
) async {
  final repository = CatalogRepository(_api(tester, handler));
  final controller = CatalogController(repository);
  addTearDown(controller.dispose);
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: SingleChildScrollView(
          child: CatalogView(controller: controller, repository: repository),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return repository;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  group('hybrid search', () {
    Future<http.Response> Function(http.Request) server({
      required List<Map<String, Object?>>? suggestions,
      required void Function(http.Request) onImport,
      int importStatus = 200,
    }) =>
        (request) async => switch ((request.method, request.url.path)) {
          ('GET', '/genres') => _json({'data': <Object>[]}),
          ('GET', '/movies/search') => _json({
            'data': [_movie(1, 'Local film')],
            'meta': {'total': 1},
            'suggestions': ?suggestions,
          }),
          ('GET', '/movies/77') => _json({'data': _movie(77, 'Stored film')}),
          ('GET', '/movies/55') => _json({'data': _movie(55, 'Imported film')}),
          ('POST', '/movies/import') => () {
            onImport(request);
            return importStatus == 200
                ? _json({'data': _movie(55, 'Imported film')})
                : _json({
                    'error': {'code': 'CATALOG_UNAVAILABLE', 'message': 'x'},
                  }, importStatus);
          }(),
          _ => _json({}, 404),
        };

    testWidgets('lists suggestions and opens a stored one by id', (
      tester,
    ) async {
      _phone(tester);
      await _catalog(
        tester,
        server(
          suggestions: [
            _suggestion(77, 100, 'Stored film'),
            _suggestion(null, 200, 'Imported film'),
          ],
          onImport: (_) => fail('A stored film must not be imported'),
        ),
      );
      expect(find.text('More from TMDB'), findsOneWidget);
      expect(find.text('Local film'), findsOneWidget);
      await _tap(tester, find.text('Stored film'));
      expect(find.text('Synopsis of Stored film.'), findsOneWidget);
    });

    testWidgets('imports an unstored suggestion before opening it', (
      tester,
    ) async {
      _phone(tester);
      Object? body;
      await _catalog(
        tester,
        server(
          suggestions: [_suggestion(null, 200, 'Imported film')],
          onImport: (request) => body = jsonDecode(request.body),
        ),
      );
      await _tap(tester, find.text('Imported film'));
      expect(body, {'tmdbId': 200});
      expect(find.text('Synopsis of Imported film.'), findsOneWidget);
    });

    for (final (status, message) in [
      (404, 'This film is no longer available on TMDB.'),
      (429, 'Too many imports. Wait a minute and try again.'),
      (503, 'TMDB is unavailable right now. Try again later.'),
    ]) {
      testWidgets('an import $status shows a message and stays on the list', (
        tester,
      ) async {
        _phone(tester);
        await _catalog(
          tester,
          server(
            suggestions: [_suggestion(null, 200, 'Imported film')],
            onImport: (_) {},
            importStatus: status,
          ),
        );
        await _tap(tester, find.text('Imported film'));
        expect(find.text(message), findsOneWidget);
        expect(find.text('Movie details'), findsNothing);
        expect(find.text('More from TMDB'), findsOneWidget);
      });
    }

    testWidgets('skips a malformed suggestion and keeps the search', (
      tester,
    ) async {
      _phone(tester);
      await _catalog(
        tester,
        server(
          suggestions: [
            {'id': null, 'title': 'No TMDB id'},
            _suggestion(null, 200, 'Imported film'),
          ],
          onImport: (_) {},
        ),
      );
      expect(find.text('Local film'), findsOneWidget);
      expect(find.text('Imported film'), findsOneWidget);
      expect(find.text('No TMDB id'), findsNothing);
    });

    testWidgets('no section when the server sends no suggestions', (
      tester,
    ) async {
      _phone(tester);
      await _catalog(tester, server(suggestions: null, onImport: (_) {}));
      expect(find.text('Local film'), findsOneWidget);
      expect(find.text('More from TMDB'), findsNothing);
    });
  });

  group('offline states', () {
    testWidgets('catalog offers a retry that recovers', (tester) async {
      _phone(tester);
      var online = false;
      await _catalog(tester, (request) async {
        if (request.url.path == '/genres') return _json({'data': <Object>[]});
        if (!online) throw http.ClientException('down');
        return _json({
          'data': [_movie(1, 'Local film')],
          'meta': {'total': 1},
        });
      });
      expect(find.text(_offline), findsOneWidget);
      online = true;
      await _tap(tester, find.text('Try again'));
      expect(find.text('Local film'), findsOneWidget);
      expect(find.text(_offline), findsNothing);
    });

    testWidgets('a failed "load more" keeps the loaded movies', (tester) async {
      _phone(tester);
      var moreWorks = false;
      await _catalog(tester, (request) async {
        if (request.url.path == '/genres') return _json({'data': <Object>[]});
        if (request.url.queryParameters['page'] == '2') {
          if (!moreWorks) throw http.ClientException('down');
          return _json({
            'data': [_movie(2, 'Second film')],
            'meta': {'total': 2},
          });
        }
        return _json({
          'data': [_movie(1, 'First film')],
          'meta': {'total': 2},
        });
      });
      await _tap(tester, find.text('Load more movies'));
      expect(find.text('First film'), findsOneWidget);
      expect(find.text(_offline), findsOneWidget);
      moreWorks = true;
      await _tap(tester, find.text('Try again'));
      expect(find.text('First film'), findsOneWidget);
      expect(find.text('Second film'), findsOneWidget);
    });

    testWidgets('movie details show the message and retry', (tester) async {
      _phone(tester);
      var online = false;
      final repository = CatalogRepository(
        _api(tester, (request) async {
          if (!online) throw http.ClientException('down');
          return _json({'data': _movie(9, 'Late film')});
        }),
      );
      await tester.pumpWidget(
        MaterialApp(home: MovieDetail(movieId: 9, repository: repository)),
      );
      await tester.pumpAndSettle();
      expect(find.text(_offline), findsOneWidget);
      online = true;
      await _tap(tester, find.text('Try again'));
      expect(find.text('Synopsis of Late film.'), findsOneWidget);
    });

    testWidgets('showtimes keep loaded items when "more" fails', (
      tester,
    ) async {
      _phone(tester);
      var moreWorks = false;
      final api = _api(tester, (request) async {
        if (request.url.path == '/cinemas') throw http.ClientException('down');
        if (request.url.queryParameters['page'] == '2') {
          if (!moreWorks) throw http.ClientException('down');
          return _json({
            'data': [_showtime(8)],
            'meta': {'total': 2},
          });
        }
        return _json({
          'data': [_showtime(7)],
          'meta': {'total': 2},
        });
      });
      final session = SessionController(AccountRepository(api), _Store());
      addTearDown(session.dispose);
      await tester.pumpWidget(
        MaterialApp(
          home: ShowtimesPage(
            movieId: 5,
            title: 'Signal at Midnight',
            repository: CinemaRepository(api),
            session: session,
          ),
        ),
      );
      await tester.pumpAndSettle();
      // The cinema list failed, the screenings loaded.
      expect(find.text('Could not load the cinema list.'), findsNothing);
      expect(find.text(_offline), findsOneWidget);
      expect(find.text('Lumen Cinema · Monterrey'), findsNothing);
      await _tap(tester, find.text('More screenings'));
      expect(find.byType(Card), findsOneWidget);
      expect(find.text(_offline), findsNWidgets(2));
      moreWorks = true;
      await _tap(tester, find.text('Try again').last);
      expect(find.byType(Card), findsNWidgets(2));
    });

    testWidgets('ON AIR offers a retry for the stations', (tester) async {
      _phone(tester);
      var online = false;
      final api = _api(tester, (request) async {
        if (!online) throw http.ClientException('down');
        return switch (request.url.path) {
          '/radio/stations' => _json({'data': <Object>[]}),
          _ => _json({}, 404),
        };
      });
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ListView(
              children: [
                OnAirView(
                  repository: DiscoveryRepository(api),
                  live: LiveRadio(audio: _NoLive(), clips: _Audio()),
                  onMovie: (_) {},
                  onFrequency: (_) {},
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text(_offline), findsOneWidget);
      online = true;
      await _tap(tester, find.text('Try again'));
      expect(
        find.text('There are no stations to tune to yet.'),
        findsOneWidget,
      );
    });
  });
}
