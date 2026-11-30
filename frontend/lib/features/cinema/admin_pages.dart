import 'package:material_ui/material_ui.dart';

import '../../core/network/api_client.dart';
import '../../core/theme/lado_b_theme.dart';
import '../accounts/session_controller.dart';
import '../catalog/catalog_repository.dart';
import 'admin_repository.dart';
import 'cinema_repository.dart';

class AdminPage extends StatefulWidget {
  const AdminPage({
    super.key,
    required this.session,
    required this.admin,
    required this.cinema,
    required this.catalog,
  });

  final SessionController session;
  final AdminRepository admin;
  final CinemaRepository cinema;
  final CatalogRepository catalog;

  @override
  State<AdminPage> createState() => _AdminPageState();
}

class _AdminPageState extends State<AdminPage> {
  late final int? _owner = widget.session.account?.id;
  late Future<Map<String, dynamic>> _summary;

  @override
  void initState() {
    super.initState();
    _summary = _hasAccess(widget.session, _owner)
        ? _load()
        : Future<Map<String, dynamic>>.value(const {});
  }

  Future<Map<String, dynamic>> _load() =>
      widget.session.authorized(widget.admin.summary);

  Future<void> _open(AdminSection section) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _AdminList(
          section: section,
          session: widget.session,
          owner: _owner!,
          admin: widget.admin,
          cinema: widget.cinema,
          catalog: widget.catalog,
        ),
      ),
    );
    if (mounted && _hasAccess(widget.session, _owner)) {
      setState(() {
        _summary = _load();
      });
    }
  }

  @override
  Widget build(BuildContext context) => _AdminFrame(
    title: 'Cinema management',
    child: ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) {
        if (!_hasAccess(widget.session, _owner)) return const _Denied();
        return FutureBuilder(
          future: _summary,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator(
                semanticsLabel: 'Loading management overview',
              );
            }
            if (snapshot.hasError) {
              return _AdminRetry(
                snapshot.error,
                () => setState(() {
                  _summary = _load();
                }),
              );
            }
            final totals = snapshot.requireData;
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Text(
                  'Manage the cinema program',
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text('${totals['reservations'] ?? 0} simulated reservations'),
                const SizedBox(height: 16),
                for (final section in AdminSection.values)
                  Card(
                    child: ListTile(
                      title: Text(section.label),
                      subtitle: Text('${totals[section.name] ?? 0} records'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _open(section),
                    ),
                  ),
              ],
            );
          },
        );
      },
    ),
  );
}

class _AdminList extends StatefulWidget {
  const _AdminList({
    required this.section,
    required this.session,
    required this.owner,
    required this.admin,
    required this.cinema,
    required this.catalog,
  });

  final AdminSection section;
  final SessionController session;
  final int owner;
  final AdminRepository admin;
  final CinemaRepository cinema;
  final CatalogRepository catalog;

  @override
  State<_AdminList> createState() => _AdminListState();
}

