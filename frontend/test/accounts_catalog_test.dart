import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lado_b/app.dart';
import 'package:lado_b/core/network/api_client.dart';
import 'package:lado_b/features/accounts/account_repository.dart';
import 'package:lado_b/features/accounts/session_controller.dart';
import 'package:lado_b/features/accounts/session_store.dart';
import 'package:lado_b/features/catalog/catalog_repository.dart';
import 'package:lado_b/features/readiness/health_repository.dart';
import 'package:material_ui/material_ui.dart';

final _origin = Uri.parse('https://example.invalid');

class _MemoryStore implements SessionStore {
  _MemoryStore([this.token]);

  String? token;

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String value) async => token = value;

  @override
  Future<void> clear() async => token = null;
}

class _Health implements HealthRepository {
  @override
  Future<bool> isReady() async => true;
}

const _account = {
  'id': 42,
  'email': 'member@example.invalid',
  'displayName': 'Archive member',
  'role': 'member',
  'preferredGenreIds': [7],
};

const _movie = {
  'id': 9,
  'title': 'Screen test',
  'synopsis': 'Fictional film description.',
  'classification': 'B',
  'runtimeMinutes': 99,
  'releaseYear': 2027,
  'releaseDate': '2027-03-09',
  'posterUrl': null,
  'trailerUrl': null,
  'catalogRating': null,
  'daysUntilRelease': 5,
  'genres': [
    {'id': 7, 'name': 'Mystery'},
  ],
  'source': 'local',
};

http.Response _json(Map<String, dynamic> value, [int status = 200]) {
  return http.Response(jsonEncode(value), status);
}

void main() {
  test(
    'restores, saves the current profile, and revokes then clears the token',
    () async {
      final seen = <String>[];
      final httpClient = MockClient((request) async {
        seen.add('${request.method} ${request.url.path}');
        expect(request.headers['authorization'], 'Bearer stored');
        if (request.url.path == '/auth/logout') return http.Response('', 204);
        if (request.method == 'PATCH') {
          expect(jsonDecode(request.body), {
            'displayName': 'Updated',
            'preferredGenreIds': [7],
          });
          return _json({
            'data': {..._account, 'displayName': 'Updated'},
          });
        }
        return _json({'data': _account});
      });
      addTearDown(httpClient.close);
      final store = _MemoryStore('stored');
      final ctrl = SessionController(
        AccountRepository(ApiClient(httpClient, _origin)),
        store,
      );
      addTearDown(ctrl.dispose);

      await ctrl.restore();
      expect(ctrl.status, SessionStatus.signedIn);
      await ctrl.update('Updated', [7]);
      expect(ctrl.account?.displayName, 'Updated');
      await ctrl.signOut();
      expect(ctrl.status, SessionStatus.signedOut);
      expect(store.token, isNull);
      expect(seen, ['GET /users/me', 'PATCH /users/me', 'POST /auth/logout']);
    },
  );

  test(
    'clears an expired token but keeps a token when the service is busy',
    () async {
      var status = 503;
      final httpClient = MockClient(
        (request) async => _json({
          'error': {'message': 'Test error'},
        }, status),
      );
      addTearDown(httpClient.close);
      final store = _MemoryStore('stored');
      final ctrl = SessionController(
        AccountRepository(ApiClient(httpClient, _origin)),
        store,
      );
      addTearDown(ctrl.dispose);

      await ctrl.restore();
      expect(store.token, 'stored');
      expect(ctrl.status, SessionStatus.retryRestore);

      status = 401;
      await ctrl.restore();
      expect(store.token, isNull);
      expect(ctrl.status, SessionStatus.signedOut);
      expect(ctrl.error, contains('expired'));
    },
  );

  test(
    'sends composed filters and preserves nullable movie metadata',
    () async {
      final httpClient = MockClient((request) async {
        expect(request.url.path, '/movies/search');
        expect(request.url.queryParameters, {
          'q': 'Screen%',
          'year': '2027',
          'genreId': '7',
          'sort': 'rating',
          'page': '2',
          'perPage': '20',
        });
        return _json({
          'data': [_movie],
          'meta': {'total': 21},
        });
      });
      addTearDown(httpClient.close);
      final catalog = CatalogRepository(ApiClient(httpClient, _origin));

      final page = await catalog.shelf(
        CatalogShelf.archive,
        title: ' Screen% ',
        year: 2027,
        genreId: 7,
        sort: 'rating',
        page: 2,
      );
      expect(page.total, 21);
      expect(page.movies.single.posterUrl, isNull);
      expect(page.movies.single.daysUntilRelease, 5);
      expect(page.movies.single.genres.single.name, 'Mystery');
    },
  );

  testWidgets('opens real catalog detail and profile entry points', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(390, 920);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final httpClient = MockClient(
      (request) async => switch (request.url.path) {
        '/genres' => _json({
          'data': [
            {'id': 7, 'name': 'Mystery'},
          ],
        }),
        '/movies/search' => _json({
          'data': [_movie],
          'meta': {'total': 1},
        }),
        '/movies/9' => _json({'data': _movie}),
        _ => _json({}, 404),
      },
    );
    addTearDown(httpClient.close);
    final api = ApiClient(httpClient, _origin);
    await tester.pumpWidget(
      LadoBApp(
        healthRepository: _Health(),
        accounts: AccountRepository(api),
        sessionStore: _MemoryStore(),
        catalog: CatalogRepository(api),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Browse movies'));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Screen test'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Screen test'));
    await tester.pumpAndSettle();
    expect(find.text('Fictional film description.'), findsOneWidget);
    expect(find.text('5 days until release'), findsOneWidget);
    expect(find.text('No official trailer is available.'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Profile'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(FilledButton, 'Sign in'), findsOneWidget);
    expect(find.text('Create an account'), findsOneWidget);
  });
}
