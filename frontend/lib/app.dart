import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'core/theme/lado_b_theme.dart';
import 'features/readiness/health_controller.dart';
import 'features/readiness/health_repository.dart';
import 'shared/brand_mark.dart';

class LadoBApp extends StatelessWidget {
  const LadoBApp({super.key, required this.healthRepository});

  final HealthRepository healthRepository;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'LADO B',
      debugShowCheckedModeBanner: false,
      theme: ladoBTheme(),
      home: _Shell(healthRepository: healthRepository),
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
  const _Shell({required this.healthRepository});
  final HealthRepository healthRepository;

  @override
  State<_Shell> createState() => _ShellState();
}

class _ShellState extends State<_Shell> {
  late final HealthController _health;
  _Destination _selected = _Destination.home;

  @override
  void initState() {
    super.initState();
    _health = HealthController(widget.healthRepository);
    unawaited(_health.refresh());
  }

  @override
  void dispose() {
    _health.dispose();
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
              IconButton(
                tooltip: 'Credits and licenses',
                icon: const Icon(Icons.info_outline),
                onPressed: () => showLicensePage(
                  context: context,
                  applicationName: 'LADO B',
                ),
              ),
            ],
          ),
          bottomNavigationBar: wide
              ? null
              : NavigationBar(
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
                        children: [
                          if (_selected == _Destination.home)
                            _Home(health: _health)
                          else
                            _Preview(destination: _selected),
                        ],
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
}

class _Home extends StatelessWidget {
  const _Home({required this.health});
  final HealthController health;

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
                  'FOUNDATION PREVIEW',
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
                  'Discover a film through its music, find what is showing, and choose your seat.',
                  style: text.bodyLarge?.copyWith(color: LadoBColors.muted),
                ),
                const SizedBox(height: 20),
                const _FrequencyRule(),
              ],
            ),
          ),
        ),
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
