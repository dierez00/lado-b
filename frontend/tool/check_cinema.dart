import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:lado_b/core/network/api_client.dart';
import 'package:lado_b/core/network/api_origin.dart';
import 'package:lado_b/features/accounts/account_repository.dart';
import 'package:lado_b/features/catalog/catalog_repository.dart';
import 'package:lado_b/features/cinema/admin_repository.dart';
import 'package:lado_b/features/cinema/cinema_repository.dart';

Future<void> main(List<String> args) async {
  final origin = args.length == 1
      ? parseApiOrigin(args.single, allowHttp: true)
      : null;
  if (origin == null ||
      !origin.isScheme('http') ||
      origin.host != '127.0.0.1') {
    stderr.writeln(
      'Usage: dart run tool/check_cinema.dart http://127.0.0.1:3333',
    );
    exitCode = 64;
    return;
  }
  final client = http.Client();
  final api = ApiClient(client, origin);
  final accounts = AccountRepository(api);
  final cinema = CinemaRepository(api);
  final admin = AdminRepository(api);
  final catalog = CatalogRepository(api);
  final tokens = <String>[];
  final nonce = DateTime.now().microsecondsSinceEpoch;
  void check(bool condition, String message) {
    if (!condition) throw StateError(message);
  }

  try {
    final venues = await cinema.cinemas();
    check(
      venues.length >= 2 && venues.every((venue) => venue.rooms.isNotEmpty),
      'Missing fictional venues or rooms.',
    );
    final live = await catalog.shelf(CatalogShelf.nowShowing);
    check(live.movies.isNotEmpty, 'No seeded films are now showing.');
    final screenings = (await cinema.showtimes(live.movies.first.id)).items;
    final actor = await accounts.register(
      'Cinema smoke member',
      'cinema-$nonce-a@example.invalid',
      'local-only cinema smoke password',
    );
    tokens.add(actor.token);
    final other = await accounts.register(
      'Cinema smoke member',
      'cinema-$nonce-b@example.invalid',
      'local-only cinema smoke password',
    );
    tokens.add(other.token);

    Showtime? showtime;
    List<CinemaSeat> candidates = const [];
    for (final screen in screenings) {
      final available = (await cinema.seats(screen.id))
          .where((seat) => seat.available)
          .toList();
      if (available.length >= 2) {
        showtime = screen;
        candidates = available;
        break;
      }
    }
    if (showtime == null) {
      throw StateError('No seeded screenings have available seats.');
    }
    final filtered = await cinema.showtimes(
      showtime.movieId,
      cinemaId: showtime.cinemaId,
      date: showtime.localDate,
    );
    check(
      filtered.items.any((item) => item.id == showtime!.id),
      'Venue-local date filter did not return the screening.',
    );
    final selected = candidates.first.id;
    Future<Reservation?> reserve(
      String token,
      Set<int> seats, {
      bool mustConflict = false,
    }) async {
      try {
        final reservation = await cinema.reserve(token, showtime!.id, seats);
        check(
          !mustConflict,
          'The mixed seat reservation was unexpectedly accepted.',
        );
        return reservation;
      } on ApiFailure catch (error) {
        if (error.code != 'SEATS_UNAVAILABLE') rethrow;
        return null;
      }
    }

    final results = await Future.wait([
      reserve(actor.token, {selected}),
      reserve(other.token, {selected}),
    ]);
    check(
      results.whereType<Reservation>().length == 1,
      'Competing sessions did not produce one winner.',
    );
    final winner = results.first == null ? other : actor;
    final loser = results.first == null ? actor : other;
    check(
      await reserve(loser.token, {
            selected,
            candidates[1].id,
          }, mustConflict: true) ==
          null,
      'The mixed reservation must roll back.',
    );
    final confirmed = await cinema.confirmedSelection(
      winner.token,
      showtime.id,
      {selected},
    );
    check(
      confirmed != null && confirmed.seats.single.id == selected,
      'Winning reservation missing from history.',
    );
    check(
      (await cinema.reservations(
        loser.token,
        showtimeId: showtime.id,
      )).items.isEmpty,
      'A private or failed reservation appeared in the other account.',
    );
    final refreshed = await cinema.seats(showtime.id);
    check(
      refreshed.singleWhere((seat) => seat.id == candidates[1].id).available,
      'Mixed-seat rollback took a free seat.',
    );
    try {
      await admin.summary(actor.token);
      throw StateError('A regular member accessed administration.');
    } on ApiFailure catch (error) {
      if (error.statusCode != 403) rethrow;
    }
    stdout.writeln(
      'Mobile repositories confirmed venue-local showtimes, atomic simulated booking, independent histories, and admin protection.',
    );
  } on Object catch (error) {
    stderr.writeln(
      'Cinema smoke test failed: ${error is ApiFailure ? error.message : error}',
    );
    exitCode = 1;
  } finally {
    for (final token in tokens) {
      try {
        await accounts.signOut(token);
      } catch (_) {
        exitCode = 1;
      }
    }
    client.close();
  }
}
