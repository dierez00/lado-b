import 'package:material_ui/material_ui.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/lado_b_theme.dart';
import '../accounts/session_controller.dart';
import '../catalog/catalog_repository.dart';
import '../catalog/catalog_view.dart';
import '../cinema/cinema_repository.dart';
import '../discovery/discovery_repository.dart';
import 'engagement_repository.dart';

class EventsPage extends StatelessWidget {
  const EventsPage({super.key, required this.repository});
  final EngagementRepository repository;

  @override
  Widget build(BuildContext context) => _PageFrame(
    title: 'Cinema events',
    child: _PageList<CinemaEvent>(
      load: (page) => repository.events(page: page),
      empty: 'No cinema events are listed.',
      buildItem: (context, event) => _ProgramTile(
        title: event.title,
        details:
            '${event.typeLabel} · ${_eventDate(context, event)} · ${event.venue}',
        icon: Icons.event_outlined,
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) =>
                EventDetail(repository: repository, eventId: event.id),
          ),
        ),
      ),
    ),
  );
}

class EventDetail extends StatefulWidget {
  const EventDetail({
    super.key,
    required this.repository,
    required this.eventId,
  });
  final EngagementRepository repository;
  final int eventId;

  @override
  State<EventDetail> createState() => _EventDetailState();
}

class _EventDetailState extends State<EventDetail> {
  late Future<CinemaEvent> _event;

  @override
  void initState() {
    super.initState();
    _event = widget.repository.event(widget.eventId);
  }

  @override
  Widget build(BuildContext context) => _PageFrame(
    title: 'Event details',
    child: FutureBuilder<CinemaEvent>(
      future: _event,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const LinearProgressIndicator(semanticsLabel: 'Loading event');
        }
        final event = snapshot.data;
        if (event == null) {
          return _Retry(
            error: snapshot.error,
            retry: () => setState(
              () => _event = widget.repository.event(widget.eventId),
            ),
          );
        }
        return ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              event.typeLabel.toUpperCase(),
              style: Theme.of(context).textTheme.labelLarge
                  ?.copyWith(color: LadoBColors.accent, letterSpacing: 2),
            ),
            const SizedBox(height: 8),
            Semantics(
              header: true,
              child: Text(
                event.title,
                style: Theme.of(context).textTheme.headlineMedium,
              ),
            ),
            const SizedBox(height: 12),
            Text(_eventDate(context, event)),
            Text(event.venue),
            const SizedBox(height: 16),
            Text(event.description),
          ],
        );
      },
    ),
  );
}

String _eventDate(BuildContext context, CinemaEvent event) {
  final local = event.startsAt.toLocal();
  final format = MaterialLocalizations.of(context);
  return '${format.formatMediumDate(local)} · ${format.formatTimeOfDay(TimeOfDay.fromDateTime(local))}';
}

class FavoritesPage extends StatefulWidget {
  const FavoritesPage({
    super.key,
    required this.session,
    required this.repository,
    required this.catalog,
    this.cinema,
    this.discovery,
  });
  final SessionController session;
  final EngagementRepository repository;
  final CatalogRepository catalog;
  final CinemaRepository? cinema;
  final DiscoveryRepository? discovery;

  @override
  State<FavoritesPage> createState() => _FavoritesPageState();
}

class _FavoritesPageState extends State<FavoritesPage> {
  late final _owner = widget.session.account?.id;
  int _revision = 0;

  Future<void> _open(Favorite favorite) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => MovieDetail(
          movieId: favorite.movie.id,
          initialMovie: favorite.movie,
          repository: widget.catalog,
          engagement: widget.repository,
          session: widget.session,
          cinema: widget.cinema,
          discovery: widget.discovery,
        ),
      ),
    );
    if (mounted) setState(() => _revision++);
  }

  @override
  Widget build(BuildContext context) => _PageFrame(
    title: 'Favorites',
    child: _PrivateContent(
      session: widget.session,
      owner: _owner,
      content: () => _PageList<Favorite>(
        key: ValueKey(_revision),
        load: (page) => widget.session.authorized(
          (token) => widget.repository.favorites(token, page: page),
        ),
        empty: 'No favorites yet. Save a movie from its details.',
        buildItem: (_, favorite) => _ProgramTile(
          title: favorite.movie.title,
          details:
              favorite.movie.releaseYear?.toString() ??
              'Release date not confirmed',
          icon: Icons.favorite_outline,
          onTap: () => _open(favorite),
        ),
      ),
    ),
  );
}

class InboxPage extends StatefulWidget {
  const InboxPage({
    super.key,
    required this.session,
    required this.repository,
    required this.catalog,
    this.cinema,
    this.discovery,
  });
  final SessionController session;
  final EngagementRepository repository;
  final CatalogRepository catalog;
  final CinemaRepository? cinema;
  final DiscoveryRepository? discovery;

  @override
  State<InboxPage> createState() => _InboxPageState();
}

