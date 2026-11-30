import 'dart:async';

import 'package:flutter/foundation.dart';

import 'discovery_repository.dart';
import 'radio_playback.dart';

/// Coarse player events the controller reacts to once a stream is live.
enum LiveSignal {
  /// The player ran out of data and is rebuffering.
  buffering,

  /// Audio is flowing again.
  ready,

  /// The stream failed or ended unexpectedly.
  failed,

  /// Playback was paused from outside the app (notification, headset).
  halted,
}

/// A neighbouring station's primary stream. It sits next to the live stream in
/// the player's queue only so the media notification offers previous/next.
class LiveTrack {
  const LiveTrack({
    required this.url,
    required this.title,
    required this.provider,
  });
  final Uri url;
  final String title;
  final String provider;
}

abstract interface class LiveAudio {
  Stream<LiveSignal> get signals;

  /// Previous (-1) or next (+1) pressed outside the app, such as the media
  /// notification or the lock screen.
  Stream<int> get skips;

  /// ICY "now playing" titles; null or empty when unknown.
  Stream<String?> get icyTitles;

  /// Resolves once the stream is loaded and playing; throws if it cannot be
  /// opened. A newer [start] or [stop] supersedes an older call.
  Future<void> start(
    Uri url, {
    required String title,
    required String provider,
    LiveTrack? previous,
    LiveTrack? next,
  });

  Future<void> stop();
}

/// Asks for the Android 13+ notification permission that the media
/// notification needs. Playback works without it.
abstract interface class NotificationPermission {
  Future<void> request();
}

enum LiveState { idle, connecting, live, error }

/// One live station at a time. Owns failover across a station's streams.
class LiveRadio extends ChangeNotifier {
  LiveRadio({
    required this.audio,
    required this.clips,
    this.permission,
    this.timeout = const Duration(seconds: 10),
  }) {
    _subscriptions = [
      audio.signals.listen(_onSignal),
      audio.icyTitles.listen(_onTitle),
      audio.skips.listen((delta) => unawaited(skip(delta))),
    ];
  }

  final LiveAudio audio;

  /// Audio used by the scripted station IDs. It shares the player with [audio]
  /// in production, so a station ID always replaces the live stream.
  final RadioAudio clips;
  final NotificationPermission? permission;
  final Duration timeout;

  late final List<StreamSubscription<Object?>> _subscriptions;
  Timer? _stall;

  void _clearStall() {
    _stall?.cancel();
    _stall = null;
  }

  int _generation = 0;
  bool _disposed = false;

  LiveState state = LiveState.idle;
  RadioStation? station;

  /// Every station in dial order, so previous/next know their neighbours.
  List<RadioStation> lineup = const [];
  int streamIndex = 0;
  String? _title;

  RadioStream? get stream {
    final current = station;
    if (current == null || streamIndex >= current.streams.length) return null;
    return current.streams[streamIndex];
  }

  /// The ICY title when the stream provides one, otherwise the station name.
  String? get nowPlaying => _title;

  bool get isActive => state != LiveState.idle;

  /// The dial wraps: next after the last station is the first.
  RadioStation? neighbour(RadioStation from, int delta) {
    final at = lineup.indexWhere((item) => item.id == from.id);
    if (at < 0 || lineup.length < 2) return null;
    return lineup[(at + delta) % lineup.length];
  }

  bool get canSkip =>
      isActive && station != null && neighbour(station!, 1) != null;

  /// Retunes to the previous (-1) or next (+1) station on the dial.
  Future<void> skip(int delta) async {
    final current = station;
    if (_disposed || current == null) return;
    final target = neighbour(current, delta);
    if (target != null) await tune(target);
  }

  LiveTrack? _track(RadioStation? target) {
    if (target == null || target.streams.isEmpty) return null;
    final first = target.streams.first;
    return LiveTrack(
      url: Uri.parse(first.streamUrl),
      title: target.name,
      provider: first.provider,
    );
  }

  void _change(LiveState value) {
    if (_disposed) return;
    state = value;
    notifyListeners();
  }

  bool _current(int stamp) => !_disposed && _generation == stamp;

  /// Plays [target] from its first stream. Retunes if something is playing.
  Future<void> tune(RadioStation target) async {
    final stamp = ++_generation;
    _clearStall();
    station = target;
    streamIndex = 0;
    _title = null;
    if (target.streams.isEmpty) {
      _change(LiveState.error);
      return;
    }
    _change(LiveState.connecting);
    unawaited(_askPermission());
    await _connect(0, stamp);
  }

  Future<void> retry() async {
    if (station case final current?) await tune(current);
  }

  Future<void> stop() async {
    ++_generation;
    _clearStall();
    station = null;
    _title = null;
    streamIndex = 0;
    _change(LiveState.idle);
    try {
      await audio.stop();
    } catch (_) {}
  }

  Future<void> _askPermission() async {
    try {
      await permission?.request();
    } catch (_) {}
  }

  Future<void> _connect(int from, int stamp) async {
    final target = station;
    if (target == null) return;
    for (var i = from; i < target.streams.length; i++) {
      if (!_current(stamp)) return;
      streamIndex = i;
      _title = null;
      _change(LiveState.connecting);
      final item = target.streams[i];
      try {
        await audio
            .start(
              Uri.parse(item.streamUrl),
              title: target.name,
              provider: item.provider,
              previous: _track(neighbour(target, -1)),
              next: _track(neighbour(target, 1)),
            )
            .timeout(timeout);
        if (!_current(stamp)) return;
        _change(LiveState.live);
        return;
      } catch (_) {
        // Try the next stream.
      }
    }
    if (!_current(stamp)) return;
    try {
      await audio.stop();
    } catch (_) {}
    _change(LiveState.error);
  }

  void _failOver() {
    _clearStall();
    final stamp = ++_generation;
    unawaited(_connect(streamIndex + 1, stamp));
  }

  void _onSignal(LiveSignal signal) {
    if (_disposed || state != LiveState.live) return;
    switch (signal) {
      case LiveSignal.buffering:
        _stall ??= Timer(timeout, () {
          _stall = null;
          if (state == LiveState.live) _failOver();
        });
      case LiveSignal.ready:
        _clearStall();
      case LiveSignal.failed:
        _failOver();
      case LiveSignal.halted:
        // Live radio does not pause; a pause from outside ends the session.
        unawaited(stop());
    }
  }

  void _onTitle(String? title) {
    if (_disposed || state != LiveState.live) return;
    final clean = title?.trim();
    _title = clean == null || clean.isEmpty ? null : clean;
    notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    ++_generation;
    _clearStall();
    for (final subscription in _subscriptions) {
      unawaited(subscription.cancel());
    }
    super.dispose();
  }
}
