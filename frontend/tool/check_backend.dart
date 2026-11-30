import 'dart:io';

import 'package:http/http.dart' as http;
import 'package:lado_b/core/network/api_origin.dart';
import 'package:lado_b/features/readiness/health_repository.dart';

Future<void> main(List<String> args) async {
  final origin = args.length == 1
      ? parseApiOrigin(args.single, allowHttp: true)
      : null;
  if (origin == null) {
    stderr.writeln(
      'Usage: dart run tool/check_backend.dart http://127.0.0.1:3333',
    );
    exitCode = 64;
    return;
  }
  final client = http.Client();
  try {
    final ready = await HttpHealthRepository(client, origin).isReady();
    if (!ready) {
      stderr.writeln('The API readiness check failed.');
      exitCode = 1;
      return;
    }
    stdout.writeln(
      'The Flutter HTTP repository confirmed API and database readiness.',
    );
  } finally {
    client.close();
  }
}