class _AdminListState extends State<_AdminList> {
  late Future<CinemaPageData<Map<String, dynamic>>> _items;
  int _page = 1;
  bool _deleting = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _items = _load();
  }

  Future<CinemaPageData<Map<String, dynamic>>> _load() =>
      widget.session.authorized(
        (token) => widget.admin.records(token, widget.section, page: _page),
      );

  void _setPage(int page) => setState(() {
    _page = page;
    _items = _load();
  });

  Future<void> _edit([Map<String, dynamic>? record]) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _AdminEdit(
          section: widget.section,
          owner: widget.owner,
          admin: widget.admin,
          cinema: widget.cinema,
          catalog: widget.catalog,
          session: widget.session,
          record: record,
        ),
      ),
    );
    if (mounted && saved == true && _hasAccess(widget.session, widget.owner)) {
      _setPage(1);
    }
  }

  Future<void> _delete(Map<String, dynamic> record) async {
    if (_deleting) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this record?'),
        content: Text(widget.section.rowTitle(record)),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep record'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete record'),
          ),
        ],
      ),
    );
    if (!mounted ||
        confirm != true ||
        !_hasAccess(widget.session, widget.owner)) {
      return;
    }
    setState(() {
      _deleting = true;
      _message = null;
    });
    try {
      await widget.session.authorized(
        (token) =>
            widget.admin.remove(token, widget.section, record['id'] as int),
      );
      if (mounted && _hasAccess(widget.session, widget.owner)) _setPage(1);
    } catch (error) {
      if (mounted && _hasAccess(widget.session, widget.owner)) {
        setState(() => _message = _errorText(error));
      }
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  @override
  Widget build(BuildContext context) => _AdminFrame(
    title: widget.section.label,
    child: ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) {
        if (!_hasAccess(widget.session, widget.owner)) return const _Denied();
        return FutureBuilder(
          future: _items,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator(
                semanticsLabel: 'Loading records',
              );
            }
            if (snapshot.hasError) {
              return _AdminRetry(snapshot.error, () => _setPage(_page));
            }
            final batch = snapshot.requireData;
            return ListView(
              padding: const EdgeInsets.all(20),
              children: [
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton.icon(
                    onPressed: _deleting ? null : () => _edit(),
                    icon: const Icon(Icons.add),
                    label: const Text('Add record'),
                  ),
                ),
                if (_message case final message?)
                  Semantics(liveRegion: true, child: Text(message)),
                if (batch.items.isEmpty)
                  const ListTile(title: Text('No records yet.')),
                for (final item in batch.items)
                  Card(
                    child: ListTile(
                      title: Text(widget.section.rowTitle(item)),
                      subtitle: Text(widget.section.rowSubtitle(item)),
                      onTap: _deleting ? null : () => _edit(item),
                      trailing: IconButton(
                        tooltip: 'Delete ${widget.section.rowTitle(item)}',
                        onPressed: _deleting ? null : () => _delete(item),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ),
                  ),
                Wrap(
                  spacing: 8,
                  children: [
                    if (_page > 1)
                      TextButton(
                        onPressed: () => _setPage(_page - 1),
                        child: const Text('Previous'),
                      ),
                    if (_page * 20 < batch.total)
                      TextButton(
                        onPressed: () => _setPage(_page + 1),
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
  );
}

typedef _Options = ({
  List<Cinema> cinemas,
  List<Genre> genres,
  List<Map<String, dynamic>> movies,
});

class _AdminEdit extends StatefulWidget {
  const _AdminEdit({
    required this.section,
    required this.owner,
    required this.admin,
    required this.cinema,
    required this.catalog,
    required this.session,
    this.record,
  });

  final AdminSection section;
  final int owner;
  final AdminRepository admin;
  final CinemaRepository cinema;
  final CatalogRepository catalog;
  final SessionController session;
  final Map<String, dynamic>? record;

  @override
  State<_AdminEdit> createState() => _AdminEditState();
}

class _AdminEditState extends State<_AdminEdit> {
  final _form = GlobalKey<FormState>();
  final _fields = <String, TextEditingController>{};
  late Future<_Options> _options;
  late String _eventType = widget.record?['type'] as String? ?? 'festival';
  late int? _cinemaId = widget.record?['cinemaId'] as int?;
  late int? _roomId = widget.record?['roomId'] as int?;
  late int? _movieId = widget.record?['movieId'] as int?;
  late bool _published = widget.record?['published'] as bool? ?? true;
  late final Set<int> _genres = {
    for (final item in (widget.record?['genres'] as List? ?? const []))
      (item as Map)['id'] as int,
  };
  DateTime? _startDate;
  TimeOfDay? _startTime;
  bool _saving = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    _options = _load();
    _prefillStart();
  }

  /// Showtimes are edited in the venue's local wall-clock time, which the API
  /// returns as `localDate` and `localTime`. Events carry only a UTC instant,
  /// so they are edited in the device's time zone, like the program that
  /// displays them.
  void _prefillStart() {
    final record = widget.record;
    if (record == null) return;
    if (widget.section == AdminSection.showtimes) {
      _startDate = DateTime.tryParse('${record['localDate']}');
      final parts = '${record['localTime']}'.split(':');
      if (parts.length == 2) {
        final hour = int.tryParse(parts[0]);
        final minute = int.tryParse(parts[1]);
        if (hour != null && minute != null) {
          _startTime = TimeOfDay(hour: hour, minute: minute);
        }
      }
    } else if (widget.section == AdminSection.events) {
      final instant = DateTime.tryParse('${record['startsAt']}')?.toLocal();
      if (instant != null) {
        _startDate = DateTime(instant.year, instant.month, instant.day);
        _startTime = TimeOfDay(hour: instant.hour, minute: instant.minute);
      }
    }
  }

  static String _two(int value) => value.toString().padLeft(2, '0');

  String? get _venueZone {
    for (final cinema in _cinemas) {
      if (cinema.rooms.any((room) => room.id == _roomId)) {
        return cinema.timeZone;
      }
    }
    return null;
  }

  List<Cinema> _cinemas = const [];

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final initial = _startDate ?? now.add(const Duration(days: 1));
    final first = initial.isBefore(now)
        ? DateTime(initial.year, initial.month, initial.day)
        : DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: first,
      lastDate: DateTime(2100),
      helpText: 'Start date',
    );
    if (picked != null) setState(() => _startDate = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: _startTime ?? const TimeOfDay(hour: 19, minute: 0),
      helpText: 'Start time',
    );
    if (picked != null) setState(() => _startTime = picked);
  }

  Widget _picker({
    required String label,
    required String? text,
    required VoidCallback onTap,
    required IconData icon,
    String? helper,
  }) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: FormField<String>(
      key: ValueKey('$label-$text'),
      initialValue: text,
      validator: (value) => value == null ? 'Choose $label.' : null,
      builder: (field) => Semantics(
        button: true,
        label: label,
        value: text ?? 'Not chosen',
        child: ExcludeSemantics(
          child: InkWell(
            onTap: _saving ? null : onTap,
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: label,
                helperText: helper,
                helperMaxLines: 3,
                errorText: field.errorText,
                suffixIcon: Icon(icon),
              ),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 32),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(text ?? 'Choose'),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  List<Widget> _startPickers() {
    final zone = widget.section == AdminSection.showtimes ? _venueZone : null;
    final helper = widget.section == AdminSection.showtimes
        ? (zone == null
              ? 'Choose a room first. The time is in the cinema time zone.'
              : 'Time in the cinema time zone ($zone).')
        : 'Time in this device time zone.';
    final date = _startDate;
    final time = _startTime;
    return [
      _picker(
        label: 'Start date',
        text: date == null
            ? null
            : '${date.year}-${_two(date.month)}-${_two(date.day)}',
        onTap: _pickDate,
        icon: Icons.calendar_today_outlined,
      ),
      _picker(
        label: 'Start time',
        text: time == null ? null : '${_two(time.hour)}:${_two(time.minute)}',
        onTap: _pickTime,
        icon: Icons.schedule,
        helper: helper,
      ),
    ];
  }

  String _startsAtPayload() {
    final date = _startDate!;
    final time = _startTime!;
    if (widget.section == AdminSection.showtimes) {
      return '${date.year.toString().padLeft(4, '0')}-${_two(date.month)}-'
          '${_two(date.day)}T${_two(time.hour)}:${_two(time.minute)}';
    }
    return DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    ).toUtc().toIso8601String();
  }

  @override
  void dispose() {
    for (final item in _fields.values) {
      item.dispose();
    }
    super.dispose();
  }

  Future<_Options> _load() async {
    final section = widget.section;
    final cinemas =
        section == AdminSection.rooms || section == AdminSection.showtimes
        ? await widget.cinema.cinemas()
        : const <Cinema>[];
    final genres = section == AdminSection.movies
        ? await widget.catalog.genres()
        : const <Genre>[];
    final movies = section == AdminSection.showtimes
        ? await widget.session.authorized(
            (token) => widget.admin.choices(token, AdminSection.movies),
          )
        : const <Map<String, dynamic>>[];
    _cinemas = cinemas;
    return (cinemas: cinemas, genres: genres, movies: movies);
  }

  TextEditingController _controller(String key) => _fields.putIfAbsent(
    key,
    () => TextEditingController(text: widget.record?[key]?.toString() ?? ''),
  );
  String _value(String key) => _controller(key).text.trim();
  String? _optional(String key) => _value(key).isEmpty ? null : _value(key);

  Widget _input(
    String key,
    String label, {
    bool required = true,
    bool grow = false,
    int? min,
    int? max,
    String? hint,
  }) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        controller: _controller(key),
        enabled: !_saving,
        maxLines: grow ? 4 : 1,
        keyboardType: min == null ? TextInputType.text : TextInputType.number,
        decoration: InputDecoration(labelText: label, hintText: hint),
        validator: (text) {
          final trimmed = text?.trim() ?? '';
          if (trimmed.isEmpty) return required ? 'Enter $label.' : null;
          if (min == null) return null;
          final value = int.tryParse(trimmed);
          return value == null || value < min || value > max!
              ? 'Enter a number from $min to $max.'
              : null;
        },
      ),
    );
  }

  Widget _choice<T>(
    String label,
    T? value,
    Map<T, String> options,
    ValueChanged<T?> change,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: DropdownButtonFormField<T>(
      initialValue: options.containsKey(value) ? value : null,
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final item in options.entries)
          DropdownMenuItem(value: item.key, child: Text(item.value)),
      ],
      onChanged: _saving ? null : (value) => setState(() => change(value)),
      validator: (value) => value == null ? 'Choose $label.' : null,
    ),
  );

  List<Widget> _inputs(_Options options) => switch (widget.section) {
    AdminSection.movies => [
      _input('title', 'Movie title'),
      _input('synopsis', 'Synopsis', required: false, grow: true),
      _input('classification', 'Classification', required: false),
      _input(
        'runtimeMinutes',
        'Runtime in minutes',
        required: false,
        min: 1,
        max: 600,
      ),
      _input(
        'releaseDate',
        'Release date',
        required: false,
        hint: 'YYYY-MM-DD',
      ),
      _input(
        'releaseYear',
        'Release year',
        required: false,
        min: 1888,
        max: 2200,
      ),
      if (options.genres.isNotEmpty) ...[
        const Text('Genres'),
        Wrap(
          spacing: 8,
          children: [
            for (final genre in options.genres)
              FilterChip(
                label: Text(genre.name),
                selected: _genres.contains(genre.id),
                onSelected: _saving
                    ? null
                    : (selected) => setState(() {
                        if (selected) {
                          _genres.add(genre.id);
                        } else {
                          _genres.remove(genre.id);
                        }
                      }),
              ),
          ],
        ),
      ],
    ],
    AdminSection.events => [
      _input('title', 'Event title'),
      _input('description', 'Description', grow: true),
      _input('venue', 'Venue'),
      _choice(
        'Event type',
        _eventType,
        const {
          'festival': 'Festival',
          'premiere': 'Premiere',
          'marathon': 'Marathon',
          'special-screening': 'Special screening',
        },
        (value) {
          if (value != null) _eventType = value;
        },
      ),
      ..._startPickers(),
    ],
    AdminSection.rooms => [
      _choice('Cinema', _cinemaId, {
        for (final cinema in options.cinemas) cinema.id: cinema.name,
      }, (value) => _cinemaId = value),
      _input('name', 'Room name'),
      _input('rowCount', 'Number of rows', min: 1, max: 12),
      _input('seatsPerRow', 'Seats per row', min: 1, max: 16),
    ],
    AdminSection.showtimes => [
      _choice('Movie', _movieId, {
        for (final movie in options.movies)
          movie['id'] as int: movie['title'] as String,
      }, (value) => _movieId = value),
      _choice('Room', _roomId, {
        for (final cinema in options.cinemas)
          for (final room in cinema.rooms)
            room.id: '${cinema.name} · ${room.name}',
      }, (value) => _roomId = value),
      ..._startPickers(),
      SwitchListTile(
        value: _published,
        onChanged: _saving
            ? null
            : (value) => setState(() => _published = value),
        title: const Text('Published screening'),
        subtitle: const Text('A draft does not appear in the public program.'),
      ),
    ],
  };

  Map<String, Object?> _payload() => switch (widget.section) {
    AdminSection.movies => {
      'title': _value('title'),
      'synopsis': _optional('synopsis'),
      'classification': _optional('classification'),
      'runtimeMinutes': int.tryParse(_value('runtimeMinutes')),
      'releaseDate': _optional('releaseDate'),
      'releaseYear': int.tryParse(_value('releaseYear')),
      'genreIds': _genres.toList()..sort(),
    },
    AdminSection.events => {
      'title': _value('title'),
      'description': _value('description'),
      'venue': _value('venue'),
      'type': _eventType,
      'startsAt': _startsAtPayload(),
    },
    AdminSection.rooms => {
      'cinemaId': _cinemaId,
      'name': _value('name'),
      'rowCount': int.parse(_value('rowCount')),
      'seatsPerRow': int.parse(_value('seatsPerRow')),
    },
    AdminSection.showtimes => {
      'movieId': _movieId,
      'roomId': _roomId,
      'startsAt': _startsAtPayload(),
      'published': _published,
    },
  };

  Future<void> _save() async {
    if (_saving || !(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _message = null;
    });
    try {
      await widget.session.authorized(
        (token) => widget.admin.save(
          token,
          widget.section,
          _payload(),
          id: widget.record?['id'] as int?,
        ),
      );
      if (mounted && _hasAccess(widget.session, widget.owner)) {
        Navigator.of(context).pop(true);
      }
    } catch (error) {
      if (mounted && _hasAccess(widget.session, widget.owner)) {
        setState(() => _message = _errorText(error));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) => _AdminFrame(
    title: widget.record == null ? 'Add record' : 'Edit record',
    child: ListenableBuilder(
      listenable: widget.session,
      builder: (context, _) {
        if (!_hasAccess(widget.session, widget.owner)) return const _Denied();
        return FutureBuilder(
          future: _options,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator(
                semanticsLabel: 'Loading form options',
              );
            }
            if (snapshot.hasError) {
              return _AdminRetry(
                snapshot.error,
                () => setState(() {
                  _options = _load();
                }),
              );
            }
            return Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.all(20),
                children: [
                  Text(
                    widget.section.label,
                    style: Theme.of(context).textTheme.headlineMedium,
                  ),
                  const SizedBox(height: 16),
                  ..._inputs(snapshot.requireData),
                  if (_message case final message?)
                    Semantics(liveRegion: true, child: Text(message)),
                  FilledButton(
                    onPressed: _saving ? null : _save,
                    child: Text(_saving ? 'Saving…' : 'Save record'),
                  ),
                ],
              ),
            );
          },
        );
      },
    ),
  );
}

class _Denied extends StatelessWidget {
  const _Denied();
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.all(20),
    child: Text('Sign in as an administrator to manage the cinema.'),
  );
}

bool _hasAccess(SessionController session, int? owner) =>
    owner != null &&
    session.account?.id == owner &&
    session.account?.role == 'admin';

String _errorText(Object error) => error is ApiFailure
    ? error.message
    : 'The cinema service could not complete the request.';

class _AdminRetry extends StatelessWidget {
  const _AdminRetry(this.failure, this.retry);
  final Object? failure;
  final VoidCallback retry;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(20),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(_errorText(failure ?? Object())),
        TextButton(onPressed: retry, child: const Text('Try again')),
      ],
    ),
  );
}

class _AdminFrame extends StatelessWidget {
  const _AdminFrame({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: LadoBColors.background,
    appBar: AppBar(title: Text(title)),
    body: SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: child,
        ),
      ),
    ),
  );
}
