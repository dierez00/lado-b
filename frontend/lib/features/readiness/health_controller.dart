import 'package:flutter/foundation.dart';

import 'health_repository.dart';

enum BackendStatus { checking, connected, unavailable, misconfigured }

class HealthController extends ChangeNotifier {
  HealthController(this._repository, {this.configured = true});

  final HealthRepository _repository;

  /// False when the build has no usable API origin; retrying cannot help.
  final bool configured;
  BackendStatus _status = BackendStatus.checking;
  BackendStatus get status => _status;

  bool _refreshing = false;
  bool _disposed = false;

  Future<void> refresh() async {
    if (_disposed || _refreshing) return;
    if (!configured) {
      _status = BackendStatus.misconfigured;
      notifyListeners();
      return;
    }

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
