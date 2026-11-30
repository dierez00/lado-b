import '../../core/network/api_client.dart';

typedef CinemaPageData<T> = ({List<T> items, int total});

class Cinema {
  const Cinema(this.id, this.name, this.city, this.timeZone, this.rooms);

  factory Cinema.fromJson(Map<String, dynamic> json) => Cinema(
    json['id'] as int,
    json['name'] as String,
    json['city'] as String,
    json['timeZone'] as String,
    (json['rooms'] as List)
        .cast<Map<String, dynamic>>()
        .map(CinemaRoom.fromJson)
        .toList(),
  );

  final int id;
  final String name;
  final String city;
  final String timeZone;
  final List<CinemaRoom> rooms;
}

class CinemaRoom {
  const CinemaRoom(this.id, this.name);

  factory CinemaRoom.fromJson(Map<String, dynamic> json) =>
      CinemaRoom(json['id'] as int, json['name'] as String);

  final int id;
  final String name;
}

class Showtime {
  const Showtime({
    required this.id,
    required this.movieId,
    required this.movieTitle,
    required this.roomId,
    required this.roomName,
    required this.cinemaId,
    required this.cinemaName,
    required this.timeZone,
    required this.startsAt,
    required this.localDate,
    required this.localTime,
    required this.published,
  });

  factory Showtime.fromJson(Map<String, dynamic> json) => Showtime(
    id: json['id'] as int,
    movieId: json['movieId'] as int,
    movieTitle: json['movieTitle'] as String,
    roomId: json['roomId'] as int,
    roomName: json['roomName'] as String,
    cinemaId: json['cinemaId'] as int,
    cinemaName: json['cinemaName'] as String,
    timeZone: json['timeZone'] as String,
    startsAt: DateTime.parse(json['startsAt'] as String),
    localDate: json['localDate'] as String,
    localTime: json['localTime'] as String,
    published: json['published'] as bool,
  );

  final int id;
  final int movieId;
  final String movieTitle;
  final int roomId;
  final String roomName;
  final int cinemaId;
  final String cinemaName;
  final String timeZone;
  final DateTime startsAt;
  final String localDate;
  final String localTime;
  final bool published;

  String get venueLabel => '$cinemaName · $roomName';
  String get localSchedule => '$localDate · $localTime';
}

class CinemaSeat {
  const CinemaSeat(this.id, this.row, this.number, this.label, this.available);

  factory CinemaSeat.fromJson(Map<String, dynamic> json) => CinemaSeat(
    json['id'] as int,
    json['row'] as String,
    json['number'] as int,
    json['label'] as String,
    json['available'] as bool,
  );

  final int id;
  final String row;
  final int number;
  final String label;
  final bool available;
}

class Reservation {
  const Reservation(this.id, this.showtime, this.seats);

  factory Reservation.fromJson(Map<String, dynamic> json) => Reservation(
    json['id'] as int,
    Showtime.fromJson(json['showtime'] as Map<String, dynamic>),
    (json['seats'] as List)
        .cast<Map<String, dynamic>>()
        .map((seat) => (id: seat['id'] as int, label: seat['label'] as String))
        .toList(),
  );

  final int id;
  final Showtime showtime;
  final List<({int id, String label})> seats;
}

class CinemaRepository {
  const CinemaRepository(this._api);

  final ApiClient _api;

  Future<List<Cinema>> cinemas() async {
    final response = await _api.request('GET', '/cinemas');
    return (response['data'] as List)
        .cast<Map<String, dynamic>>()
        .map(Cinema.fromJson)
        .toList();
  }

  Future<CinemaPageData<Showtime>> showtimes(
    int movieId, {
    int? cinemaId,
    String? date,
    int page = 1,
  }) async {
    final response = await _api.request(
      'GET',
      '/showtimes',
      query: {
        'movieId': '$movieId',
        'page': '$page',
        'date': ?date,
        if (cinemaId != null) 'cinemaId': '$cinemaId',
      },
    );
    return _page(response, Showtime.fromJson);
  }

  Future<List<CinemaSeat>> seats(int showtimeId) async {
    final response = await _api.request('GET', '/showtimes/$showtimeId/seats');
    final data = response['data'] as Map<String, dynamic>;
    return (data['seats'] as List)
        .cast<Map<String, dynamic>>()
        .map(CinemaSeat.fromJson)
        .toList();
  }

  Future<Reservation> reserve(
    String token,
    int showtimeId,
    Set<int> seatIds,
  ) async {
    final response = await _api.request(
      'POST',
      '/reservations',
      token: token,
      body: {'showtimeId': showtimeId, 'seatIds': seatIds.toList()..sort()},
    );
    return Reservation.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<CinemaPageData<Reservation>> reservations(
    String token, {
    int? showtimeId,
    int page = 1,
  }) async {
    final response = await _api.request(
      'GET',
      '/reservations/me',
      token: token,
      query: {
        'page': '$page',
        'perPage': '50',
        if (showtimeId != null) 'showtimeId': '$showtimeId',
      },
    );
    return _page(response, Reservation.fromJson);
  }

  Future<Reservation?> confirmedSelection(
    String token,
    int showtimeId,
    Set<int> seatIds,
  ) async {
    var visited = 0;
    for (var page = 1; ; page++) {
      final batch = await reservations(
        token,
        showtimeId: showtimeId,
        page: page,
      );
      for (final reservation in batch.items) {
        if (reservation.seats.length == seatIds.length &&
            reservation.seats.every((seat) => seatIds.contains(seat.id))) {
          return reservation;
        }
      }
      visited += batch.items.length;
      if (batch.items.isEmpty || visited >= batch.total) return null;
    }
  }
}

CinemaPageData<T> _page<T>(
  Map<String, dynamic> json,
  T Function(Map<String, dynamic>) decode,
) => (
  items: (json['data'] as List)
      .cast<Map<String, dynamic>>()
      .map(decode)
      .toList(),
  total: (json['meta'] as Map<String, dynamic>)['total'] as int,
);
