import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:lado_b/core/network/api_client.dart';
import 'package:lado_b/core/network/api_origin.dart';
import 'package:lado_b/features/accounts/account_repository.dart';
import 'package:lado_b/features/catalog/catalog_repository.dart';

Future<void> main(List<String> args) async {
  final origin = args.length == 1
      ? parseApiOrigin(args.single, allowHttp: true)
      : null;
  if (origin == null ||
      !origin.isScheme('http') ||
      origin.host != '127.0.0.1') {
    stderr.writeln(
      'Usage: dart run tool/check_accounts_catalog.dart http://127.0.0.1:3333',
    );
    exitCode = 64;
    return;
  }

  final client = http.Client();
  try {
    final api = ApiClient(client, origin);
    final accounts = AccountRepository(api);
    final catalog = CatalogRepository(api);
    final email =
        'harness-${DateTime.now().microsecondsSinceEpoch}@example.invalid';
    const password = 'demo-only harness password';
    final genres = await catalog.genres();
    final mystery = genres.singleWhere((genre) => genre.name == 'Mystery');
    final session = await accounts.register('Harness member', email, password);
    final updated = await accounts.update(session.token, 'Harness profile', [
      mystery.id,
    ]);
    final signIn = await accounts.signIn(email, password);
    final profile = await accounts.account(signIn.token);
    if (updated.id != profile.id ||
        profile.displayName != 'Harness profile' ||
        profile.preferredGenreIds.single != mystery.id) {
      throw StateError('Profile persistence failed.');
    }

    // Film titles come from TMDB (or the SAMPLE fixtures), so match by genre.
    final result = await catalog.shelf(
      CatalogShelf.archive,
      genreId: mystery.id,
    );
    if (result.movies.isEmpty) {
      throw StateError(
        'No Mystery films are in the catalog; run catalog:sync.',
      );
    }
    final hit = result.movies.first;
    final details = await catalog.movie(hit.id);
    final upcoming = await catalog.shelf(CatalogShelf.upcoming);
    if (details.synopsis == null ||
        !upcoming.movies.any((movie) => (movie.daysUntilRelease ?? 0) > 0)) {
      throw StateError('Film detail or upcoming countdown failed.');
    }

    await accounts.signOut(session.token);
    await accounts.signOut(signIn.token);
    try {
      await accounts.account(signIn.token);
      throw StateError('Signing out did not revoke the token.');
    } on ApiFailure catch (failure) {
      if (!failure.unauthorized) rethrow;
    }
    stdout.writeln(
      'Mobile repositories confirmed registration, profile/genres, catalog detail, upcoming, and logout.',
    );
  } on Object catch (failure) {
    stderr.writeln(
      'Accounts/catalog smoke test failed: ${failure is ApiFailure ? failure.message : failure}',
    );
    exitCode = 1;
  } finally {
    client.close();
  }
}
