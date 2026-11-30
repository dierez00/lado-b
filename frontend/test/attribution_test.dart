import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lado_b/app.dart';
import 'package:lado_b/core/network/api_client.dart';
import 'package:lado_b/features/catalog/catalog_repository.dart';
import 'package:lado_b/features/catalog/catalog_view.dart';
import 'package:lado_b/features/readiness/health_repository.dart';
import 'package:material_ui/material_ui.dart';

class _Health implements HealthRepository {
  @override
  Future<bool> isReady() async => true;
}

String _movie(String? poster) =>
    '''
{"data": {"id": 3, "title": "Sample film", "synopsis": "A synopsis.",
 "classification": "B", "runtimeMinutes": 100, "releaseYear": 2026,
 "releaseDate": "2026-11-09", "posterUrl": ${poster == null ? 'null' : '"$poster"'},
 "trailerUrl": null, "catalogRating": 7.5, "daysUntilRelease": 0,
 "genres": [], "source": "tmdb"}}''';

CatalogRepository _repository(String? poster) => CatalogRepository(
  ApiClient(
    MockClient((_) async => http.Response(_movie(poster), 200)),
    Uri.parse('https://example.invalid'),
  ),
);

void main() {
  testWidgets('Credits shows the TMDB logo and the required notice', (
    tester,
  ) async {
    await tester.pumpWidget(LadoBApp(healthRepository: _Health()));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Credits and licenses'));
    await tester.pumpAndSettle();

    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.bySemanticsLabel('The Movie Database (TMDB)'), findsOneWidget);
    expect(
      find.text(
        'This product uses the TMDB API but is not endorsed or certified by TMDB.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('come from TMDB'), findsOneWidget);
    expect(find.textContaining('simulated'), findsOneWidget);
  });

  for (final poster in [null, 'https://image.invalid/poster.jpg']) {
    testWidgets(
      'details poster has a label and a placeholder when it is ${poster == null ? 'missing' : 'unreachable'}',
      (tester) async {
        final handle = tester.ensureSemantics();
        await tester.pumpWidget(
          MaterialApp(
            home: MovieDetail(movieId: 3, repository: _repository(poster)),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.bySemanticsLabel(
            poster == null
                ? 'No poster available for Sample film'
                : 'Poster of Sample film',
          ),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.movie_outlined), findsOneWidget);
        handle.dispose();
      },
    );
  }
}
