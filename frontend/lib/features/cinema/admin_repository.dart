import '../../core/network/api_client.dart';
import 'cinema_repository.dart';

enum AdminSection {
  movies('Movies'),
  events('Events'),
  showtimes('Showtimes'),
  rooms('Rooms');

  const AdminSection(this.label);
  final String label;

  String get path => '/admin/$name';

  String rowTitle(Map<String, dynamic> row) => switch (this) {
    movies || events => row['title'] as String,
    rooms => row['name'] as String,
    showtimes => row['movieTitle'] as String,
  };

  String rowSubtitle(Map<String, dynamic> row) => switch (this) {
    movies => row['releaseDate'] as String? ?? 'Release date not set',
    events => row['venue'] as String,
    rooms => '${row['rowCount']} rows · ${row['seatsPerRow']} seats per row',
    showtimes =>
      '${row['roomName']} · ${row['localDate']} ${row['localTime']} · ${row['published'] == true ? 'Published' : 'Draft'}',
  };
}

class AdminRepository {
  const AdminRepository(this._api);
  final ApiClient _api;

  Future<Map<String, dynamic>> summary(String token) async {
    final response = await _api.request('GET', '/admin/summary', token: token);
    return response['data'] as Map<String, dynamic>;
  }

  Future<CinemaPageData<Map<String, dynamic>>> records(
    String token,
    AdminSection section, {
    int page = 1,
    int perPage = 20,
  }) async {
    final response = await _api.request(
      'GET',
      section.path,
      token: token,
      query: {'page': '$page', 'perPage': '$perPage'},
    );
    return (
      items: (response['data'] as List).cast<Map<String, dynamic>>(),
      total: (response['meta'] as Map<String, dynamic>)['total'] as int,
    );
  }

  Future<List<Map<String, dynamic>>> choices(
    String token,
    AdminSection section,
  ) async {
    final items = <Map<String, dynamic>>[];
    for (var page = 1; ; page++) {
      final result = await records(token, section, page: page, perPage: 50);
      items.addAll(result.items);
      if (result.items.isEmpty || items.length >= result.total) return items;
    }
  }

  Future<void> save(
    String token,
    AdminSection section,
    Map<String, Object?> body, {
    int? id,
  }) async {
    await _api.request(
      id == null ? 'POST' : 'PATCH',
      id == null ? section.path : '${section.path}/$id',
      token: token,
      body: body,
    );
  }

  Future<void> remove(String token, AdminSection section, int id) async {
    await _api.request('DELETE', '${section.path}/$id', token: token);
  }
}
