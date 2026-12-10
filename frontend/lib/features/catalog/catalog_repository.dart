import '../../core/network/api_client.dart';

class Genre {
  const Genre(this.id, this.name);

  factory Genre.fromJson(Map<String, dynamic> json) {
    return Genre(json['id'] as int, json['name'] as String);
  }

  final int id;
  final String name;
}

class Movie {
  const Movie({
    required this.id,
    required this.title,
    required this.synopsis,
    required this.classification,
    required this.runtimeMinutes,
    required this.releaseYear,
    required this.releaseDate,
    required this.posterUrl,
    required this.trailerUrl,
    required this.catalogRating,
    required this.daysUntilRelease,
    required this.genres,
    required this.source,
  });

  factory Movie.fromJson(Map<String, dynamic> json) => Movie(
    id: json['id'] as int,
    title: json['title'] as String,
    synopsis: json['synopsis'] as String?,
    classification: json['classification'] as String?,
    runtimeMinutes: json['runtimeMinutes'] as int?,
    releaseYear: json['releaseYear'] as int?,
    releaseDate: json['releaseDate'] as String?,
    posterUrl: json['posterUrl'] as String?,
    trailerUrl: json['trailerUrl'] as String?,
    catalogRating: (json['catalogRating'] as num?)?.toDouble(),
    daysUntilRelease: json['daysUntilRelease'] as int?,
    genres: (json['genres'] as List<dynamic>)
        .map((entry) => Genre.fromJson(entry as Map<String, dynamic>))
        .toList(),
    source: json['source'] as String,
  );

  final int id;
  final String title;
  final String? synopsis;
  final String? classification;
  final int? runtimeMinutes;
  final int? releaseYear;
  final String? releaseDate;
  final String? posterUrl;
  final String? trailerUrl;
  final double? catalogRating;
  final int? daysUntilRelease;
  final List<Genre> genres;
  final String source;
}

/// A TMDB film found by the hybrid search. [id] is null until it is imported.
class MovieSuggestion {
  const MovieSuggestion({
    required this.id,
    required this.tmdbId,
    required this.title,
    required this.releaseYear,
    required this.posterUrl,
  });

  factory MovieSuggestion.fromJson(Map<String, dynamic> json) =>
      MovieSuggestion(
        id: json['id'] as int?,
        tmdbId: json['tmdbId'] as int,
        title: json['title'] as String,
        releaseYear: json['releaseYear'] as int?,
        posterUrl: json['posterUrl'] as String?,
      );

  final int? id;
  final int tmdbId;
  final String title;
  final int? releaseYear;
  final String? posterUrl;
}

enum CatalogShelf {
  archive('/movies/search', 'Archive'),
  upcoming('/movies/upcoming', 'Upcoming'),
  nowShowing('/movies', 'Now Showing');

  const CatalogShelf(this.path, this.label);
  final String path;
  final String label;
}

typedef CatalogPage = ({
  List<Movie> movies,
  int total,
  List<MovieSuggestion> suggestions,
});

class CatalogRepository {
  const CatalogRepository(this._api);

  final ApiClient _api;

  Future<CatalogPage> shelf(
    CatalogShelf shelf, {
    String? title,
    int? year,
    int? genreId,
    String? sort,
    int page = 1,
    int perPage = 20,
  }) async {
    final response = await _api.request(
      'GET',
      shelf.path,
      query: {
        'page': '$page',
        'perPage': '$perPage',
        if (title != null && title.trim().isNotEmpty) 'q': title.trim(),
        if (year != null) 'year': '$year',
        if (genreId != null) 'genreId': '$genreId',
        'sort': ?sort,
      },
    );
    final movies = (response['data'] as List<dynamic>)
        .map((entry) => Movie.fromJson(entry as Map<String, dynamic>))
        .toList();
    final meta = response['meta'] as Map<String, dynamic>;
    // Absent on servers without the hybrid search: no suggestions.
    final suggestions = <MovieSuggestion>[];
    for (final entry in response['suggestions'] as List<dynamic>? ?? const []) {
      // Suggestions are extras: a malformed one is skipped, not fatal.
      try {
        suggestions.add(
          MovieSuggestion.fromJson(entry as Map<String, dynamic>),
        );
      } on TypeError {
        continue;
      }
    }
    return (
      movies: movies,
      total: meta['total'] as int,
      suggestions: suggestions,
    );
  }

  Future<List<Genre>> genres() async {
    final response = await _api.request('GET', '/genres');
    return (response['data'] as List<dynamic>)
        .map((entry) => Genre.fromJson(entry as Map<String, dynamic>))
        .toList();
  }

  Future<Movie> movie(int id) async {
    final response = await _api.request('GET', '/movies/$id');
    return Movie.fromJson(response['data'] as Map<String, dynamic>);
  }

  /// Stores a TMDB film locally and returns it with its local id.
  Future<Movie> importMovie(int tmdbId) async {
    final response = await _api.request(
      'POST',
      '/movies/import',
      body: {'tmdbId': tmdbId},
    );
    return Movie.fromJson(response['data'] as Map<String, dynamic>);
  }
}
