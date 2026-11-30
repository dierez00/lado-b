import 'dart:async';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import 'core/theme/lado_b_theme.dart';
import 'features/accounts/account_repository.dart';
import 'features/accounts/profile_view.dart';
import 'features/accounts/session_controller.dart';
import 'features/accounts/session_store.dart';
import 'features/catalog/catalog_controller.dart';
import 'features/catalog/catalog_repository.dart';
import 'features/catalog/catalog_view.dart';
import 'features/cinema/admin_pages.dart';
import 'features/cinema/admin_repository.dart';
import 'features/cinema/cinema_pages.dart';
import 'features/cinema/cinema_repository.dart';
import 'features/discovery/discovery_repository.dart';
import 'features/discovery/frequency_view.dart';
import 'features/discovery/live_radio.dart';
import 'features/discovery/mini_player.dart';
import 'features/discovery/on_air_view.dart';
import 'features/engagement/engagement_pages.dart';
import 'features/engagement/engagement_repository.dart';
import 'features/readiness/health_controller.dart';
import 'features/readiness/health_repository.dart';
import 'shared/brand_mark.dart';

class LadoBApp extends StatelessWidget {
  const LadoBApp({
    super.key,
    required this.healthRepository,
    this.apiConfigured = true,
    this.accounts,
    this.sessionStore,
    this.catalog,
    this.engagement,
    this.cinema,
    this.admin,
    this.discovery,
    this.liveRadio,
  });

  final HealthRepository healthRepository;
  final bool apiConfigured;
  final AccountRepository? accounts;
  final SessionStore? sessionStore;
  final CatalogRepository? catalog;
  final EngagementRepository? engagement;
  final CinemaRepository? cinema;
  final AdminRepository? admin;
  final DiscoveryRepository? discovery;

  /// Live internet radio. Owned by the caller so it outlives every tab.
  final LiveRadio? liveRadio;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LADO B',
      debugShowCheckedModeBanner: false,
      theme: ladoBTheme(),
      home: _Shell(
        healthRepository: healthRepository,
        apiConfigured: apiConfigured,
        accounts: accounts,
        sessionStore: sessionStore,
        catalog: catalog,
        engagement: engagement,
        cinema: cinema,
        admin: admin,
        discovery: discovery,
        liveRadio: liveRadio,
      ),
    );
  }
}

enum _Destination {
  home('Home', Icons.home_outlined, ''),
  movies(
    'Movies',
    Icons.movie_outlined,
    'The movie catalog is not available in this preview.',
  ),
  radio(
    'ON AIR',
    Icons.radio_outlined,
    'Station selection and playback are not available in this preview.',
  ),
  forYou(
    'For You',
    Icons.auto_awesome_outlined,
    'Personalized picks are not available in this preview.',
  ),
  profile(
    'Profile',
    Icons.person_outline,
    'Account features are not available in this preview.',
  );

  const _Destination(this.label, this.icon, this.previewMessage);

  final String label;
  final IconData icon;
  final String previewMessage;
}

class _Shell extends StatefulWidget {
  const _Shell({
    required this.healthRepository,
    required this.apiConfigured,
    required this.accounts,
    required this.sessionStore,
    required this.catalog,
    required this.engagement,
    required this.cinema,
    required this.admin,
    required this.discovery,
    required this.liveRadio,
  });

  final HealthRepository healthRepository;
  final bool apiConfigured;
  final AccountRepository? accounts;
  final SessionStore? sessionStore;
  final CatalogRepository? catalog;
  final EngagementRepository? engagement;
  final CinemaRepository? cinema;
  final AdminRepository? admin;
  final DiscoveryRepository? discovery;
  final LiveRadio? liveRadio;

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  late final HealthController _health;
  late final CatalogController? _catalog;
  late final SessionController? _session;
  _Destination _selected = _Destination.home;

  @override
  void initState() {
    super.initState();
    _health = HealthController(
      widget.healthRepository,
      configured: widget.apiConfigured,
    );
    unawaited(_health.refresh());
    final catalog = widget.catalog;
    _catalog = catalog == null ? null : CatalogController(catalog);
    final accounts = widget.accounts;
    final store = widget.sessionStore;
    _session = accounts == null || store == null
        ? null
        : SessionController(accounts, store);
    if (_session case final session?) unawaited(session.restore());
  }

