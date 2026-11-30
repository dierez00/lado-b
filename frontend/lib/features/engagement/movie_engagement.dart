import 'package:material_ui/material_ui.dart';

import '../../core/network/api_client.dart';
import '../accounts/profile_view.dart';
import '../accounts/session_controller.dart';
import 'engagement_repository.dart';

class MovieEngagement extends StatefulWidget {
  const MovieEngagement({
    super.key,
    required this.movieId,
    required this.repository,
    required this.session,
  });

  final int movieId;
  final EngagementRepository repository;
  final SessionController session;

  @override
  State<MovieEngagement> createState() => _MovieEngagementState();
}

class _MovieEngagementState extends State<MovieEngagement> {
  static const _reviewsPerPage = 10;
  int? _owner;
  late Future<Favorite?> _favorite;
  late Future<ResultPage<Review>> _reviews;
  int _page = 1;
  bool _changingFavorite = false;

  @override
  void initState() {
    super.initState();
    _owner = widget.session.account?.id;
    _favorite = _loadFavorite();
    _reviews = _loadReviews();
    widget.session.addListener(_onSession);
  }

  @override
  void dispose() {
    widget.session.removeListener(_onSession);
    super.dispose();
  }

  Future<Favorite?> _loadFavorite() => _owner == null
      ? Future<Favorite?>.value()
      : widget.session.authorized(
          (token) => widget.repository.favoriteForMovie(token, widget.movieId),
        );

  Future<ResultPage<Review>> _loadReviews() => widget.repository.reviews(
    widget.movieId,
    page: _page,
    perPage: _reviewsPerPage,
  );

  void _onSession() {
    final current = widget.session.account?.id;
    if (current == _owner) return;
    setState(() {
      _owner = current;
      _favorite = _loadFavorite();
    });
  }

  Future<void> _changeFavorite(Favorite? saved) async {
    if (_changingFavorite) return;
    setState(() => _changingFavorite = true);
    try {
      if (!await requireSignIn(context, widget.session) || !mounted) return;
      final owner = widget.session.account?.id;
      final favorite = await widget.session.authorized((token) async {
        if (saved == null) {
          return widget.repository.addFavorite(token, widget.movieId);
        }
        await widget.repository.removeFavorite(token, saved.id);
        return null;
      });
      if (mounted && _owner == owner) {
        setState(() {
          _favorite = Future.value(favorite);
        });
      }
    } on ApiFailure catch (failure) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(failure.message)));
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('The favorite could not be updated.')),
        );
      }
    } finally {
      if (mounted) setState(() => _changingFavorite = false);
    }
  }

  Future<void> _writeReview() async {
    if (!await requireSignIn(context, widget.session) || !mounted) return;
    final published = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => _ReviewEditor(
          onPublish: (rating, body) => widget.session.authorized(
            (token) => widget.repository.publishReview(
              token,
              widget.movieId,
              rating,
              body,
            ),
          ),
        ),
      ),
    );
    if (published == true && mounted) {
      setState(() {
        _page = 1;
        _reviews = _loadReviews();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FutureBuilder<Favorite?>(
          future: _favorite,
          builder: (context, snapshot) {
            if (snapshot.hasError && _owner != null) {
              return OutlinedButton(
                onPressed: () => setState(() {
                  _favorite = _loadFavorite();
                }),
                child: const Text('Retry favorite status'),
              );
            }
            final saved =
                _owner == null ||
                    snapshot.connectionState != ConnectionState.done
                ? null
                : snapshot.data;
            final checking =
                _owner != null &&
                snapshot.connectionState != ConnectionState.done;
            return OutlinedButton.icon(
              onPressed: checking || _changingFavorite
                  ? null
                  : () => _changeFavorite(saved),
              icon: Icon(
                saved == null ? Icons.favorite_outline : Icons.favorite,
              ),
              label: Text(
                checking
                    ? 'Checking favorites…'
                    : (saved != null
                          ? 'Remove from favorites'
                          : 'Add to favorites'),
              ),
            );
          },
        ),
        const SizedBox(height: 24),
        Semantics(
          header: true,
          child: Text(
            'Member reviews',
            style: Theme.of(context).textTheme.headlineMedium,
          ),
        ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton(
            onPressed: _writeReview,
            child: const Text('Write a review'),
          ),
        ),
        FutureBuilder<ResultPage<Review>>(
          future: _reviews,
          builder: (context, snapshot) {
            if (snapshot.connectionState != ConnectionState.done) {
              return const LinearProgressIndicator(
                semanticsLabel: 'Loading reviews',
              );
            }
            final reviews = snapshot.data;
            if (reviews == null) {
              return TextButton(
                onPressed: () => setState(() {
                  _reviews = _loadReviews();
                }),
                child: const Text('Retry loading reviews'),
              );
            }
            if (reviews.items.isEmpty && _page == 1) {
              return const Text('No reviews yet.');
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final review in reviews.items)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            review.displayName,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          Text('${review.rating} out of 5'),
                          const SizedBox(height: 4),
                          Text(review.body),
                        ],
                      ),
                    ),
                  ),
                Wrap(
                  spacing: 8,
                  children: [
                    if (_page > 1)
                      OutlinedButton(
                        onPressed: () => setState(() {
                          _page--;
                          _reviews = _loadReviews();
                        }),
                        child: const Text('Previous reviews'),
                      ),
                    if (_page * _reviewsPerPage < reviews.total)
                      OutlinedButton(
                        onPressed: () => setState(() {
                          _page++;
                          _reviews = _loadReviews();
                        }),
                        child: const Text('More reviews'),
                      ),
                  ],
                ),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _ReviewEditor extends StatefulWidget {
  const _ReviewEditor({required this.onPublish});

  final Future<void> Function(int, String) onPublish;

  @override
  State<_ReviewEditor> createState() => _ReviewEditorState();
}

class _ReviewEditorState extends State<_ReviewEditor> {
  final _form = GlobalKey<FormState>();
  final _body = TextEditingController();
  int? _rating;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _body.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!(_form.currentState?.validate() ?? false)) return;
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      await widget.onPublish(_rating!, _body.text.trim());
      if (mounted) Navigator.of(context).pop(true);
    } catch (error) {
      if (mounted) {
        setState(() {
          _saving = false;
          _error = error is ApiFailure
              ? error.message
              : 'The review could not be published.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Write a review')),
    body: SafeArea(
      child: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Form(
            key: _form,
            child: ListView(
              padding: const EdgeInsets.all(20),
              children: [
                const Text(
                  'Your display name, rating, and review will be public.',
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<int>(
                  initialValue: _rating,
                  decoration: const InputDecoration(labelText: 'Rating'),
                  validator: (rating) =>
                      rating == null ? 'Select a rating.' : null,
                  items: [
                    for (var rating = 1; rating <= 5; rating++)
                      DropdownMenuItem(
                        value: rating,
                        child: Text('$rating out of 5'),
                      ),
                  ],
                  onChanged: _saving
                      ? null
                      : (value) => setState(() => _rating = value),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: _body,
                  enabled: !_saving,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 2000,
                  decoration: const InputDecoration(labelText: 'Your review'),
                  validator: (value) => (value ?? '').trim().isEmpty
                      ? 'Enter a short review.'
                      : null,
                ),
                if (_error case final message?)
                  Semantics(liveRegion: true, child: Text(message)),
                FilledButton(
                  onPressed: _saving ? null : _submit,
                  child: Text(_saving ? 'Publishing…' : 'Publish review'),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
