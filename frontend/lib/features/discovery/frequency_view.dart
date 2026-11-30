import 'package:material_ui/material_ui.dart';

import '../../core/theme/lado_b_theme.dart';
import '../accounts/profile_view.dart';
import '../accounts/session_controller.dart';
import 'discovery_repository.dart';

class FrequencyView extends StatefulWidget {
  const FrequencyView({
    super.key,
    required this.repository,
    required this.session,
    required this.onMovie,
    required this.onPreferences,
    this.station,
  });

  final DiscoveryRepository repository;
  final SessionController session;

  /// Opens a movie detail and completes when the user returns from it.
  final Future<void> Function(int movieId) onMovie;
  final VoidCallback onPreferences;
  final RadioStation? station;

  @override
  State<FrequencyView> createState() => _FrequencyViewState();
}

class _FrequencyViewState extends State<FrequencyView> {
  String? _owner;
  Future<FrequencyResult>? _result;

  String? get _sessionKey {
    final signedIn = widget.session.status == SessionStatus.signedIn;
    final account = widget.session.account;
    return signedIn && account != null
        ? '${account.id}:${account.preferredGenreIds.join(',')}'
        : null;
  }

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_sessionChanged);
    _owner = _sessionKey;
    if (_owner != null) _result = _load();
  }

  @override
  void dispose() {
    widget.session.removeListener(_sessionChanged);
    super.dispose();
  }

  void _sessionChanged() {
    if (!mounted) return;
    final next = _sessionKey;
    setState(() {
      if (next != _owner) {
        _owner = next;
        _result = next == null ? null : _load();
      }
    });
  }

  Future<void> _openMovie(int movieId) async {
    final owner = _owner;
    await widget.onMovie(movieId);
    // Saving or reviewing in the detail changes ranking eligibility.
    if (!mounted || owner == null || owner != _owner) return;
    setState(() {
      _result = _load();
    });
  }

  Future<FrequencyResult> _load() => widget.session.authorized(
    (token) =>
        widget.repository.recommendations(token, stationId: widget.station?.id),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final station = widget.station;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'LADO B RECOMMENDATIONS',
          style: theme.textTheme.labelLarge?.copyWith(
            letterSpacing: 2,
            color: LadoBColors.accent,
          ),
        ),
        Semantics(
          header: true,
          child: Text('YOUR FREQUENCY', style: theme.textTheme.headlineMedium),
        ),
        if (station != null) Text('${station.name} · ${station.genre.name}'),
        const SizedBox(height: 12),
        if (_owner == null)
          switch (widget.session.status) {
            SessionStatus.checking => const LinearProgressIndicator(
              semanticsLabel: 'Checking your account',
            ),
            _ => Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Sign in to see film recommendations based on your preferences, favorites, and ratings.',
                ),
                TextButton(
                  onPressed: () => requireSignIn(context, widget.session),
                  child: const Text('Sign in for recommendations'),
                ),
              ],
            ),
          }
        else ...[
          FutureBuilder(
            key: ValueKey(_owner),
            future: _result,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const LinearProgressIndicator(
                  semanticsLabel: 'Loading recommendations',
                );
              }
              if (snapshot.hasError) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text('Could not load recommendations.'),
                    TextButton(
                      onPressed: () => setState(() {
                        _result = _load();
                      }),
                      child: const Text('Try again'),
                    ),
                  ],
                );
              }
              final results = snapshot.requireData;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    results.isPopular ? 'Popular picks' : 'Matched for you',
                    style: theme.textTheme.titleLarge,
                  ),
                  const SizedBox(height: 6),
                  if (results.isPopular)
                    const Text(
                      'Build your taste profile to start getting personalized matches.',
                    ),
                  if (results.items.isEmpty)
                    Text(
                      station == null
                          ? 'No eligible matches right now. Try choosing more preferred genres.'
                          : 'No eligible matches in this station. Try another station or update your preferences.',
                    ),
                  for (final item in results.items)
                    Card(
                      child: ListTile(
                        title: Text(item.movie.title),
                        subtitle: item.reason == null
                            ? null
                            : Text(item.reason!),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _openMovie(item.movie.id),
                      ),
                    ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: widget.onPreferences,
            child: const Text('Edit genre preferences'),
          ),
        ],
      ],
    );
  }
}

class MovieSoundtracks extends StatefulWidget {
  const MovieSoundtracks({
    super.key,
    required this.repository,
    required this.movieId,
  });
  final DiscoveryRepository repository;
  final int movieId;

  @override
  State<MovieSoundtracks> createState() => _MovieSoundtracksState();
}

class _MovieSoundtracksState extends State<MovieSoundtracks> {
  late Future<List<Soundtrack>> _items;

  @override
  void initState() {
    super.initState();
    _items = widget.repository.soundtracks(widget.movieId);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _items,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const SizedBox.shrink();
      }
      if (snapshot.hasError) {
        return Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: () => setState(() {
              _items = widget.repository.soundtracks(widget.movieId);
            }),
            child: const Text('Retry soundtrack notes'),
          ),
        );
      }
      final items = snapshot.data ?? const <Soundtrack>[];
      if (items.isEmpty) return const SizedBox.shrink();
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(height: 16),
          Text(
            'Soundtrack notes',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          for (final score in items) ...[Text(score.title), Text(score.credit)],
        ],
      );
    },
  );
}
