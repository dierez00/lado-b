import '../../core/network/api_client.dart';

class Account {
  const Account({
    required this.id,
    required this.email,
    required this.displayName,
    required this.role,
    required this.preferredGenreIds,
  });

  factory Account.fromJson(Map<String, dynamic> json) => Account(
    id: json['id'] as int,
    email: json['email'] as String,
    displayName: json['displayName'] as String,
    role: json['role'] as String,
    preferredGenreIds: List<int>.from(json['preferredGenreIds'] as List),
  );

  final int id;
  final String email;
  final String displayName;
  final String role;
  final List<int> preferredGenreIds;
}

typedef AccountSession = ({Account account, String token});

class AccountRepository {
  const AccountRepository(this._api);

  final ApiClient _api;

  Future<AccountSession> register(String name, String email, String password) {
    return _authenticate('/auth/register', {
      'displayName': name,
      'email': email,
      'password': password,
    });
  }

  Future<AccountSession> signIn(String email, String password) {
    return _authenticate('/auth/login', {'email': email, 'password': password});
  }

  Future<AccountSession> _authenticate(
    String path,
    Map<String, Object?> body,
  ) async {
    final response = await _api.request('POST', path, body: body);
    final session = response['data'] as Map<String, dynamic>;
    return (
      account: Account.fromJson(session['account'] as Map<String, dynamic>),
      token: session['token'] as String,
    );
  }

  Future<Account> account(String token) async {
    final response = await _api.request('GET', '/users/me', token: token);
    return Account.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<Account> update(String token, String name, List<int>? genreIds) async {
    final response = await _api.request(
      'PATCH',
      '/users/me',
      token: token,
      body: {'displayName': name, 'preferredGenreIds': ?genreIds},
    );
    return Account.fromJson(response['data'] as Map<String, dynamic>);
  }

  Future<void> signOut(String token) async {
    await _api.request('POST', '/auth/logout', token: token);
  }
}
