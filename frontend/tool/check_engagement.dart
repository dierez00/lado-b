import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:lado_b/core/network/api_client.dart';
import 'package:lado_b/core/network/api_origin.dart';
import 'package:lado_b/features/accounts/account_repository.dart';
import 'package:lado_b/features/catalog/catalog_repository.dart';
import 'package:lado_b/features/engagement/engagement_repository.dart';

Future<void> main(List<String> args) async {
  final origin = args.length == 1
      ? parseApiOrigin(args.single, allowHttp: true)
      : null;
  if (origin == null ||
      !origin.isScheme('http') ||
      origin.host != '127.0.0.1') {
    stderr.writeln(
      'Usage: dart run tool/check_engagement.dart http://127.0.0.1:3333',
    );
    exitCode = 64;
    return;
  }

  final client = http.Client();
  final api = ApiClient(client, origin);
  final accounts = AccountRepository(api);
  final engagement = EngagementRepository(api);
  final catalog = CatalogRepository(api);
  final tokens = <String>[];
  final nonce = DateTime.now().microsecondsSinceEpoch;
  final authorName = 'Engagement reviewer $nonce';

  void check(bool result, String message) {
    if (!result) throw StateError(message);
  }

  try {
    final eventList = await engagement.events();
    check(
      eventList.items.map((event) => event.type).toSet().containsAll([
        'festival',
        'premiere',
        'marathon',
        'special-screening',
      ]),
      'The seeded cinema program is incomplete.',
    );
    final event = await engagement.event(eventList.items.first.id);
    final archive = await catalog.shelf(
      CatalogShelf.archive,
      title: 'Signal at Midnight',
    );
    final movie = archive.movies.singleWhere(
      (film) => film.title == 'Signal at Midnight',
    );

    final owner = await accounts.register(
      authorName,
      'owner-$nonce@example.invalid',
      'demo-only harness password',
    );
    tokens.add(owner.token);
    final other = await accounts.register(
      'Second viewer',
      'viewer-$nonce@example.invalid',
      'demo-only harness password',
    );
    tokens.add(other.token);

    final favorite = await engagement.addFavorite(owner.token, movie.id);
    final repeated = await engagement.addFavorite(owner.token, movie.id);
    final otherFavorite = await engagement.favoriteForMovie(
      other.token,
      movie.id,
    );
    check(
      favorite.id == repeated.id && otherFavorite == null,
      'Favorite idempotency or privacy failed.',
    );
    try {
      await engagement.removeFavorite(other.token, favorite.id);
      throw StateError('A different user could remove the favorite.');
    } on ApiFailure catch (failure) {
      if (failure.statusCode != 404) rethrow;
    }
    check(
      (await engagement.favoriteForMovie(owner.token, movie.id))?.id ==
          favorite.id,
      'The favorite did not persist.',
    );
    await engagement.removeFavorite(owner.token, favorite.id);

    await engagement.publishReview(
      owner.token,
      movie.id,
      4,
      'A strong use of sound.',
    );
    final reviews = await engagement.reviews(movie.id);
    check(
      reviews.items.any(
        (review) => review.displayName == authorName && review.rating == 4,
      ),
      'The public review did not persist.',
    );

    final inbox = await engagement.inbox(owner.token);
    final notice = inbox.items.singleWhere(
      (item) => item.kind == 'event' && item.sourceId == event.id,
    );
    check(
      inbox.items.any((item) => item.kind == 'release'),
      'Upcoming-release notifications are missing.',
    );
    await engagement.markRead(owner.token, notice.id);
    await engagement.markRead(owner.token, notice.id);
    final owned = await engagement.inbox(owner.token);
    final unrelated = await engagement.inbox(other.token);
    check(
      owned.items.singleWhere((item) => item.id == notice.id).read &&
          !unrelated.items.singleWhere((item) => item.id == notice.id).read,
      'Inbox read state was shared or was not saved.',
    );

    stdout.writeln(
      'Mobile repositories confirmed private favorites, public reviews and events, and per-account inbox reads.',
    );
  } on Object catch (failure) {
    stderr.writeln(
      'Engagement smoke test failed: ${failure is ApiFailure ? failure.message : failure}',
    );
    exitCode = 1;
  } finally {
    for (final token in tokens) {
      try {
        await accounts.signOut(token);
      } catch (_) {
        stderr.writeln('Could not revoke a smoke-test session.');
        exitCode = 1;
      }
    }
    client.close();
  }
}
