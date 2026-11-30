import '../../core/network/api_client.dart';
import '../catalog/catalog_repository.dart';

typedef ResultPage<T> = ({List<T> items, int total});

class Favorite {
  const Favorite(this.id, this.movie);

  factory Favorite.fromJson(Map<String, dynamic> data) => Favorite(
    data['id'] as int,
    Movie.fromJson(data['movie'] as Map<String, dynamic>),
  );

  final int id;
  final Movie movie;
}

class Review {
  const Review(this.displayName, this.rating, this.body);

  factory Review.fromJson(Map<String, dynamic> data) => Review(
    data['displayName'] as String,
    data['rating'] as int,
    data['body'] as String,
  );

  final String displayName;
  final int rating;
  final String body;
}

class CinemaEvent {
  const CinemaEvent({
    required this.id,
    required this.title,
    required this.description,
    required this.venue,
    required this.type,
    required this.startsAt,
  });

  factory CinemaEvent.fromJson(Map<String, dynamic> data) => CinemaEvent(
    id: data['id'] as int,
    title: data['title'] as String,
    description: data['description'] as String,
    venue: data['venue'] as String,
    type: data['type'] as String,
    startsAt: DateTime.parse(data['startsAt'] as String),
  );

  final int id;
  final String title;
  final String description;
  final String venue;
  final String type;
  final DateTime startsAt;

  String get typeLabel => switch (type) {
    'festival' => 'Festival',
    'premiere' => 'Premiere',
    'marathon' => 'Marathon',
    _ => 'Special screening',
  };
}

class InboxItem {
  const InboxItem({
    required this.id,
    required this.kind,
    required this.sourceId,
    required this.title,
    required this.read,
  });

  factory InboxItem.fromJson(Map<String, dynamic> data) => InboxItem(
    id: data['id'] as int,
    kind: data['kind'] as String,
    sourceId: data['sourceId'] as int,
    title: data['title'] as String,
    read: data['read'] as bool,
  );

  final int id;
  final String kind;
  final int sourceId;
  final String title;
  final bool read;
}

class EngagementRepository {
  const EngagementRepository(this._api);

  final ApiClient _api;

  Future<ResultPage<T>> _page<T>(
    String path,
    T Function(Map<String, dynamic>) decode, {
    required int page,
    int perPage = 20,
    String? token,
    Map<String, String> filters = const {},
  }) async {
    final response = await _api.request(
      'GET',
      path,
      query: {'page': '$page', 'perPage': '$perPage', ...filters},
      token: token,
    );
    final items = (response['data'] as List<dynamic>)
        .map((item) => decode(item as Map<String, dynamic>))
        .toList();
    return (
      items: items,
      total: (response['meta'] as Map<String, dynamic>)['total'] as int,
    );
  }

  Future<ResultPage<Favorite>> favorites(
    String token, {
    int page = 1,
    int? movieId,
  }) => _page(
    '/favorites',
    Favorite.fromJson,
    page: page,
    token: token,
    filters: {if (movieId != null) 'movieId': '$movieId'},
  );

  Future<Favorite?> favoriteForMovie(String token, int movieId) async {
    final result = await favorites(token, movieId: movieId);
    return result.items.firstOrNull;
  }

  Future<Favorite> addFavorite(String token, int movieId) async {
    final response = await _api.request(
      'POST',
      '/favorites',
      token: token,
      body: {'movieId': movieId},
    );
    return Favorite.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<void> removeFavorite(String token, int favoriteId) async {
    await _api.request('DELETE', '/favorites/$favoriteId', token: token);
  }

  Future<ResultPage<Review>> reviews(
    int movieId, {
    int page = 1,
    int perPage = 20,
  }) => _page(
    '/movies/$movieId/reviews',
    Review.fromJson,
    page: page,
    perPage: perPage,
  );

  Future<void> publishReview(
    String token,
    int movieId,
    int rating,
    String body,
  ) async {
    await _api.request(
      'POST',
      '/reviews',
      token: token,
      body: {'movieId': movieId, 'rating': rating, 'body': body},
    );
  }

  Future<ResultPage<CinemaEvent>> events({int page = 1}) =>
      _page('/events', CinemaEvent.fromJson, page: page);

  Future<CinemaEvent> event(int id) async {
    final response = await _api.request('GET', '/events/$id');
    return CinemaEvent.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<ResultPage<InboxItem>> inbox(String token, {int page = 1}) =>
      _page('/notifications', InboxItem.fromJson, page: page, token: token);

  Future<void> markRead(String token, int itemId) async {
    await _api.request('PATCH', '/notifications/$itemId', token: token);
  }
}
