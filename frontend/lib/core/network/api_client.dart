import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

class ApiFailure implements Exception {
  const ApiFailure(this.message, {this.statusCode, this.code});

  /// [code] of failures that never reached the server (timeout, no network).
  static const network = 'NETWORK';

  final String message;
  final int? statusCode;
  final String? code;

  bool get unauthorized => statusCode == 401;
}

class ApiClient {
  ApiClient(this._client, this._origin);

  final http.Client _client;
  final Uri? _origin;

  Future<Map<String, dynamic>> request(
    String method,
    String path, {
    Map<String, String>? query,
    Map<String, Object?>? body,
    String? token,
  }) async {
    final origin = _origin;
    if (origin == null) {
      throw const ApiFailure('The cinema service is not configured.');
    }
    final uri = origin.resolve(path).replace(queryParameters: query);
    final request = http.Request(method, uri)
      ..headers['accept'] = 'application/json'
      ..followRedirects = false;

    if (token != null) request.headers['authorization'] = 'Bearer $token';
    if (body != null) {
      request.headers['content-type'] = 'application/json; charset=utf-8';
      request.body = jsonEncode(body);
    }

    try {
      final response = await _client
          .send(request)
          .then(http.Response.fromStream)
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 204) return const {};
      final Object? decoded;
      try {
        decoded = jsonDecode(utf8.decode(response.bodyBytes));
      } on FormatException {
        throw ApiFailure(
          'The cinema service sent an unreadable response.',
          statusCode: response.statusCode,
        );
      }
      if (response.statusCode >= 400) {
        final serverMessage = switch (decoded) {
          {'error': {'message': final String message}} => message,
          _ => 'The cinema service could not complete the request.',
        };
        final serverCode = switch (decoded) {
          {'error': {'code': final String code}} => code,
          _ => null,
        };
        throw ApiFailure(
          serverMessage,
          statusCode: response.statusCode,
          code: serverCode,
        );
      }
      if (response.statusCode < 200 ||
          response.statusCode >= 300 ||
          decoded is! Map<String, dynamic>) {
        throw const ApiFailure(
          'The cinema service sent an unexpected response.',
        );
      }
      return decoded;
    } on TimeoutException {
      throw const ApiFailure(
        'The connection timed out. Try again.',
        code: ApiFailure.network,
      );
    } on http.ClientException {
      throw const ApiFailure(
        'The cinema service is unavailable. Try again.',
        code: ApiFailure.network,
      );
    }
  }
}
