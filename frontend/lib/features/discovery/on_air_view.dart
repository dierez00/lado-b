import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/lado_b_theme.dart';
import 'discovery_repository.dart';
import 'fm_tuner.dart';
import 'live_radio.dart';
import 'radio_playback.dart';

Future<bool> openExternalLink(Uri uri) =>
    launchUrl(uri, mode: LaunchMode.externalApplication);

class OnAirView extends StatefulWidget {
  const OnAirView({
    super.key,
    required this.repository,
    required this.onMovie,
    required this.onFrequency,
    required this.live,
    this.openLink = openExternalLink,
  });

  final DiscoveryRepository repository;
  final void Function(int movieId) onMovie;
  final void Function(RadioStation station) onFrequency;
  final LiveRadio live;
  final Future<bool> Function(Uri uri) openLink;

  @override
  State<OnAirView> createState() => _OnAirViewState();
}

class _OnAirViewState extends State<OnAirView> with WidgetsBindingObserver {
  late final RadioPlayback _playback;
  Future<List<RadioSegment>>? _program;
  List<RadioStation> _stations = const [];
  RadioStation? _station;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _playback = RadioPlayback(widget.live.clips);
    widget.live.addListener(_followLive);
    unawaited(_load());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (ModalRoute.of(context)?.isCurrent == false) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _playback.silence();
      });
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) _playback.silence();
  }

  /// A station change made outside this tab (mini player, notification, lock
  /// screen) moves the tuner to the station that is now on air.
  void _followLive() {
    final onAir = widget.live.isActive ? widget.live.station : null;
    if (!mounted || onAir == null || onAir.id == _station?.id) return;
    final match = _stations.where((item) => item.id == onAir.id).firstOrNull;
    if (match != null) _show(match);
  }

  @override
  void dispose() {
    widget.live.removeListener(_followLive);
    WidgetsBinding.instance.removeObserver(this);
    _playback.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final list = await widget.repository.stations();
      if (!mounted) return;
      setState(() => _stations = list);
      widget.live.lineup = list;
      final playing = widget.live.station?.id;
      final initial =
          list.where((item) => item.id == playing).firstOrNull ??
          list.firstOrNull;
      if (initial != null) _show(initial);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  /// Shows [station]. If a station is already on air, retunes to it.
  void _tune(RadioStation station) {
    _show(station);
    final live = widget.live;
    if (live.isActive && live.station?.id != station.id) {
      unawaited(live.tune(station));
    }
  }

  /// Previous (-1) or next (+1) station; the dial wraps around.
  void _step(int delta) {
    final current = _station;
    if (current == null || _stations.length < 2) return;
    final at = _stations.indexWhere((item) => item.id == current.id);
    _tune(_stations[(at + delta) % _stations.length]);
  }

  void _show(RadioStation station) {
    _playback.silence();
    setState(() {
      _station = station;
      _program = widget.repository.program(station.id);
    });
  }

  void _openMovie(int movieId) {
    _playback.silence();
    widget.onMovie(movieId);
  }

  void _openFrequency(RadioStation station) {
    _playback.silence();
    widget.onFrequency(station);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final station = _station;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'FICTIONAL CINEMA RADIO',
          style: theme.textTheme.labelLarge?.copyWith(
            letterSpacing: 2,
            color: LadoBColors.accent,
          ),
        ),
        Semantics(
          header: true,
          child: Text('ON AIR', style: theme.textTheme.headlineMedium),
        ),
        const SizedBox(height: 8),
        const Text(
          'Listen live to a real internet station chosen for each genre, and read the scripted film introductions and soundtrack notes.',
        ),
        const SizedBox(height: 20),
        if (_loading)
          const LinearProgressIndicator(semanticsLabel: 'Loading stations')
        else if (_failed)
          _DiscoveryRetry('Could not load the stations.', _load)
        else if (station == null)
          const Text('There are no stations to tune to yet.')
        else ...[
          GestureDetector(
            // A swipe across the station panel changes station. The tuner
            // handles its own drags, so they never reach this detector.
            onHorizontalDragEnd: (details) {
              final speed = details.primaryVelocity ?? 0;
              if (speed.abs() > 300) _step(speed < 0 ? 1 : -1);
            },
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _Dial(
                  station: station,
                  stations: _stations,
                  onSelect: _tune,
                  onStep: _step,
                ),
                const SizedBox(height: 12),
                _LivePanel(
                  live: widget.live,
                  station: station,
                  openLink: widget.openLink,
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Text('Choose a station', style: theme.textTheme.titleMedium),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final item in _stations)
                ChoiceChip(
                  label: Text(item.name),
                  selected: item.id == station.id,
                  onSelected: (selected) {
                    if (selected && item.id != station.id) _tune(item);
                  },
                ),
            ],
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: () => _openFrequency(station),
            icon: const Icon(Icons.auto_awesome_outlined),
            label: const Text('Recommendations from this station'),
          ),
          const SizedBox(height: 16),
          Text('Station program', style: theme.textTheme.titleLarge),
          const SizedBox(height: 4),
          const Text(
            'Station IDs are short scripted introductions. Playing one stops the live stream; tune in again afterwards.',
          ),
          FutureBuilder(
            key: ValueKey(station.id),
            future: _program,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const LinearProgressIndicator(
                  semanticsLabel: 'Loading station program',
                );
              }
              if (snapshot.hasError) {
                return _DiscoveryRetry(
                  'Could not load the station program.',
                  () => _tune(station),
                );
              }
              final items = snapshot.data ?? const <RadioSegment>[];
              if (items.isEmpty) {
                return const Text('This station has no program yet.');
              }
              return Column(
                children: [
                  for (final segment in items)
                    _ProgramCard(
                      segment: segment,
                      playback: _playback,
                      onMovie: _openMovie,
                      onStationId: () => unawaited(widget.live.stop()),
                    ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }
}

class _LivePanel extends StatelessWidget {
  const _LivePanel({
    required this.live,
    required this.station,
    required this.openLink,
  });
  final LiveRadio live;
  final RadioStation station;
  final Future<bool> Function(Uri uri) openLink;

  @override
  Widget build(BuildContext context) {
    if (station.streams.isEmpty) {
      return const Text('No live stream is available for this station.');
    }
    return ListenableBuilder(
      listenable: live,
      builder: (context, _) {
        final mine = live.isActive && live.station?.id == station.id;
        final provider = (mine ? live.stream : null) ?? station.streams.first;
        return Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (!mine)
                  FilledButton.icon(
                    onPressed: () => live.tune(station),
                    icon: const Icon(Icons.play_arrow),
                    label: const Text('Listen live'),
                  )
                else ...[
                  Semantics(
                    liveRegion: true,
                    child: switch (live.state) {
                      LiveState.connecting => Text(
                        'Connecting to ${provider.provider}…',
                      ),
                      LiveState.live => Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'LIVE',
                            style: TextStyle(
                              letterSpacing: 2,
                              color: LadoBColors.accent,
                            ),
                          ),
                          Text(
                            'Now playing: ${live.nowPlaying ?? station.name}',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ],
                      ),
                      _ => const Text(
                        'Could not play this station. Check your connection and try again.',
                      ),
                    },
                  ),
                  if (live.state == LiveState.connecting)
                    const Padding(
                      padding: EdgeInsets.only(top: 8),
                      child: LinearProgressIndicator(
                        semanticsLabel: 'Connecting to the station',
                      ),
                    ),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (live.state == LiveState.error)
                        FilledButton(
                          onPressed: live.retry,
                          child: const Text('Retry'),
                        ),
                      OutlinedButton.icon(
                        onPressed: live.stop,
                        icon: const Icon(Icons.stop),
                        label: const Text('Stop'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 8),
                Text('Streaming ${provider.provider}'),
                TextButton(
                  onPressed: () => openLink(Uri.parse(provider.homepageUrl)),
                  child: Text(
                    'Visit ${provider.provider}',
                    semanticsLabel:
                        'Open the website of ${provider.provider} in your browser',
                  ),
                ),
                Text(
                  'LADO B does not own, host or alter this stream.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _Dial extends StatelessWidget {
  const _Dial({
    required this.station,
    required this.stations,
    required this.onSelect,
    required this.onStep,
  });
  final RadioStation station;
  final List<RadioStation> stations;
  final ValueChanged<RadioStation> onSelect;
  final ValueChanged<int> onStep;

  @override
  Widget build(BuildContext context) {
    final multiple = stations.length > 1;
    return Card(
      color: LadoBColors.surface,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 16, 12, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    station.genre.name.toUpperCase(),
                    style: const TextStyle(
                      letterSpacing: 2,
                      color: LadoBColors.station,
                    ),
                  ),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: station.frequency,
                          style: Theme.of(context).textTheme.displayLarge,
                        ),
                        const TextSpan(text: '  FM'),
                      ],
                    ),
                    semanticsLabel: '${station.frequency} FM',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                IconButton(
                  tooltip: 'Previous station',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon: const Icon(Icons.skip_previous),
                  onPressed: multiple ? () => onStep(-1) : null,
                ),
                Expanded(
                  child: FmTuner(
                    stations: stations,
                    selected: station,
                    onSelect: onSelect,
                    onStep: onStep,
                  ),
                ),
                IconButton(
                  tooltip: 'Next station',
                  constraints: const BoxConstraints(
                    minWidth: 48,
                    minHeight: 48,
                  ),
                  icon: const Icon(Icons.skip_next),
                  onPressed: multiple ? () => onStep(1) : null,
                ),
              ],
            ),
            const SizedBox(height: 6),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    station.name,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  Text(station.tagline),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgramCard extends StatelessWidget {
  const _ProgramCard({
    required this.segment,
    required this.playback,
    required this.onMovie,
    required this.onStationId,
  });
  final RadioSegment segment;
  final RadioPlayback playback;
  final void Function(int) onMovie;
  final VoidCallback onStationId;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(segment.title, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          if (!playback.supports(segment))
            const Text(
              'Audio is unavailable for this entry. Read the transcript below.',
            )
          else
            ListenableBuilder(
              listenable: playback,
              builder: (context, _) {
                final active = playback.activeSegmentId == segment.id;
                final state = active ? playback.state : RadioState.idle;
                final label = switch (state) {
                  RadioState.loading => 'Loading introduction…',
                  RadioState.playing => 'Pause introduction',
                  RadioState.paused => 'Resume introduction',
                  RadioState.failed => 'Retry introduction',
                  RadioState.idle => 'Play introduction',
                };
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    FilledButton.icon(
                      onPressed: state == RadioState.loading
                          ? null
                          : () {
                              if (state != RadioState.playing) onStationId();
                              playback.toggle(segment);
                            },
                      icon: Icon(
                        state == RadioState.playing
                            ? Icons.pause
                            : Icons.play_arrow,
                      ),
                      label: Text(
                        label,
                        semanticsLabel: '$label: ${segment.title}',
                      ),
                    ),
                    if (state == RadioState.failed)
                      Semantics(
                        liveRegion: true,
                        child: Text(
                          'Audio could not play. The transcript and film are still available.',
                        ),
                      ),
                  ],
                );
              },
            ),
          const SizedBox(height: 8),
          Text('Transcript', style: Theme.of(context).textTheme.labelLarge),
          Text(segment.transcript),
          if (segment.soundtrack case final score?) ...[
            const SizedBox(height: 8),
            Text('Soundtrack note: ${score.title}'),
            Text(score.credit),
          ],
          if (segment.movie case final movie?)
            TextButton(
              onPressed: () => onMovie(movie.id),
              child: Text('Open ${movie.title}'),
            ),
        ],
      ),
    ),
  );
}

class _DiscoveryRetry extends StatelessWidget {
  const _DiscoveryRetry(this.message, this.retry);
  final String message;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(message),
      TextButton(onPressed: retry, child: const Text('Try again')),
    ],
  );
}
