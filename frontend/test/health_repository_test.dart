import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lado_b/core/network/api_origin.dart';
import 'package:lado_b/features/readiness/health_repository.dart';

void main() {
  final origin = Uri.parse('https://example.com');

  test('accepts only the documented readiness response', () async {
    final client = MockClient((request) async {
      expect(request.url, origin.resolve('/health'));
      return http.Response('{"data":{"status":"ready"}}', 200);
    });
    addTearDown(client.close);
    expect(await HttpHealthRepository(client, origin).isReady(), isTrue);
  });

  test('treats unavailable, invalid, and offline responses alike', () async {
    var requests = 0;
    final client = MockClient((request) async {
      return switch (++requests) {
        1 => http.Response('{"error":{"code":"DATABASE_UNAVAILABLE"}}', 503),
        2 => http.Response('<html>not json</html>', 200),
        3 => http.Response('{"data":{"status":"unknown"}}', 200),
        _ => throw http.ClientException('Offline', request.url),
      };
    });
    addTearDown(client.close);
    final repository = HttpHealthRepository(client, origin);
    for (var i = 0; i < 4; i++) {
      expect(await repository.isReady(), isFalse);
    }
  });

  test('requires release builds to use an HTTPS origin', () {
    expect(parseApiOrigin('http://127.0.0.1:3333', allowHttp: false), isNull);
    expect(
      parseApiOrigin('https://example.com/health', allowHttp: false),
      isNull,
    );
    expect(parseApiOrigin('https://example.com', allowHttp: false), origin);
    expect(parseApiOrigin('http://127.0.0.1:3333', allowHttp: true), isNotNull);
  });
}
