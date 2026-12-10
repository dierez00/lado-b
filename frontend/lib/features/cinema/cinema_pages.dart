import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/lado_b_theme.dart';
import '../../shared/state_message.dart';
import '../accounts/profile_view.dart';
import '../accounts/session_controller.dart';
import 'cinema_repository.dart';

class ShowtimesPage extends StatefulWidget {
  const ShowtimesPage({
    super.key,
    required this.movieId,
    required this.title,
    required this.repository,
    required this.session,
  });

  final int movieId;
  final String title;
  final CinemaRepository repository;
  final SessionController session;

  @override
  State<ShowtimesPage> createState() => _ShowtimesPageState();
}

class _ShowtimesPageState extends State<ShowtimesPage> {
  late Future<List<Cinema>> _cinemas;
  late Future<List<Showtime>> _list;
  int? _cinema;
  DateTime? _day;
  bool _more = false;
  int _page = 1;
  bool _paging = false;
  Object? _moreError;
  int _revision = 0;

  @override
  void initState() {
    super.initState();
    _cinemas = widget.repository.cinemas();
    _list = _screenings();
  }

  String? get _localDay => _day?.toIso8601String().substring(0, 10);

  Future<List<Showtime>> _screenings({
    int page = 1,
    List<Showtime> previous = const [],
  }) async {
    final revision = ++_revision;
    final data = await widget.repository.showtimes(
      widget.movieId,
      cinemaId: _cinema,
      date: _localDay,
      page: page,
    );
    final items = [...previous, ...data.items];
    if (mounted && revision == _revision) {
      _more = items.length < data.total;
      _page = page;
      _paging = false;
    }
    return items;
  }

  void _reload() {
    _moreError = null;
    _more = false;
    _page = 1;
    _list = _screenings();
  }

  // A failed page keeps the screenings already loaded and offers a retry.
  void _loadMore(List<Showtime> items) => setState(() {
    _paging = true;
    _moreError = null;
    // Cinema and date controls are disabled while paging, so no filter change
    // can overlap this request and leave a stale error behind.
    _list = _screenings(page: _page + 1, previous: items)
        .catchError((Object error) {
          _moreError = error;
          return items;
        })
        .whenComplete(() => _paging = false);
  });

  Future<void> _chooseDay() async {
    final now = DateTime.now();
    final result = await showDatePicker(
      context: context,
      initialDate: _day ?? now,
      firstDate: now.subtract(const Duration(days: 1)),
      lastDate: now.add(const Duration(days: 365)),
      helpText: 'Choose a cinema-local date',
    );
    if (result == null || !mounted) return;
    setState(() {
      _day = result;
      _reload();
    });
  }

  @override
  Widget build(BuildContext context) => _CinemaFrame(
    title: 'Showtimes',
    children: [
      Text(widget.title, style: Theme.of(context).textTheme.headlineMedium),
      const Text('Simulated showtimes. Times are local to each venue.'),
      const SizedBox(height: 16),
      FutureBuilder(
        future: _cinemas,
        builder: (context, snapshot) {
          final dropdown = DropdownButtonFormField<int>(
            initialValue: _cinema,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Cinema'),
            items: [
              const DropdownMenuItem(value: null, child: Text('All cinemas')),
              for (final venue in snapshot.data ?? const <Cinema>[])
                DropdownMenuItem(
                  value: venue.id,
                  child: Text('${venue.name} · ${venue.city}'),
                ),
            ],
            onChanged: _paging
                ? null
                : (value) => setState(() {
                    _cinema = value;
                    _reload();
                  }),
          );
          if (!snapshot.hasError) return dropdown;
          return Column(
            children: [
              StateMessage.error(
                message: 'Could not load the cinema list.',
                error: snapshot.error,
                retry: () => setState(() {
                  _cinemas = widget.repository.cinemas();
                }),
              ),
              dropdown,
            ],
          );
        },
      ),
      const SizedBox(height: 8),
      Wrap(
        spacing: 8,
        children: [
          OutlinedButton(
            onPressed: _paging ? null : _chooseDay,
            child: Text(_localDay ?? 'Choose a date'),
          ),
          if (_day != null)
            TextButton(
              onPressed: _paging
                  ? null
                  : () => setState(() {
                      _day = null;
                      _reload();
                    }),
              child: const Text('Clear date'),
            ),
        ],
      ),
      const SizedBox(height: 16),
      FutureBuilder(
        future: _list,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const StateMessage.loading('Loading screenings');
          }
          if (snapshot.hasError) {
            return StateMessage.error(
              message: 'Could not load screenings.',
              error: snapshot.error,
              retry: () => setState(_reload),
            );
          }
          final items = snapshot.data ?? const <Showtime>[];
          if (items.isEmpty) {
            return Text(
              _day == null && _cinema == null
                  ? 'No screenings are scheduled. Return to Movies to pick another film.'
                  : 'No screenings match these filters. Try a different date or cinema.',
            );
          }
          return Column(
            children: [
              for (final item in items)
                Card(
                  child: ListTile(
                    title: Text(item.localSchedule),
                    subtitle: Text(item.venueLabel),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => BookingPage(
                          showtime: item,
                          repository: widget.repository,
                          session: widget.session,
                        ),
                      ),
                    ),
                  ),
                ),
              if (_moreError != null)
                StateMessage.error(
                  message: 'Could not load more screenings.',
                  error: _moreError,
                  retry: () => _loadMore(items),
                )
              else if (_more)
                TextButton(
                  onPressed: () => _loadMore(items),
                  child: const Text('More screenings'),
                ),
            ],
          );
        },
      ),
    ],
  );
}

