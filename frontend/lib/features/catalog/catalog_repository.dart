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

enum CatalogShelf {
  archive('/movies/search', 'Archive'),
  upcoming('/movies/upcoming', 'Upcoming'),
  nowShowing('/movies', 'Now Showing');

  const CatalogShelf(this.path, this.label);
  final String path;
  final String label;
}

typedef CatalogPage = ({List<Movie> movies, int total});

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
    return (movies: movies, total: meta['total'] as int);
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
}
