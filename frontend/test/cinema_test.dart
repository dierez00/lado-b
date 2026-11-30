import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lado_b/core/network/api_client.dart';
import 'package:lado_b/features/accounts/account_repository.dart';
import 'package:lado_b/features/accounts/profile_view.dart';
import 'package:lado_b/features/accounts/session_controller.dart';
import 'package:lado_b/features/accounts/session_store.dart';
import 'package:lado_b/features/catalog/catalog_repository.dart';
import 'package:lado_b/features/cinema/admin_pages.dart';
import 'package:lado_b/features/cinema/admin_repository.dart';
import 'package:lado_b/features/cinema/cinema_pages.dart';
import 'package:lado_b/features/cinema/cinema_repository.dart';
import 'package:material_ui/material_ui.dart';

final _origin = Uri.parse('https://example.invalid');
const _showtime = {
  'id': 7,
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

const _account = {
  'id': 42,
  'email': 'member@example.invalid',
  'displayName': 'Local member',
  'role': 'member',
  'preferredGenreIds': <int>[],
};

class _Store implements SessionStore {
  String? token = 'private';
  @override
  Future<String?> read() async => token;
  @override
  Future<void> write(String token) async => this.token = token;
  @override
  Future<void> clear() async => token = null;
}

http.Response _json(Object data, [int status = 200]) =>
    http.Response(jsonEncode(data), status);

http.Response _seats({bool firstTaken = false}) => _json({
  'data': {
    'seats': [
      {
        'id': 100,
        'row': 'A',
        'number': 1,
        'label': 'A1',
        'available': !firstTaken,
      },
      {'id': 101, 'row': 'A', 'number': 2, 'label': 'A2', 'available': true},
    ],
  },
});

Map<String, Object> _reservation(List<int> seats) => {
  'id': 8,
  'showtime': _showtime,
  'seats': [
    for (final id in seats) {'id': id, 'label': id == 100 ? 'A1' : 'A2'},
  ],
};

void _phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(390, 950);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
}

Future<({ApiClient api, SessionController session})> _start(
  WidgetTester tester,
  Future<http.Response> Function(http.Request) handler,
) async {
  final client = MockClient(handler);
  final api = ApiClient(client, _origin);
  final session = SessionController(AccountRepository(api), _Store());
  addTearDown(client.close);
  addTearDown(session.dispose);
  await tester.runAsync(session.restore);
  return (api: api, session: session);
}

