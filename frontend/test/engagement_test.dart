import 'dart:async';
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
import 'package:lado_b/features/catalog/catalog_view.dart';
import 'package:lado_b/features/engagement/engagement_repository.dart';
import 'package:lado_b/features/readiness/health_repository.dart';
import 'package:material_ui/material_ui.dart';

final _origin = Uri.parse('https://example.invalid');
const _account = {
  'id': 42,
  'email': 'member@example.invalid',
  'displayName': 'Local member',
  'role': 'member',
  'preferredGenreIds': <int>[],
};
const _movie = {
  'id': 9,
  'title': 'Film fixture',
  'synopsis': 'A fictional tale.',
  'daysUntilRelease': 3,
  'genres': <Map<String, dynamic>>[],
  'source': 'local',
};
const _event = {
  'id': 3,
  'title': 'The late festival',
  'description': 'Inspiring small films.',
  'type': 'festival',
  'startsAt': '2030-06-06T01:00:00.000Z',
  'venue': 'Lumen',
};

class _MemoryStore implements SessionStore {
  _MemoryStore([this.token]);
  String? token;

  @override
  Future<void> clear() async => token = null;

  @override
  Future<String?> read() async => token;

  @override
  Future<void> write(String token) async => this.token = token;
}

class _Health implements HealthRepository {
  @override
  Future<bool> isReady() async => true;
}

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status);
http.Response _result(Object data) => _json({'data': data});
http.Response _list(List<Object> data) => _json({
  'data': data,
  'meta': {'total': data.length},
});

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 920);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

void main() {
  test(
    'a private response cannot be reused after the session switches',
    () async {
      final client = MockClient(
        (request) async => switch (request.url.path) {
          '/users/me' => _result(_account),
          '/auth/logout' => http.Response('', 204),
          '/auth/login' => _result({
            'account': {..._account, 'id': 17},
            'token': 'new',
          }),
          _ => throw StateError('Unexpected route ${request.url.path}'),
        },
      );
      addTearDown(client.close);
      final session = SessionController(
        AccountRepository(ApiClient(client, _origin)),
        _MemoryStore('old'),
      );
      addTearDown(session.dispose);
      await session.restore();
      final delayed = Completer<String>();
      final private = session.authorized((token) {
        expect(token, 'old');
        return delayed.future;
      });
      final assertion = expectLater(private, throwsA(isA<ApiFailure>()));
      await session.signOut();
      await session.authenticate(
        email: 'new@example.invalid',
        password: 'fixture',
      );
      delayed.complete('old account data');
      await assertion;
      expect(session.account?.id, 17);
    },
  );

  testWidgets('a guest reads reviews and a favorite resumes after sign-in', (
    tester,
  ) async {
    _phone(tester);
    var added = false;
    final client = MockClient(
      (request) async => switch ((request.method, request.url.path)) {
        ('GET', '/movies/9/reviews') => _list([
          {
            'displayName': 'Public author',
            'rating': 4,
            'body': 'Excellent score.',
          },
        ]),
        ('GET', '/movies/9') => _result(_movie),
        ('POST', '/auth/login') => _result({
          'account': _account,
          'token': 'opaque',
        }),
        ('GET', '/favorites') => _list([]),
        ('POST', '/favorites') => () {
          expect(request.headers['authorization'], 'Bearer opaque');
          expect(jsonDecode(request.body), {'movieId': 9});
          added = true;
          return _json({
            'data': {'id': 10, 'movie': _movie},
          }, 201);
        }(),
        _ => throw StateError('Unexpected route ${request.url.path}'),
      },
    );
    addTearDown(client.close);
    final api = ApiClient(client, _origin);
    final session = SessionController(AccountRepository(api), _MemoryStore());
    addTearDown(session.dispose);
    await session.restore();
    await tester.pumpWidget(
      MaterialApp(
        home: MovieDetail(
          movieId: 9,
          repository: CatalogRepository(api),
          engagement: EngagementRepository(api),
          session: session,
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Public author'), findsOneWidget);
    await tester.ensureVisible(find.text('Add to favorites'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add to favorites'));
    await tester.pumpAndSettle();

    expect(find.text('Your account'), findsOneWidget);
    await tester.enterText(
      find.byType(TextFormField).at(0),
      'member@example.invalid',
    );
    await tester.enterText(
      find.byType(TextFormField).at(1),
      'password fixture',
    );
    final signIn = find.widgetWithText(FilledButton, 'Sign in');
    await tester.ensureVisible(signIn);
    await tester.pumpAndSettle();
    await tester.tap(signIn);
    await tester.pumpAndSettle();
    expect(added, isTrue);
    expect(find.text('Remove from favorites'), findsOneWidget);
    expect(find.text('The favorite could not be updated.'), findsNothing);
  });

  testWidgets('an inbox item is marked read before opening its public event', (
    tester,
  ) async {
    _phone(tester);
    var marked = false;
    final client = MockClient(
      (request) async => switch ((request.method, request.url.path)) {
        ('GET', '/users/me') => _result(_account),
        ('GET', '/notifications') => _list([
          {
            'id': 1,
            'kind': 'event',
            'sourceId': 3,
            'title': 'The late festival',
            'read': marked,
          },
        ]),
        ('PATCH', '/notifications/1') => () {
          expect(request.headers['authorization'], 'Bearer opaque');
          marked = true;
          return http.Response('', 204);
        }(),
        ('GET', '/events/3') => () {
          expect(request.headers['authorization'], isNull);
          return _result(_event);
        }(),
        _ => throw StateError('Unexpected route ${request.url.path}'),
      },
    );
    addTearDown(client.close);
    final api = ApiClient(client, _origin);

    await tester.pumpWidget(
      LadoBApp(
        healthRepository: _Health(),
        accounts: AccountRepository(api),
        sessionStore: _MemoryStore('opaque'),
        catalog: CatalogRepository(api),
        engagement: EngagementRepository(api),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Notifications'));
    await tester.pumpAndSettle();
    expect(find.text('Unread · Cinema event'), findsOneWidget);
    await tester.tap(find.text('The late festival'));
    await tester.pumpAndSettle();
    expect(marked, isTrue);
    expect(find.text('Inspiring small films.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Read · Cinema event'), findsOneWidget);
  });
}