  @override
  void dispose() {
    _health.dispose();
    _catalog?.dispose();
    _session?.dispose();
    super.dispose();
  }

  void _select(int index) {
    setState(() => _selected = _Destination.values[index]);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, limits) {
        final wide = limits.maxWidth >= 720 && limits.maxHeight >= 400;
        final showAllLabels =
            limits.maxWidth >= 370 &&
            MediaQuery.textScalerOf(context).scale(1) <= 1.25;
        return Scaffold(
          appBar: AppBar(
            title: const Row(
              children: [
                BrandMark(),
                SizedBox(width: 8),
                Text(
                  'LADO B',
                  style: TextStyle(
                    letterSpacing: 2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
            actions: [
              if (widget.engagement != null &&
                  _session != null &&
                  widget.catalog != null)
                IconButton(
                  tooltip: 'Notifications',
                  icon: const Icon(Icons.notifications_outlined),
                  onPressed: _openInbox,
                ),
              IconButton(
                tooltip: 'Credits and licenses',
                icon: const Icon(Icons.info_outline),
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => _Credits(discovery: widget.discovery),
                  ),
                ),
              ),
            ],
          ),
          bottomNavigationBar: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (widget.liveRadio case final radio?)
                MiniPlayer(
                  radio: radio,
                  onOpen: () => _select(_Destination.radio.index),
                ),
              if (!wide)
                NavigationBar(
                  selectedIndex: _selected.index,
                  labelBehavior: showAllLabels
                      ? NavigationDestinationLabelBehavior.alwaysShow
                      : NavigationDestinationLabelBehavior.onlyShowSelected,
                  onDestinationSelected: _select,
                  destinations: [
                    for (final item in _Destination.values)
                      NavigationDestination(
                        icon: Icon(item.icon),
                        label: item.label,
                      ),
                  ],
                ),
            ],
          ),
          body: SafeArea(
            bottom: wide,
            child: Row(
              children: [
                if (wide)
                  NavigationRail(
                    scrollable: true,
                    selectedIndex: _selected.index,
                    onDestinationSelected: _select,
                    labelType: NavigationRailLabelType.all,
                    destinations: [
                      for (final item in _Destination.values)
                        NavigationRailDestination(
                          icon: Icon(item.icon),
                          label: Text(item.label),
                        ),
                    ],
                  ),
                Expanded(
                  child: Align(
                    alignment: Alignment.topCenter,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
                        children: [_destination()],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _openInbox() async {
    final session = _session;
    final engagement = widget.engagement;
    final catalog = widget.catalog;
    if (session == null || engagement == null || catalog == null) return;
    if (!await requireSignIn(context, session) || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => InboxPage(
          session: session,
          repository: engagement,
          catalog: catalog,
          cinema: widget.cinema,
          discovery: widget.discovery,
        ),
      ),
    );
  }

  Future<void> _openDiscoveryMovie(int id) async {
    final catalog = widget.catalog;
    if (!mounted || catalog == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MovieDetail(
          movieId: id,
          repository: catalog,
          session: _session,
          engagement: widget.engagement,
          cinema: widget.cinema,
          discovery: widget.discovery,
        ),
      ),
    );
  }

  void _openStationFrequency(RadioStation station) {
    final discovery = widget.discovery;
    final session = _session;
    if (discovery == null || session == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (routeContext) => Scaffold(
          appBar: AppBar(title: const Text('Station recommendations')),
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    FrequencyView(
                      repository: discovery,
                      session: session,
                      station: station,
                      onMovie: _openDiscoveryMovie,
                      onPreferences: () {
                        Navigator.of(routeContext).pop();
                        _select(_Destination.profile.index);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _destination() {
    final catalog = widget.catalog;
    final engagement = widget.engagement;
    final session = _session;
    final cinema = widget.cinema;
    final admin = widget.admin;
    final discovery = widget.discovery;
    return switch (_selected) {
      _Destination.home => _Home(
        health: _health,
        onBrowse: catalog == null
            ? null
            : () => _select(_Destination.movies.index),
        onRadio: discovery == null
            ? null
            : () => _select(_Destination.radio.index),
        onProfile: session == null
            ? null
            : () => _select(_Destination.profile.index),
        onEvents: engagement == null
            ? null
            : () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => EventsPage(repository: engagement),
                ),
              ),
      ),
      _Destination.movies when _catalog != null && catalog != null =>
        CatalogView(
          controller: _catalog,
          repository: catalog,
          engagement: engagement,
          session: session,
          cinema: cinema,
          discovery: discovery,
        ),
      _Destination.radio when discovery != null && widget.liveRadio != null =>
        OnAirView(
          live: widget.liveRadio!,
          repository: discovery,
          onMovie: _openDiscoveryMovie,
          onFrequency: _openStationFrequency,
        ),
      _Destination.forYou when discovery != null && session != null =>
        FrequencyView(
          repository: discovery,
          session: session,
          onMovie: _openDiscoveryMovie,
          onPreferences: () => _select(_Destination.profile.index),
        ),
      _Destination.profile when session != null && catalog != null =>
        ProfileView(
          session: session,
          catalog: catalog,
          onReservations: cinema == null
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        ReservationsPage(session: session, repository: cinema),
                  ),
                ),
          onAdmin: cinema == null || admin == null
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => AdminPage(
                      session: session,
                      admin: admin,
                      cinema: cinema,
                      catalog: catalog,
                    ),
                  ),
                ),
          onFavorites: engagement == null
              ? null
              : () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => FavoritesPage(
                      session: session,
                      repository: engagement,
                      catalog: catalog,
                      cinema: cinema,
                      discovery: discovery,
                    ),
                  ),
                ),
        ),
      _ => _Preview(destination: _selected),
    };
  }
}

class _Credits extends StatelessWidget {
  const _Credits({this.discovery});

  final DiscoveryRepository? discovery;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Credits')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text('LADO B', style: Theme.of(context).textTheme.headlineMedium),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: SvgPicture.asset(
                'assets/credits/tmdb.svg',
                width: 100,
                semanticsLabel: 'The Movie Database (TMDB)',
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'This product uses the TMDB API but is not endorsed or certified by TMDB.',
            ),
            const SizedBox(height: 8),
            const Text(
              'Film titles, synopses, genres, posters and trailer links come from TMDB. Cinemas, showtimes, events and seat availability are simulated for demonstration.',
            ),
            if (discovery case final repository?) ...[
              const SizedBox(height: 16),
              Text(
                'Radio streams',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const Text(
                'ON AIR plays public internet radio streams from the providers below. LADO B does not own, host, record or alter them, and each stream belongs to its provider.',
              ),
              _StreamProviders(repository),
            ],
            const SizedBox(height: 16),
            OutlinedButton(
              onPressed: () =>
                  showLicensePage(context: context, applicationName: 'LADO B'),
              child: const Text('Open source licenses'),
            ),
          ],
        ),
      ),
    );
  }
}

