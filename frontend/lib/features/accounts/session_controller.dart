import 'package:flutter/foundation.dart';

import '../../core/network/api_client.dart';
import 'account_repository.dart';
import 'session_store.dart';

enum SessionStatus { checking, signedOut, signedIn, retryRestore }

class SessionController extends ChangeNotifier {
  SessionController(this._repository, this._store);

  final AccountRepository _repository;
  final SessionStore _store;
  SessionStatus status = SessionStatus.checking;
  Account? account;
  String? error;
  String? _token;
  bool busy = false;
  bool _disposed = false;

  Future<void> restore() => _run(() async {
    status = SessionStatus.checking;
    _changed();
    try {
      final stored = await _store.read();
      if (stored == null) {
        status = SessionStatus.signedOut;
        return;
      }
      final restored = await _repository.account(stored);
      _token = stored;
      account = restored;
      status = SessionStatus.signedIn;
    } on ApiFailure catch (failure) {
      if (failure.unauthorized) {
        await _clearAccount('Your session expired. Sign in again.');
      } else {
        status = SessionStatus.retryRestore;
        rethrow;
      }
    } catch (_) {
      status = SessionStatus.retryRestore;
      rethrow;
    }
  });

  Future<void> authenticate({
    required String email,
    required String password,
    String? name,
  }) {
    return _run(() async {
      final session = name == null
          ? await _repository.signIn(email, password)
          : await _repository.register(name, email, password);
      try {
        await _store.write(session.token);
      } catch (_) {
        // Do not expose a session the device cannot retain securely.
        try {
          await _repository.signOut(session.token);
        } catch (_) {}
        rethrow;
      }
      _token = session.token;
      account = session.account;
      status = SessionStatus.signedIn;
    });
  }

  Future<void> update(String name, List<int>? genreIds) => _run(() async {
    final token = _token;
    if (token == null) return;
    try {
      account = await _repository.update(token, name, genreIds);
    } on ApiFailure catch (failure) {
      if (!failure.unauthorized) rethrow;
      await _clearAccount('Your session expired. Sign in again.');
    }
  });

  Future<void> signOut() => _run(() async {
    final token = _token;
    if (token != null) {
      try {
        await _repository.signOut(token);
      } on ApiFailure catch (failure) {
        if (!failure.unauthorized) rethrow;
      }
    }
    await _clearAccount(null);
  });

  /// Executes a private request without exposing the token to widgets.
  Future<T> authorized<T>(Future<T> Function(String token) request) async {
    final token = _token;
    if (token == null || status != SessionStatus.signedIn) {
      throw const ApiFailure('Sign in to continue.', statusCode: 401);
    }
    try {
      final result = await request(token);
      if (_token != token) {
        throw const ApiFailure('Your session changed. Open this screen again.');
      }
      return result;
    } on ApiFailure catch (failure) {
      if (failure.unauthorized && _token == token) {
        try {
          await _clearAccount('Your session expired. Sign in again.');
        } finally {
          _changed();
        }
      }
      rethrow;
    }
  }

  Future<void> _clearAccount(String? message) async {
    _token = null;
    account = null;
    status = SessionStatus.signedOut;
    error = message;
    await _store.clear();
  }

  Future<void> _run(Future<void> Function() operation) async {
    if (busy || _disposed) return;
    busy = true;
    error = null;
    _changed();
    try {
      await operation();
    } on ApiFailure catch (failure) {
      error = failure.message;
    } catch (_) {
      error =
          'Your account could not be read or saved on this device. Try again.';
    } finally {
      busy = false;
      _changed();
    }
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
