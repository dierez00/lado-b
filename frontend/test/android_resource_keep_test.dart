import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Regression guard for LB-07.3a: release builds shrink resources and
/// audio_service resolves its notification icons by name at runtime, so the
/// shrinker must be told to keep them or background playback silently breaks.
void main() {
  test('Android resource shrinker keeps the audio_service icons', () {
    final keep = File('android/app/src/main/res/raw/keep.xml');
    expect(keep.existsSync(), isTrue);
    final text = keep.readAsStringSync();
    expect(text, contains('@drawable/audio_service_*'));
    expect(text, contains('@mipmap/ic_launcher'));
  });
}