class _Home extends StatelessWidget {
  const _Home({
    required this.health,
    this.onBrowse,
    this.onProfile,
    this.onEvents,
    this.onRadio,
  });
  final HealthController health;
  final VoidCallback? onBrowse;
  final VoidCallback? onProfile;
  final VoidCallback? onEvents;
  final VoidCallback? onRadio;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: LadoBColors.surface,
            border: Border.all(
              color: LadoBColors.station.withValues(alpha: 0.42),
            ),
            borderRadius: BorderRadius.circular(16),
          ),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  onBrowse == null ? 'FOUNDATION PREVIEW' : 'CINEMA DISCOVERY',
                  style: text.labelLarge?.copyWith(
                    letterSpacing: 2,
                    color: LadoBColors.accent,
                  ),
                ),
                const SizedBox(height: 16),
                Semantics(
                  header: true,
                  child: Text(
                    'Every story has another side.',
                    style: text.displayLarge,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Explore the film archive and find your next release.',
                  style: text.bodyLarge?.copyWith(color: LadoBColors.muted),
                ),
                const SizedBox(height: 20),
                const _FrequencyRule(),
              ],
            ),
          ),
        ),
        if (onBrowse != null) ...[
          const SizedBox(height: 16),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              FilledButton(
                onPressed: onBrowse,
                child: const Text('Browse movies'),
              ),
              if (onEvents != null)
                OutlinedButton(
                  onPressed: onEvents,
                  child: const Text('Cinema events'),
                ),
              if (onRadio != null)
                OutlinedButton(
                  onPressed: onRadio,
                  child: const Text('Tune in to ON AIR'),
                ),
              if (onProfile != null)
                OutlinedButton(
                  onPressed: onProfile,
                  child: const Text('Open profile'),
                ),
            ],
          ),
        ],
        const SizedBox(height: 24),
        Semantics(
          header: true,
          child: Text('Service status', style: text.headlineMedium),
        ),
        const SizedBox(height: 8),
        ListenableBuilder(
          listenable: health,
          builder: (context, _) => _StatusPanel(health: health),
        ),
      ],
    );
  }
}

