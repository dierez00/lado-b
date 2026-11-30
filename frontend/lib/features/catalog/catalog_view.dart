import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/theme/lado_b_theme.dart';
import '../accounts/session_controller.dart';
import '../cinema/cinema_pages.dart';
import '../cinema/cinema_repository.dart';
import '../discovery/discovery_repository.dart';
import '../discovery/frequency_view.dart';
import '../engagement/engagement_repository.dart';
import '../engagement/movie_engagement.dart';
import 'catalog_controller.dart';
import 'catalog_repository.dart';

class CatalogView extends StatefulWidget {
  const CatalogView({
    super.key,
    required this.controller,
    required this.repository,
    this.engagement,
    this.session,
    this.cinema,
    this.discovery,
  });

  final CatalogController controller;
  final CatalogRepository repository;
  final EngagementRepository? engagement;
  final SessionController? session;
  final CinemaRepository? cinema;
  final DiscoveryRepository? discovery;

  @override
  State<CatalogView> createState() => _CatalogViewState();
}

class _CatalogViewState extends State<CatalogView> {
  @override
  void initState() {
    super.initState();
    unawaited(widget.controller.start());
  }

  void _open(Movie movie) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MovieDetail(
          movieId: movie.id,
          initialMovie: movie,
          repository: widget.repository,
          engagement: widget.engagement,
          session: widget.session,
          cinema: widget.cinema,
          discovery: widget.discovery,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = widget.controller;
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'THE FILM INDEX',
            style: theme.textTheme.labelLarge?.copyWith(
              letterSpacing: 2,
              color: LadoBColors.accent,
            ),
          ),
          const SizedBox(height: 4),
          Semantics(
            header: true,
            child: Text('Movies', style: theme.textTheme.headlineMedium),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final shelf in CatalogShelf.values)
                ChoiceChip(
                  label: Text(shelf.label),
                  selected: controller.shelf == shelf,
                  onSelected: (_) => controller.select(shelf),
                ),
            ],
          ),
          if (controller.shelf != CatalogShelf.nowShowing) ...[
            const SizedBox(height: 12),
            _CatalogFilters(
              key: ValueKey(controller.shelf),
              controller: controller,
            ),
          ],
          const SizedBox(height: 20),
          if (controller.movies.isNotEmpty)
            LayoutBuilder(
              builder: (context, constraints) {
                final width = constraints.maxWidth;
                final largeText =
                    MediaQuery.textScalerOf(context).scale(1) > 1.3;
                final itemWidth = width >= 460 && !largeText
                    ? (width - 12) / 2
                    : width;
                return Wrap(
                  spacing: 12,
                  runSpacing: 12,
                  children: [
                    for (final movie in controller.movies)
                      SizedBox(
                        width: itemWidth,
                        child: _MovieCard(
                          movie: movie,
                          open: () => _open(movie),
                        ),
                      ),
                  ],
                );
              },
            ),
          if (controller.loading) ...[
            const SizedBox(height: 12),
            const LinearProgressIndicator(semanticsLabel: 'Loading films'),
          ] else if (controller.error != null) ...[
            Text(
              controller.error!,
              style: TextStyle(color: theme.colorScheme.error),
            ),
            TextButton(
              onPressed: controller.load,
              child: const Text('Try again'),
            ),
          ] else if (controller.movies.isEmpty)
            Text(switch (controller.shelf) {
              CatalogShelf.nowShowing => 'No local screenings are scheduled. Browse the archive or upcoming releases.',
              CatalogShelf.upcoming =>
                'No upcoming releases match your filters.',
              CatalogShelf.archive => 'No movies match your filters.',
            })
          else if (controller.hasMore) ...[
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => controller.load(more: true),
              child: const Text('Load more movies'),
            ),
          ],
        ],
      ),
    );
  }
}

class _CatalogFilters extends StatefulWidget {
  const _CatalogFilters({super.key, required this.controller});
  final CatalogController controller;

  @override
  State<_CatalogFilters> createState() => _CatalogFiltersState();
}

