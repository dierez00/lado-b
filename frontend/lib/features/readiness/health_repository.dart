import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

abstract interface class HealthRepository {
  Future<bool> isReady();
}

class HttpHealthRepository implements HealthRepository {
  HttpHealthRepository(this._client, this._origin);

  final http.Client _client;
  final Uri? _origin;

  @override
  Future<bool> isReady() async {
    final origin = _origin;
    if (origin == null) return false;

    try {
      final response = await _client
          .get(
            origin.resolve('/health'),
            headers: {'accept': 'application/json'},
          )
          .timeout(const Duration(seconds: 5));
      if (response.statusCode != 200) return false;

      return switch (jsonDecode(response.body)) {
        {'data': {'status': 'ready'}} => true,
        _ => false,
      };
    } on TimeoutException {
      return false;
    } on http.ClientException {
      return false;
    } on FormatException {
      return false;
    }
  }
}
