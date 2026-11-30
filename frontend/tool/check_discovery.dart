import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:lado_b/core/network/api_client.dart';
import 'package:lado_b/core/network/api_origin.dart';
import 'package:lado_b/features/accounts/account_repository.dart';
import 'package:lado_b/features/discovery/discovery_repository.dart';

Future<void> main(List<String> args) async {
  final origin = args.length == 1
      ? parseApiOrigin(args.single, allowHttp: true)
      : null;
  if (origin == null ||
      !origin.isScheme('http') ||
      origin.host != '127.0.0.1') {
    stderr.writeln(
      'Usage: dart run tool/check_discovery.dart http://127.0.0.1:3333',
    );
    exitCode = 64;
    return;
  }
  final client = http.Client();
  final api = ApiClient(client, origin);
  final accounts = AccountRepository(api);
  final discovery = DiscoveryRepository(api);
  final tokens = <String>[];
  final nonce = DateTime.now().microsecondsSinceEpoch;

  void check(bool condition, String message) {
    if (!condition) throw StateError(message);
  }

  try {
    final stations = await discovery.stations();
    check(stations.length == 3, 'Expected three scripted stations.');
    final clips = <String>{};
    var hasFallback = false;
    for (final station in stations) {
      final program = await discovery.program(station.id);
      final introduction = program.first;
      final key = introduction.assetKey;
      check(
        key != null && introduction.transcript.isNotEmpty,
        'No original introduction in ${station.name}.',
      );
      clips.add(key!);
      hasFallback |= program.any(
        (item) =>
            item.assetKey == null &&
            item.transcript.isNotEmpty &&
            item.movie != null,
      );
      final scores = await discovery.soundtracks(introduction.movie!.id);
      check(
        scores.any((score) => score.title == introduction.soundtrack?.title),
        'Station score is missing on the common movie detail endpoint.',
      );
    }
    check(
      clips.length == 3 && hasFallback,
      'Expected three clips and a usable transcript-only segment.',
    );

    final sciFi = stations.singleWhere(
      (station) => station.genre.name == 'Science fiction',
    );
    final drama = stations.singleWhere(
      (station) => station.genre.name == 'Drama',
    );
    final first = await accounts.register(
      'Discovery fixture one',
      'discovery-a-$nonce@example.invalid',
      'local-only discovery smoke password',
    );
    tokens.add(first.token);
    final second = await accounts.register(
      'Discovery fixture two',
      'discovery-b-$nonce@example.invalid',
      'local-only discovery smoke password',
    );
    tokens.add(second.token);
    final cold = await discovery.recommendations(first.token);
    check(
      cold.isPopular &&
          cold.items.isNotEmpty &&
          cold.items.every((item) => item.reason == null),
      'An empty profile was labeled as personalized.',
    );

    await accounts.update(first.token, first.account.displayName, [
      sciFi.genre.id,
    ]);
    await accounts.update(second.token, second.account.displayName, [
      drama.genre.id,
    ]);
    final sciencePicks = await discovery.recommendations(first.token);
    final dramaPicks = await discovery.recommendations(second.token);
    check(
      !sciencePicks.isPopular &&
          !dramaPicks.isPopular &&
          sciencePicks.items.isNotEmpty &&
          dramaPicks.items.isNotEmpty,
      'Two personalized profiles did not produce results.',
    );
    check(
      sciencePicks.items.first.movie.id != dramaPicks.items.first.movie.id,
      'The two demo profiles had the same leading match.',
    );
    check(
      sciencePicks.items.every(
            (item) => item.reason?.contains('Science fiction') == true,
          ) &&
          dramaPicks.items.every(
            (item) => item.reason?.contains('Drama') == true,
          ),
      'Explanation does not match profile signals.',
    );
    final filtered = await discovery.recommendations(
      first.token,
      stationId: sciFi.id,
    );
    check(
      filtered.items.isNotEmpty &&
          filtered.items.every(
            (item) =>
                item.movie.genres.any((genre) => genre.id == sciFi.genre.id),
          ),
      'Station filter allowed films outside its theme.',
    );
    try {
      await discovery.recommendations('invalid fixture token');
      throw StateError('An invalid session accessed recommendations.');
    } on ApiFailure catch (error) {
      if (error.statusCode != 401) rethrow;
    }
    stdout.writeln(
      'Mobile repositories confirmed three station programs, soundtrack and transcript fallback, and two distinct recommendation profiles.',
    );
  } on Object catch (error) {
    stderr.writeln(
      'Discovery smoke test failed: ${error is ApiFailure ? error.message : error}',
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
