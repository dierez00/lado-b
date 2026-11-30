import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';

import 'live_radio.dart';

/// Requests the Android 13+ notification permission when playback starts.
/// Older Android versions grant it implicitly; other platforms are skipped.
class AndroidNotificationPermission implements NotificationPermission {
  const AndroidNotificationPermission();

  @override
  Future<void> request() async {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    final status = await Permission.notification.status;
    if (status.isDenied) await Permission.notification.request();
  }
}