class _InboxPageState extends State<InboxPage> {
  late final _owner = widget.session.account?.id;
  int _revision = 0;
  bool _opening = false;

  Future<void> _open(InboxItem item) async {
    if (_opening) return;
    setState(() => _opening = true);
    try {
      if (!item.read) {
        await widget.session.authorized(
          (token) => widget.repository.markRead(token, item.id),
        );
      }
      if (!mounted || widget.session.account?.id != _owner) return;
      if (!item.read) setState(() => _revision++);
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => item.kind == 'event'
              ? EventDetail(
                  repository: widget.repository,
                  eventId: item.sourceId,
                )
              : MovieDetail(
                  movieId: item.sourceId,
                  repository: widget.catalog,
                  engagement: widget.repository,
                  session: widget.session,
                  cinema: widget.cinema,
                  discovery: widget.discovery,
                ),
        ),
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              error is ApiFailure
                  ? error.message
                  : 'This announcement could not be opened.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _opening = false);
    }
  }

  @override
  Widget build(BuildContext context) => _PageFrame(
    title: 'Notifications',
    child: _PrivateContent(
      session: widget.session,
      owner: _owner,
      content: () => _PageList<InboxItem>(
        key: ValueKey(_revision),
        load: (page) => widget.session.authorized(
          (token) => widget.repository.inbox(token, page: page),
        ),
        empty: 'No announcements yet.',
        buildItem: (_, item) => _ProgramTile(
          title: item.title,
          details:
              '${item.read ? 'Read' : 'Unread'} · ${item.kind == 'event' ? 'Cinema event' : 'Release announcement'}',
          icon: item.read
              ? Icons.drafts_outlined
              : Icons.mark_email_unread_outlined,
          accent: !item.read,
          onTap: _opening ? null : () => _open(item),
        ),
      ),
    ),
  );
}

class _PrivateContent extends StatelessWidget {
  const _PrivateContent({
    required this.session,
    required this.owner,
    required this.content,
  });
  final SessionController session;
  final int? owner;
  final Widget Function() content;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: session,
    builder: (_, _) => owner != null && session.account?.id == owner
        ? content()
        : const Padding(
            padding: EdgeInsets.all(20),
            child: Text(
              'Your session changed. Sign in and open this screen again.',
            ),
          ),
  );
}

class _PageFrame extends StatelessWidget {
  const _PageFrame({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: child,
        ),
      ),
    ),
  );
}

class _PageList<T> extends StatefulWidget {
  const _PageList({
    super.key,
    required this.load,
    required this.empty,
    required this.buildItem,
  });
  final Future<ResultPage<T>> Function(int page) load;
  final String empty;
  final Widget Function(BuildContext, T) buildItem;

  @override
  State<_PageList<T>> createState() => _PageListState<T>();
}

class _PageListState<T> extends State<_PageList<T>> {
  int _page = 1;
  late Future<ResultPage<T>> _items;

  @override
  void initState() {
    super.initState();
    _items = widget.load(_page);
  }

  void _load(int page) => setState(() {
    _page = page;
    _items = widget.load(page);
  });

  @override
  Widget build(BuildContext context) => FutureBuilder<ResultPage<T>>(
    future: _items,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const LinearProgressIndicator(semanticsLabel: 'Loading list');
      }
      final result = snapshot.data;
      if (result == null) {
        return _Retry(error: snapshot.error, retry: () => _load(_page));
      }
      return ListView(
        padding: const EdgeInsets.all(20),
        children: [
          if (result.items.isEmpty) Text(widget.empty),
          for (final item in result.items) widget.buildItem(context, item),
          Wrap(
            spacing: 8,
            children: [
              if (_page > 1)
                OutlinedButton(
                  onPressed: () => _load(_page - 1),
                  child: const Text('Previous page'),
                ),
              if (_page * 20 < result.total)
                OutlinedButton(
                  onPressed: () => _load(_page + 1),
                  child: const Text('Next page'),
                ),
            ],
          ),
        ],
      );
    },
  );
}

class _Retry extends StatelessWidget {
  const _Retry({required this.error, required this.retry});
  final Object? error;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          error is ApiFailure
              ? (error as ApiFailure).message
              : 'This content could not be loaded.',
        ),
        TextButton(onPressed: retry, child: const Text('Try again')),
      ],
    ),
  );
}

class _ProgramTile extends StatelessWidget {
  const _ProgramTile({
    required this.title,
    required this.details,
    required this.icon,
    required this.onTap,
    this.accent = false,
  });
  final String title;
  final String details;
  final IconData icon;
  final VoidCallback? onTap;
  final bool accent;

  @override
  Widget build(BuildContext context) => Card(
    color: LadoBColors.surface,
    child: ListTile(
      leading: Icon(
        icon,
        color: accent ? LadoBColors.accent : LadoBColors.station,
      ),
      title: Text(title),
      subtitle: Text(details),
      onTap: onTap,
    ),
  );
}