class _StatusPanel extends StatelessWidget {
  const _StatusPanel({required this.health});
  final HealthController health;

  @override
  Widget build(BuildContext context) {
    final (icon, label, description) = switch (health.status) {
      BackendStatus.checking => (
        Icons.sync,
        'Checking connection',
        'Contacting the cinema service.',
      ),
      BackendStatus.connected => (
        Icons.check_circle_outline,
        'Service connected',
        'The API and its database are ready.',
      ),
      BackendStatus.unavailable => (
        Icons.cloud_off_outlined,
        'Service unavailable',
        'Start the local API and database, then try again.',
      ),
      BackendStatus.misconfigured => (
        Icons.lock_outline,
        'Secure connection required',
        'This build needs a secure HTTPS API address. Rebuild the app with an HTTPS API_BASE_URL.',
      ),
    };
    return Card(
      margin: EdgeInsets.zero,
      color: LadoBColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Semantics(
              liveRegion: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ExcludeSemantics(
                    child: Icon(icon, color: LadoBColors.accent),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          label,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          description,
                          style: const TextStyle(color: LadoBColors.muted),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (health.status == BackendStatus.unavailable) ...[
              const SizedBox(height: 8),
              TextButton(
                onPressed: health.refresh,
                child: const Text('Try again'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Preview extends StatelessWidget {
  const _Preview({required this.destination});
  final _Destination destination;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 20),
        Semantics(
          header: true,
          child: Text(destination.label, style: text.displayLarge),
        ),
        const SizedBox(height: 16),
        if (destination == _Destination.radio) ...[
          const _FrequencyRule(),
          const SizedBox(height: 16),
        ],
        Text(destination.previewMessage, style: text.bodyLarge),
      ],
    );
  }
}

class _FrequencyRule extends StatelessWidget {
  const _FrequencyRule();

  @override
  Widget build(BuildContext context) {
    // A decorative tuning scale, not an interactive dial in this release.
    return ExcludeSemantics(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < 17; i++)
            Container(
              width: i == 10 ? 3 : 2,
              height: i == 10 ? 20 : (i % 4 == 0 ? 12 : 6),
              color: i == 10 ? LadoBColors.accent : LadoBColors.station,
            ),
        ],
      ),
    );
  }
}

class _StreamProviders extends StatelessWidget {
  const _StreamProviders(this.repository);

  final DiscoveryRepository repository;

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: repository.stations(),
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator(
          semanticsLabel: 'Loading stream providers',
        );
      }
      final providers = <String, String>{
        for (final station in snapshot.data ?? const <RadioStation>[])
          for (final stream in station.streams)
            stream.provider: stream.homepageUrl,
      };
      if (providers.isEmpty) {
        return const Text('The provider list is not available right now.');
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final entry in providers.entries)
            TextButton(
              onPressed: () => openExternalLink(Uri.parse(entry.value)),
              child: Text(
                '${entry.key} (${Uri.parse(entry.value).host})',
                textAlign: TextAlign.start,
              ),
            ),
        ],
      );
    },
  );
}