class BookingPage extends StatefulWidget {
  const BookingPage({
    super.key,
    required this.showtime,
    required this.repository,
    required this.session,
  });

  final Showtime showtime;
  final CinemaRepository repository;
  final SessionController session;

  @override
  State<BookingPage> createState() => _BookingPageState();
}

class _BookingPageState extends State<BookingPage> {
  List<CinemaSeat> _seats = const [];
  final Set<int> _selected = {};
  Set<int>? _uncertain;
  Reservation? _confirmed;
  int? _accountId;
  bool _loading = true;
  bool _failed = false;
  bool _busy = false;
  bool _listMode = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    widget.session.addListener(_sessionChanged);
    unawaited(_refresh());
  }

  @override
  void dispose() {
    widget.session.removeListener(_sessionChanged);
    super.dispose();
  }

  void _sessionChanged() {
    if (_accountId == null || widget.session.account?.id == _accountId) return;
    setState(() {
      _accountId = null;
      _confirmed = null;
      _uncertain = null;
      _busy = false;
      _selected.clear();
      _message = 'Your account changed. Choose your seats again.';
    });
  }

  Future<void> _refresh() async {
    setState(() {
      _loading = true;
      _failed = false;
    });
    try {
      final seats = await widget.repository.seats(widget.showtime.id);
      if (!mounted) return;
      setState(() {
        _seats = seats;
        final available = seats
            .where((seat) => seat.available)
            .map((seat) => seat.id)
            .toSet();
        _selected.removeWhere((id) => !available.contains(id));
      });
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _confirm() async {
    if (_busy || _uncertain != null || _selected.isEmpty) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      if (!await requireSignIn(context, widget.session) || !mounted) return;
      final accountId = widget.session.account!.id;
      _accountId = accountId;
      final attempted = Set<int>.of(_selected);
      try {
        final confirmation = await widget.session.authorized(
          (token) =>
              widget.repository.reserve(token, widget.showtime.id, attempted),
        );
        if (!mounted || _accountId != accountId) return;
        setState(() => _confirmed = confirmation);
      } on ApiFailure catch (failure) {
        if (!mounted || _accountId != accountId) return;
        if (failure.code == 'SEATS_UNAVAILABLE') {
          setState(
            () => _message =
                'Some seats were just taken. We kept the available choices.',
          );
          await _refresh();
        } else if (failure.statusCode == null ||
            failure.statusCode! >= 500 ||
            (failure.statusCode! >= 200 && failure.statusCode! < 300)) {
          setState(() => _uncertain = attempted);
          await _verify(accountId, attempted);
        } else {
          setState(() => _message = failure.message);
        }
      } catch (_) {
        if (!mounted || _accountId != accountId) return;
        setState(() => _uncertain = attempted);
        await _verify(accountId, attempted);
      }
    } finally {
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  Future<void> _verify(int accountId, Set<int> attempted) async {
    try {
      final match = await widget.session.authorized(
        (token) => widget.repository.confirmedSelection(
          token,
          widget.showtime.id,
          attempted,
        ),
      );
      if (!mounted || _accountId != accountId) return;
      setState(() {
        _uncertain = null;
        _confirmed = match;
        _message = match == null
            ? 'No matching reservation was found. Review availability before trying again.'
            : null;
      });
      if (match == null) await _refresh();
    } catch (_) {
      if (!mounted || _accountId != accountId) return;
      setState(
        () => _message = 'We could not confirm the result. Check your reservations before trying again.',
      );
    }
  }

  Future<void> _retryVerification() async {
    final accountId = _accountId;
    final attempted = _uncertain;
    if (_busy || accountId == null || attempted == null) return;
    setState(() => _busy = true);
    try {
      await _verify(accountId, attempted);
    } finally {
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  void _toggle(CinemaSeat seat) {
    if (!seat.available || _busy || _uncertain != null) return;
    setState(() {
      if (_selected.remove(seat.id)) return;
      if (_selected.length >= 12) {
        _message = 'Choose up to 12 seats per reservation.';
      } else {
        _selected.add(seat.id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    if (_confirmed case final reservation?) {
      return _CinemaFrame(
        title: 'Reservation confirmed',
        children: [
          const Icon(
            Icons.check_circle_outline,
            color: LadoBColors.accent,
            size: 40,
          ),
          const SizedBox(height: 16),
          const Text('Simulated reservation confirmed. No payment was taken.'),
          _ReservationCard(reservation),
          OutlinedButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Back to showtimes'),
          ),
        ],
      );
    }
    final rows = <String, List<CinemaSeat>>{};
    for (final seat in _seats) {
      (rows[seat.row] ??= []).add(seat);
    }
    final canSelect = !_busy && _uncertain == null;
    return _CinemaFrame(
      title: 'Choose seats',
      children: [
        Text(
          widget.showtime.movieTitle,
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        Text(widget.showtime.venueLabel),
        Text('${widget.showtime.localSchedule} · venue local time'),
        const SizedBox(height: 8),
        const Text('Simulated reservation. No payment or ticket is issued.'),
        const SizedBox(height: 12),
        if (_message case final message?)
          Semantics(liveRegion: true, child: Text(message)),
        if (_loading)
          const LinearProgressIndicator(semanticsLabel: 'Refreshing seats'),
        if (_failed)
          StateMessage.error(
            message: 'Seat availability is unavailable.',
            retry: _refresh,
          ),
        if (!_loading && !_failed) ...[
          SwitchListTile(
            value: _listMode,
            onChanged: (value) => setState(() => _listMode = value),
            contentPadding: EdgeInsets.zero,
            title: const Text('Seat list'),
            subtitle: const Text('Use a row-by-row list instead of the map.'),
          ),
          if (_seats.isEmpty)
            const Text(
              'This screening has no seats to select. Try a different screening.',
            )
          else if (_seats.every((seat) => !seat.available))
            const Text(
              'All seats are taken. Go back to choose another screening.',
            )
          else if (_listMode)
            for (final group in rows.entries) ...[
              Text(
                'Row ${group.key}',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              for (final seat in group.value)
                CheckboxListTile(
                  key: ValueKey('seat-list-${seat.label}'),
                  value: _selected.contains(seat.id),
                  onChanged: canSelect && seat.available
                      ? (_) => _toggle(seat)
                      : null,
                  title: Text('Seat ${seat.label}'),
                  subtitle: Text(seat.available ? 'Available' : 'Taken'),
                ),
            ]
          else
            _SeatMap(
              rows: rows,
              selected: _selected,
              enabled: canSelect,
              onToggle: _toggle,
            ),
        ],
        const SizedBox(height: 16),
        Text(
          _selected.isEmpty
              ? 'No seats selected'
              : 'Selected: ${_seats.where((seat) => _selected.contains(seat.id)).map((seat) => seat.label).join(', ')}',
        ),
        if (_uncertain != null)
          FilledButton(
            onPressed: _busy ? null : _retryVerification,
            child: const Text('Check reservation status'),
          )
        else
          FilledButton(
            onPressed: _busy || _loading || _failed || _selected.isEmpty
                ? null
                : _confirm,
            child: Text(
              _busy ? 'Confirming…' : 'Confirm simulated reservation',
            ),
          ),
      ],
    );
  }
}

/// Seat grid. Each seat shows its own label, so no row-label column competes
/// for width. Seats shrink to fit the screen down to [_minSeat]; if the widest
/// row still does not fit, the map scrolls with a visible scrollbar and a
/// text hint, and the seat list remains the alternative.
class _SeatMap extends StatefulWidget {
  const _SeatMap({
    required this.rows,
    required this.selected,
    required this.enabled,
    required this.onToggle,
  });

  final Map<String, List<CinemaSeat>> rows;
  final Set<int> selected;
  final bool enabled;
  final ValueChanged<CinemaSeat> onToggle;

  @override
  State<_SeatMap> createState() => _SeatMapState();
}

class _SeatMapState extends State<_SeatMap> {
  static const _minSeat = 44.0;
  static const _maxSeat = 52.0;
  static const _scrollSeat = 48.0;
  final _scroll = ScrollController();

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  Widget _seat(CinemaSeat seat, double width) => SizedBox(
    width: width,
    height: 56,
    child: IconButton(
      key: ValueKey('seat-map-${seat.label}'),
      padding: EdgeInsets.zero,
      tooltip:
          'Seat ${seat.label}, ${!seat.available
              ? 'taken'
              : widget.selected.contains(seat.id)
              ? 'selected'
              : 'available'}',
      onPressed: widget.enabled && seat.available
          ? () => widget.onToggle(seat)
          : null,
      icon: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            !seat.available
                ? Icons.close
                : widget.selected.contains(seat.id)
                ? Icons.check_circle
                : Icons.event_seat_outlined,
          ),
          ExcludeSemantics(
            child: MediaQuery.withClampedTextScaling(
              maxScaleFactor: 1.2,
              child: Text(
                seat.label,
                maxLines: 1,
                overflow: TextOverflow.clip,
                style: const TextStyle(fontSize: 12, height: 1.1),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final widest = widget.rows.values.fold<int>(
      1,
      (most, row) => row.length > most ? row.length : most,
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final fit = (constraints.maxWidth / widest).floorToDouble();
        final fits = fit >= _minSeat;
        final width = fits ? (fit > _maxSeat ? _maxSeat : fit) : _scrollSeat;
        final grid = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final group in widget.rows.entries)
              Row(
                children: [for (final seat in group.value) _seat(seat, width)],
              ),
          ],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('SCREEN', style: TextStyle(letterSpacing: 2)),
            const SizedBox(height: 8),
            if (fits)
              grid
            else ...[
              Semantics(
                liveRegion: true,
                child: const Text(
                  'Swipe sideways to reach every seat, or turn on Seat list.',
                  key: ValueKey('seat-map-scroll-hint'),
                ),
              ),
              const SizedBox(height: 4),
              Scrollbar(
                controller: _scroll,
                thumbVisibility: true,
                child: SingleChildScrollView(
                  controller: _scroll,
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.only(bottom: 12),
                  child: grid,
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}

class ReservationsPage extends StatefulWidget {
  const ReservationsPage({
    super.key,
    required this.repository,
    required this.session,
  });

  final CinemaRepository repository;
  final SessionController session;

  @override
  State<ReservationsPage> createState() => _ReservationsPageState();
}

class _ReservationsPageState extends State<ReservationsPage> {
  late final int? _accountId;
  late Future<CinemaPageData<Reservation>> _items;
  int _page = 1;

  @override
  void initState() {
    super.initState();
    _accountId = widget.session.account?.id;
    _items = _fetch();
  }

  Future<CinemaPageData<Reservation>> _fetch() => widget.session.authorized(
    (token) => widget.repository.reservations(token, page: _page),
  );

  @override
  Widget build(BuildContext context) => _CinemaFrame(
    title: 'Reservations',
    children: [
      const Text('Your simulated cinema reservations.'),
      ListenableBuilder(
        listenable: widget.session,
        builder: (context, _) {
          if (_accountId == null || widget.session.account?.id != _accountId) {
            return const Text(
              'Your account changed. Open this screen again after signing in.',
            );
          }
          return FutureBuilder(
            future: _items,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const LinearProgressIndicator(
                  semanticsLabel: 'Loading reservations',
                );
              }
              if (snapshot.hasError) {
                return StateMessage.error(
                  message: 'Could not load reservations.',
                  error: snapshot.error,
                  retry: () => setState(() {
                    _items = _fetch();
                  }),
                );
              }
              final data = snapshot.requireData;
              if (data.items.isEmpty) {
                return const Text(
                  'No reservations yet. Choose a movie and a screening to get started.',
                );
              }
              return Column(
                children: [
                  for (final item in data.items) _ReservationCard(item),
                  Wrap(
                    spacing: 8,
                    children: [
                      if (_page > 1)
                        TextButton(
                          onPressed: () => setState(() {
                            _page--;
                            _items = _fetch();
                          }),
                          child: const Text('Previous'),
                        ),
                      if (_page * 50 < data.total)
                        TextButton(
                          onPressed: () => setState(() {
                            _page++;
                            _items = _fetch();
                          }),
                          child: const Text('Next'),
                        ),
                    ],
                  ),
                ],
              );
            },
          );
        },
      ),
    ],
  );
}

class _ReservationCard extends StatelessWidget {
  const _ReservationCard(this.item);
  final Reservation item;

  @override
  Widget build(BuildContext context) => Card(
    child: ListTile(
      title: Text(item.showtime.movieTitle),
      subtitle: Text(
        '${item.showtime.venueLabel}\n${item.showtime.localSchedule}\nSeats: ${item.seats.map((seat) => seat.label).join(', ')} · Reference ${item.id}',
      ),
      isThreeLine: true,
    ),
  );
}

class _CinemaFrame extends StatelessWidget {
  const _CinemaFrame({required this.title, required this.children});
  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: ListView(
            padding: const EdgeInsets.all(20),
            children: children,
          ),
        ),
      ),
    ),
  );
}