void main() {
  testWidgets(
    'seat conflicts refresh the map and preserve the available choice',
    (tester) async {
      _phone(tester);
      var submitted = 0;
      final values = await _start(tester, (request) async {
        return switch ((request.method, request.url.path)) {
          ('GET', '/users/me') => _json({'data': _account}),
          ('GET', '/showtimes/7/seats') => _seats(firstTaken: submitted > 0),
          ('POST', '/reservations') => () {
            expect(request.headers['authorization'], 'Bearer private');
            submitted++;
            if (submitted == 1) {
              expect(jsonDecode(request.body), {
                'showtimeId': 7,
                'seatIds': [100, 101],
              });
              return _json({
                'error': {
                  'code': 'SEATS_UNAVAILABLE',
                  'message': 'One or more seats are no longer available.',
                },
              }, 409);
            }
            expect(jsonDecode(request.body), {
              'showtimeId': 7,
              'seatIds': [101],
            });
            return _json({
              'data': _reservation([101]),
            }, 201);
          }(),
          _ => throw StateError('Unexpected route ${request.url.path}'),
        };
      });
      await tester.pumpWidget(
        MaterialApp(
          home: BookingPage(
            showtime: Showtime.fromJson(_showtime),
            repository: CinemaRepository(values.api),
            session: values.session,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('seat-map-A1')));
      await tester.tap(find.byKey(const ValueKey('seat-map-A2')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm simulated reservation'));
      await tester.pumpAndSettle();
      expect(find.text('Selected: A2'), findsOneWidget);
      expect(find.textContaining('Some seats were just taken'), findsOneWidget);
      await tester.tap(find.text('Seat list'));
      await tester.pumpAndSettle();
      final selected = tester.widget<CheckboxListTile>(
        find.byKey(const ValueKey('seat-list-A2')),
      );
      final unavailable = tester.widget<CheckboxListTile>(
        find.byKey(const ValueKey('seat-list-A1')),
      );
      expect(selected.value, true);
      expect(unavailable.onChanged, isNull);
      await tester.ensureVisible(find.text('Confirm simulated reservation'));
      await tester.tap(find.text('Confirm simulated reservation'));
      await tester.pumpAndSettle();
      expect(find.textContaining('No payment was taken'), findsOneWidget);
      expect(submitted, 2);
    },
  );

  testWidgets(
    'a failed confirmation checks exact seats in history without resubmitting',
    (tester) async {
      _phone(tester);
      var writes = 0;
      var history = 0;
      final values = await _start(
        tester,
        (request) async => switch ((request.method, request.url.path)) {
          ('GET', '/users/me') => _json({'data': _account}),
          ('GET', '/showtimes/7/seats') => _seats(),
          ('POST', '/reservations') => () {
            writes++;
            return _json({
              'error': {'message': 'Unexpected response'},
            }, 502);
          }(),
          ('GET', '/reservations/me') => () {
            history++;
            expect(request.url.queryParameters['showtimeId'], '7');
            return _json({
              'data': [
                _reservation([101]),
                _reservation([100]),
              ],
              'meta': {'total': 2},
            });
          }(),
          _ => throw StateError('Unexpected route ${request.url.path}'),
        },
      );
      await tester.pumpWidget(
        MaterialApp(
          home: BookingPage(
            showtime: Showtime.fromJson(_showtime),
            repository: CinemaRepository(values.api),
            session: values.session,
          ),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('seat-map-A1')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Confirm simulated reservation'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Seats: A1'), findsOneWidget);
      expect(find.textContaining('Seats: A2'), findsNothing);
      expect(writes, 1);
      expect(history, 1);
    },
  );

  testWidgets('only administrators see and can open management', (
    tester,
  ) async {
    _phone(tester);
    final member = await _start(
      tester,
      (request) async => switch (request.url.path) {
        '/users/me' => _json({'data': _account}),
        '/genres' => _json({'data': []}),
        _ => throw StateError('Unexpected route ${request.url.path}'),
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: ListView(
            children: [
              ProfileView(
                session: member.session,
                catalog: CatalogRepository(member.api),
                onAdmin: () {},
              ),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Cinema management'), findsNothing);

    final admin = await _start(
      tester,
      (request) async => switch (request.url.path) {
        '/users/me' => _json({
          'data': {..._account, 'role': 'admin', 'id': 43},
        }),
        '/admin/summary' => _json({
          'data': {
            'movies': 2,
            'events': 3,
            'rooms': 4,
            'showtimes': 5,
            'reservations': 7,
          },
        }),
        '/admin/events' => _json({
          'data': [],
          'meta': {'total': 0},
        }),
        _ => throw StateError('Unexpected route ${request.url.path}'),
      },
    );
    await tester.pumpWidget(
      MaterialApp(
        home: AdminPage(
          session: admin.session,
          admin: AdminRepository(admin.api),
          cinema: CinemaRepository(admin.api),
          catalog: CatalogRepository(admin.api),
        ),
      ),
    );
    await tester.pumpAndSettle();
    for (final title in ['Movies', 'Events', 'Showtimes', 'Rooms']) {
      expect(find.text(title), findsOneWidget);
    }
    await tester.tap(find.text('Events'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add record'));
    await tester.pumpAndSettle();
    expect(find.text('Event title'), findsOneWidget);
    expect(find.text('Event type'), findsOneWidget);
    expect(find.text('Save record'), findsOneWidget);
  });
}