class _CatalogFiltersState extends State<_CatalogFilters> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.controller.title);
  late final _year = TextEditingController(
    text: widget.controller.year?.toString(),
  );
  late int? _genre = widget.controller.genreId;
  late String? _sort = widget.controller.sort;

  @override
  void dispose() {
    _title.dispose();
    _year.dispose();
    super.dispose();
  }

  void _apply() {
    if (!(_form.currentState?.validate() ?? false)) return;
    FocusScope.of(context).unfocus();
    unawaited(
      widget.controller.apply(
        title: _title.text,
        year: int.tryParse(_year.text.trim()),
        genreId: _genre,
        sort: _sort,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Form(
      key: _form,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextFormField(
            controller: _title,
            textInputAction: TextInputAction.search,
            maxLength: 100,
            decoration: const InputDecoration(
              labelText: 'Movie title',
              prefixIcon: Icon(Icons.search),
            ),
            onFieldSubmitted: (_) => _apply(),
          ),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              SizedBox(
                width: 105,
                child: TextFormField(
                  controller: _year,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(labelText: 'Year'),
                  validator: (value) {
                    final input = (value ?? '').trim();
                    if (input.isEmpty) return null;
                    final year = int.tryParse(input);
                    return year != null && year >= 1888 && year <= 2200
                        ? null
                        : 'Invalid year';
                  },
                ),
              ),
              SizedBox(
                width: 160,
                child: DropdownButtonFormField<int>(
                  initialValue: _genre,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Genre'),
                  items: [
                    const DropdownMenuItem<int>(
                      value: null,
                      child: Text('All genres'),
                    ),
                    for (final genre in widget.controller.genres)
                      DropdownMenuItem(
                        value: genre.id,
                        child: Text(
                          genre.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) => setState(() => _genre = value),
                ),
              ),
              SizedBox(
                width: 138,
                child: DropdownButtonFormField<String>(
                  initialValue: _sort,
                  isExpanded: true,
                  decoration: const InputDecoration(labelText: 'Sort'),
                  items: const [
                    DropdownMenuItem<String>(
                      value: null,
                      child: Text('Default'),
                    ),
                    DropdownMenuItem(
                      value: 'popularity',
                      child: Text('Popularity'),
                    ),
                    DropdownMenuItem(value: 'release', child: Text('Release')),
                    DropdownMenuItem(value: 'rating', child: Text('Rating')),
                  ],
                  onChanged: (value) => setState(() => _sort = value),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: _apply, child: const Text('Apply filters')),
        ],
      ),
    );
  }
}

class _MovieCard extends StatelessWidget {
  const _MovieCard({required this.movie, required this.open});

  final Movie movie;
  final VoidCallback open;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final days = movie.daysUntilRelease;
    return Card(
      color: LadoBColors.surface,
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 53, height: 79, child: _Poster(movie: movie)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(movie.title, style: theme.textTheme.titleMedium),
                    if (movie.releaseYear != null)
                      Text(
                        '${movie.releaseYear}',
                        style: theme.textTheme.bodySmall,
                      ),
                    if (days != null && days > 0)
                      Text(
                        days == 1 ? 'In 1 day' : 'In $days days',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: LadoBColors.accent,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Poster with a placeholder while it loads and when it is missing or fails.
/// In a list the title sits next to it, so it is hidden from screen readers;
/// on the details page ([labelled]) it is announced as an image.
class _Poster extends StatelessWidget {
  const _Poster({required this.movie, this.labelled = false});
  final Movie movie;
  final bool labelled;

  @override
  Widget build(BuildContext context) {
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        color: LadoBColors.background,
        border: Border.all(color: LadoBColors.station),
      ),
      child: const Center(
        child: Icon(Icons.movie_outlined, color: LadoBColors.station),
      ),
    );
    final url = movie.posterUrl;
    final Widget image = url == null
        ? fallback
        : Image.network(
            url,
            fit: BoxFit.cover,
            loadingBuilder: (_, child, progress) =>
                progress == null ? child : fallback,
            errorBuilder: (_, _, _) => fallback,
          );
    if (!labelled) return ExcludeSemantics(child: image);
    return Semantics(
      image: true,
      label: url == null
          ? 'No poster available for ${movie.title}'
          : 'Poster of ${movie.title}',
      child: ExcludeSemantics(child: image),
    );
  }
}

class MovieDetail extends StatefulWidget {
  const MovieDetail({
    super.key,
    required this.movieId,
    required this.repository,
    this.initialMovie,
    this.engagement,
    this.session,
    this.cinema,
    this.discovery,
  });

  final int movieId;
  final Movie? initialMovie;
  final CatalogRepository repository;
  final EngagementRepository? engagement;
  final SessionController? session;
  final CinemaRepository? cinema;
  final DiscoveryRepository? discovery;

  @override
  State<MovieDetail> createState() => _MovieDetailState();
}

class _MovieDetailState extends State<MovieDetail> {
  late Future<Movie> _details;

  @override
  void initState() {
    super.initState();
    _details = widget.repository.movie(widget.movieId);
  }

  Future<void> _openTrailer(Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('The trailer could not be opened.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Movie details')),
      body: SafeArea(
        child: Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 640),
            child: FutureBuilder<Movie>(
              future: _details,
              builder: (context, snapshot) {
                final movie = snapshot.data ?? widget.initialMovie;
                if (movie == null) {
                  if (snapshot.connectionState != ConnectionState.done) {
                    return const LinearProgressIndicator(
                      semanticsLabel: 'Loading details',
                    );
                  }
                  return Center(
                    child: TextButton(
                      onPressed: () => setState(() {
                        _details = widget.repository.movie(widget.movieId);
                      }),
                      child: const Text('Retry loading details'),
                    ),
                  );
                }
                final trailer = Uri.tryParse(movie.trailerUrl ?? '');
                final canPlay =
                    trailer != null &&
                    trailer.scheme == 'https' &&
                    trailer.host == 'www.youtube.com';
                return ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    if (snapshot.connectionState != ConnectionState.done)
                      const LinearProgressIndicator(
                        semanticsLabel: 'Loading details',
                      ),
                    if (snapshot.hasError)
                      TextButton(
                        onPressed: () => setState(() {
                          _details = widget.repository.movie(movie.id);
                        }),
                        child: const Text('Retry loading details'),
                      ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: 112,
                      height: 168,
                      child: UnconstrainedBox(
                        child: SizedBox(
                          width: 112,
                          height: 168,
                          child: _Poster(movie: movie, labelled: true),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Semantics(
                      header: true,
                      child: Text(
                        movie.title,
                        style: theme.textTheme.headlineMedium,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      movie.releaseDate == null
                          ? 'Release date not confirmed'
                          : 'Release: ${movie.releaseDate}',
                    ),
                    if (movie.daysUntilRelease case final int days
                        when days > 0)
                      Text(
                        days == 1
                            ? '1 day until release'
                            : '$days days until release',
                      ),
                    Text(
                      movie.classification == null
                          ? 'Not classified'
                          : 'Classification: ${movie.classification}',
                    ),
                    if (movie.runtimeMinutes != null)
                      Text('${movie.runtimeMinutes} minutes'),
                    if (movie.catalogRating != null)
                      Text(
                        'Catalog rating: ${movie.catalogRating!.toStringAsFixed(1)}/10',
                      ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        for (final genre in movie.genres)
                          Chip(label: Text(genre.name)),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Text(movie.synopsis ?? 'No synopsis is available.'),
                    const SizedBox(height: 20),
                    if (canPlay)
                      FilledButton(
                        onPressed: () => _openTrailer(trailer),
                        child: const Text('Watch trailer on YouTube'),
                      )
                    else
                      const Text('No official trailer is available.'),
                    if ((widget.cinema, widget.session) case (
                      final cinema?,
                      final session?,
                    ))
                      OutlinedButton.icon(
                        icon: const Icon(Icons.event_seat_outlined),
                        label: const Text('View showtimes'),
                        onPressed: () => Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => ShowtimesPage(
                              movieId: movie.id,
                              title: movie.title,
                              repository: cinema,
                              session: session,
                            ),
                          ),
                        ),
                      ),
                    if (widget.discovery case final discovery?)
                      MovieSoundtracks(
                        key: ValueKey(movie.id),
                        repository: discovery,
                        movieId: movie.id,
                      ),
                    if (movie.source == 'tmdb')
                      const Text(
                        'Movie data supplied by The Movie Database (TMDB).',
                      ),
                    if ((widget.engagement, widget.session) case (
                      final engagement?,
                      final account?,
                    )) ...[
                      const SizedBox(height: 24),
                      MovieEngagement(
                        movieId: movie.id,
                        repository: engagement,
                        session: account,
                      ),
                    ],
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
