import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

import 'discovery_repository.dart';
import 'live_radio.dart';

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

/// The single `AudioPlayer` of the app (just_audio_background supports only
/// one). It plays live streams and, through [clips], the bundled station IDs.
class JustAudioRadio implements LiveAudio {
  JustAudioRadio() {
    _states = _player.playerStateStream.listen(_onState);
    _errors = _player.playbackEventStream.listen(
      (_) {},
      onError: (Object _) {
        if (_streaming) _signals.add(LiveSignal.failed);
      },
    );
    _advances = _player.positionDiscontinuityStream.listen((event) {
      if (event.reason == PositionDiscontinuityReason.autoAdvance) {
        _autoAdvanced = true;
      }
    });
    _indexes = _player.currentIndexStream.listen(_onIndex);
  }

  final AudioPlayer _player = AudioPlayer(handleInterruptions: false);
  final _signals = StreamController<LiveSignal>.broadcast();
  late final StreamSubscription<PlayerState> _states;
  late final StreamSubscription<PlaybackEvent> _errors;
  late final StreamSubscription<PositionDiscontinuity> _advances;
  late final StreamSubscription<int?> _indexes;
  final _skips = StreamController<int>.broadcast();
  int _op = 0;
  bool _streaming = false;

  /// Queue position of the live stream: previous station, live, next station.
  int _home = 0;

  /// Set when the player moved on by itself because the stream ended.
  bool _autoAdvanced = false;

  late final RadioAudio clips = _Clips(this);

  @override
  Stream<LiveSignal> get signals => _signals.stream;

  @override
  Stream<int> get skips => _skips.stream;

  @override
  Stream<String?> get icyTitles =>
      _player.icyMetadataStream.map((meta) => meta?.info?.title);

  void _onState(PlayerState state) {
    if (!_streaming) return;
    switch (state.processingState) {
      case ProcessingState.loading || ProcessingState.buffering:
        _signals.add(LiveSignal.buffering);
      case ProcessingState.ready:
        _signals.add(state.playing ? LiveSignal.ready : LiveSignal.halted);
      case ProcessingState.completed:
        _signals.add(LiveSignal.failed);
      case ProcessingState.idle:
        break;
    }
  }

  /// A queue slot. [slot] keeps ids unique when two neighbours coincide.
  AudioSource _source(Uri url, String title, String provider, String slot) =>
      AudioSource.uri(
        url,
        tag: MediaItem(
          id: slot.isEmpty ? url.toString() : '$url#$slot',
          title: title,
          artist: 'Streaming $provider',
        ),
      );

  void _onIndex(int? index) {
    if (!_streaming || index == null || index == _home) return;
    // The player reports the move before it tells why; wait a turn.
    Timer.run(() {
      if (!_streaming) return;
      final ended = _autoAdvanced;
      _autoAdvanced = false;
      _streaming = false;
      unawaited(_player.pause().catchError((Object _) {}));
      if (ended) {
        // A live stream never ends: the connection dropped. Fail over.
        _signals.add(LiveSignal.failed);
      } else {
        _skips.add(index < _home ? -1 : 1);
      }
    });
  }

  @override
  Future<void> start(
    Uri url, {
    required String title,
    required String provider,
    LiveTrack? previous,
    LiveTrack? next,
  }) async {
    final stamp = ++_op;
    _streaming = false;
    await _player.stop();
    if (stamp != _op) return;
    // The neighbours are only there so the notification shows previous/next;
    // just_audio prepares them lazily, so they cost no network until used.
    _home = previous == null ? 0 : 1;
    _autoAdvanced = false;
    await _player.setAudioSources([
      if (previous != null)
        _source(previous.url, previous.title, previous.provider, 'previous'),
      _source(url, title, provider, ''),
      if (next != null) _source(next.url, next.title, next.provider, 'next'),
    ], initialIndex: _home);
    if (stamp != _op) return;
    _streaming = true;
    unawaited(_player.play().catchError((Object _) {}));
  }

  @override
  Future<void> stop() async {
    ++_op;
    _streaming = false;
    await _player.stop();
  }

  Future<void> dispose() async {
    ++_op;
    _streaming = false;
    await _states.cancel();
    await _errors.cancel();
    await _advances.cancel();
    await _indexes.cancel();
    await _skips.close();
    await _signals.close();
    await _player.dispose();
  }
}

/// Station-ID clips on the shared player. Disposing it never disposes the
/// player, and stopping it supersedes any live stream.
class _Clips implements RadioAudio {
  _Clips(this._engine);
  final JustAudioRadio _engine;

  @override
  Future<void> load(String asset) async {
    ++_engine._op;
    _engine._streaming = false;
    await _engine._player.stop();
    await _engine._player.setAudioSource(
      AudioSource.asset(
        asset,
        tag: MediaItem(id: asset, title: 'Station ID', artist: 'LADO B'),
      ),
    );
  }

  @override
  Future<void> play() => _engine._player.play();
  @override
  Future<void> pause() => _engine._player.pause();
  @override
  Future<void> stop() => _engine.stop();
  @override
  Future<void> dispose() async {}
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

  /// Stops a station-ID clip. Does nothing to the audio when no clip is
  /// active, so it never interrupts a live stream that shares the player.
  void silence() {
    if (_disposed) return;
    ++_generation;
    final hadClip = state != RadioState.idle;
    activeSegmentId = null;
    _change(RadioState.idle);
    if (!hadClip) return;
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
    final hadClip = state != RadioState.idle;
    _disposed = true;
    ++_generation;
    unawaited(
      _queue(() async {
        try {
          if (hadClip) await _audio.stop();
        } finally {
          await _audio.dispose();
        }
      }).catchError((Object _) {}),
    );
    super.dispose();
  }
}
