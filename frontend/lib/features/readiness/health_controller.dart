import 'package:flutter/foundation.dart';

import 'health_repository.dart';

enum BackendStatus { checking, connected, unavailable }

class HealthController extends ChangeNotifier {
  HealthController(this._repository);

  final HealthRepository _repository;
  BackendStatus _status = BackendStatus.checking;
  BackendStatus get status => _status;

  bool _refreshing = false;
  bool _disposed = false;

  Future<void> refresh() async {
    if (_disposed || _refreshing) return;

    _refreshing = true;
    _status = BackendStatus.checking;
    notifyListeners();

    final ready = await _repository.isReady();
    if (_disposed) return;

    _refreshing = false;
    _status = ready ? BackendStatus.connected : BackendStatus.unavailable;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
