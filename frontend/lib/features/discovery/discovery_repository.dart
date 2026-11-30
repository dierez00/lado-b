import '../../core/network/api_client.dart';
import '../catalog/catalog_repository.dart';

class RadioStation {
  const RadioStation(
    this.id,
    this.name,
    this.frequency,
    this.tagline,
    this.genre,
  );

  factory RadioStation.fromJson(Map<String, dynamic> json) => RadioStation(
    json['id'] as int,
    json['name'] as String,
    json['frequency'] as String,
    json['tagline'] as String,
    Genre.fromJson(json['genre'] as Map<String, dynamic>),
  );

  final int id;
  final String name;
  final String frequency;
  final String tagline;
  final Genre genre;
}

class Soundtrack {
  const Soundtrack(this.title, this.credit);

  factory Soundtrack.fromJson(Map<String, dynamic> json) =>
      Soundtrack(json['title'] as String, json['credit'] as String);

  final String title;
  final String credit;
}

class RadioSegment {
  const RadioSegment({
    required this.id,
    required this.position,
    required this.title,
    required this.transcript,
    required this.assetKey,
    required this.movie,
    required this.soundtrack,
  });

  factory RadioSegment.fromJson(Map<String, dynamic> json) {
    final movie = json['movie'] as Map<String, dynamic>?;
    final soundtrack = json['soundtrack'] as Map<String, dynamic>?;
    return RadioSegment(
      id: json['id'] as int,
      position: json['position'] as int,
      title: json['title'] as String,
      transcript: json['transcript'] as String,
      assetKey: json['assetKey'] as String?,
      movie: movie == null
          ? null
          : (id: movie['id'] as int, title: movie['title'] as String),
      soundtrack: soundtrack == null ? null : Soundtrack.fromJson(soundtrack),
    );
  }

  final int id;
  final int position;
  final String title;
  final String transcript;
  final String? assetKey;
  final ({int id, String title})? movie;
  final Soundtrack? soundtrack;
}

class Recommendation {
  const Recommendation(this.movie, this.reason);
  final Movie movie;
  final String? reason;
}

class FrequencyResult {
  const FrequencyResult(this.isPopular, this.items);
  final bool isPopular;
  final List<Recommendation> items;
}

class DiscoveryRepository {
  const DiscoveryRepository(this._api);
  final ApiClient _api;

  Future<List<RadioStation>> stations() async {
    final response = await _api.request('GET', '/radio/stations');
    return _collection(response['data'], RadioStation.fromJson);
  }

  Future<List<RadioSegment>> program(int stationId) async {
    final response = await _api.request(
      'GET',
      '/radio/stations/$stationId/program',
    );
    final data = response['data'] as Map<String, dynamic>;
    return _collection(data['segments'], RadioSegment.fromJson);
  }

  Future<List<Soundtrack>> soundtracks(int movieId) async {
    final response = await _api.request('GET', '/movies/$movieId/soundtracks');
    return _collection(response['data'], Soundtrack.fromJson);
  }

  Future<FrequencyResult> recommendations(
    String token, {
    int? stationId,
  }) async {
    final response = await _api.request(
      'GET',
      '/recommendations',
      token: token,
      query: stationId == null ? null : {'stationId': '$stationId'},
    );
    final data = response['data'] as Map<String, dynamic>;
    return FrequencyResult(
      data['mode'] == 'popular',
      _collection(data['items'], (json) {
        final reason = json['reason'] as Map<String, dynamic>?;
        return Recommendation(
          Movie.fromJson(json['movie'] as Map<String, dynamic>),
          reason?['text'] as String?,
        );
      }),
    );
  }
}

List<T> _collection<T>(
  Object? value,
  T Function(Map<String, dynamic>) decode,
) => (value as List).cast<Map<String, dynamic>>().map(decode).toList();
