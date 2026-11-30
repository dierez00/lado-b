import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import 'discovery_repository.dart';

const _assetPaths = {
  'orbital-intro': 'assets/radio/orbital-intro.wav',
  'after-dark-intro': 'assets/radio/after-dark-intro.wav',
  'house-lights-intro': 'assets/radio/house-lights-intro.wav',
};

abstract interface class RadioAudio {
  Future<void> load(String asset);
  Future<void> play();
  Future<void> pause();
  Future<void> stop();
  Future<void> dispose();
}

class JustAudioRadio implements RadioAudio {
  final AudioPlayer _player = AudioPlayer(handleInterruptions: false);

  @override
  Future<void> load(String asset) async {
    await _player.setAsset(asset);
  }

  @override
  Future<void> play() => _player.play();
  @override
  Future<void> pause() => _player.pause();
  @override
  Future<void> stop() => _player.stop();
  @override
  Future<void> dispose() => _player.dispose();
}

enum RadioState { idle, loading, playing, paused, failed }

class RadioPlayback extends ChangeNotifier {
  RadioPlayback(this._audio);
  final RadioAudio _audio;
  Future<void> _tail = Future.value();
  int _generation = 0;
  bool _disposed = false;
  String? _loaded;
  int? activeSegmentId;
  RadioState state = RadioState.idle;

  bool supports(RadioSegment segment) =>
      _assetPaths.containsKey(segment.assetKey);

  void _change(RadioState value) {
    if (_disposed) return;
    state = value;
    notifyListeners();
  }

  Future<void> _queue(Future<void> Function() action) {
    final next = _tail.then((_) => action());
    _tail = next.catchError((Object _) {});
    return next;
  }

  bool _current(int stamp) => !_disposed && _generation == stamp;

  void toggle(RadioSegment segment) {
    final path = _assetPaths[segment.assetKey];
    if (path == null || _disposed) return;
    final stamp = ++_generation;
    if (activeSegmentId == segment.id && state == RadioState.playing) {
      _change(RadioState.paused);
      unawaited(
        _queue(() async {
          try {
            if (_current(stamp)) await _audio.pause();
          } catch (_) {
            if (_current(stamp)) _change(RadioState.failed);
          }
        }),
      );
      return;
    }
    final resume = activeSegmentId == segment.id && state == RadioState.paused;
    activeSegmentId = segment.id;
    _change(RadioState.loading);
    unawaited(
      _queue(() async {
        if (!_current(stamp)) return;
        try {
          if (!resume || _loaded != path) {
            await _audio.stop();
            _loaded = null;
            if (!_current(stamp)) return;
            await _audio.load(path);
            if (!_current(stamp)) return;
            _loaded = path;
          }
          _change(RadioState.playing);
          // just_audio completes play on pause, stop, or completion. Do not
          // block the command queue while the clip is playing.
          unawaited(
            _audio
                .play()
                .then((_) {
                  if (_current(stamp)) _change(RadioState.idle);
                })
                .catchError((Object _) {
                  if (_current(stamp)) {
                    _loaded = null;
                    _change(RadioState.failed);
                  }
                }),
          );
        } catch (_) {
          if (_current(stamp)) {
            _loaded = null;
            _change(RadioState.failed);
          }
        }
      }),
    );
  }

  void silence() {
    if (_disposed) return;
    ++_generation;
    activeSegmentId = null;
    _change(RadioState.idle);
    unawaited(
      _queue(() async {
        _loaded = null;
        try {
          await _audio.stop();
        } catch (_) {}
      }),
    );
  }

  @override
  void dispose() {
    _disposed = true;
    ++_generation;
    unawaited(
      _queue(() async {
        try {
          await _audio.stop();
        } finally {
          await _audio.dispose();
        }
      }).catchError((Object _) {}),
    );
    super.dispose();
  }
}
