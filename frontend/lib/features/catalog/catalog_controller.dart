import 'dart:async';

import 'package:flutter/foundation.dart';

import '../../core/network/api_client.dart';
import 'catalog_repository.dart';

class CatalogController extends ChangeNotifier {
  CatalogController(this._repository);
  final CatalogRepository _repository;

  CatalogShelf shelf = CatalogShelf.archive;
  List<Movie> movies = const [];
  List<MovieSuggestion> suggestions = const [];
  List<Genre> genres = const [];
  String title = '';
  int? year;
  int? genreId;
  String? sort;
  String? error;
  Object? failure;
  int? importingTmdbId;
  String? importError;
  bool loading = false;
  bool _started = false;
  bool _disposed = false;
  int _revision = 0;
  int _page = 1;
  int _total = 0;

  bool get hasMore => movies.length < _total;

  Future<void> start() async {
    if (_started) return;
    _started = true;
    await load();
  }

  Future<void> _loadGenres() async {
    try {
      genres = await _repository.genres();
      _changed();
    } catch (_) {
      // The catalog can still be browsed if the genre selector is unavailable.
    }
  }

  Future<void> select(CatalogShelf value) async {
    if (shelf == value) return;
    shelf = value;
    if (value == CatalogShelf.nowShowing) {
      title = '';
      year = null;
      genreId = null;
    }
    sort = null;
    await load();
  }

  Future<void> apply({
    required String title,
    int? year,
    int? genreId,
    String? sort,
  }) async {
    this.title = title;
    this.year = year;
    this.genreId = genreId;
    this.sort = sort;
    await load();
  }

  Future<void> load({bool more = false}) async {
    if (more && (loading || !hasMore)) return;
    if (genres.isEmpty) unawaited(_loadGenres());
    final revision = ++_revision;
    final next = more ? _page + 1 : 1;
    loading = true;
    error = null;
    failure = null;
    if (!more) {
      movies = const [];
      suggestions = const [];
      _total = 0;
    }
    _changed();
    try {
      final result = await _repository.shelf(
        shelf,
        title: title,
        year: year,
        genreId: genreId,
        sort: sort,
        page: next,
      );
      if (revision != _revision || _disposed) return;
      movies = more ? [...movies, ...result.movies] : result.movies;
      _total = result.total;
      if (!more) suggestions = result.suggestions;
      _page = next;
    } on ApiFailure catch (failure) {
      if (revision == _revision) {
        error = failure.message;
        this.failure = failure;
      }
    } catch (_) {
      if (revision == _revision) {
        error = 'The catalog data could not be read. Try again.';
      }
    } finally {
      if (revision == _revision) {
        loading = false;
        _changed();
      }
    }
  }

  /// Imports an unstored suggestion. Returns null and sets [importError] on
  /// failure; a second call while one import runs is ignored.
  Future<Movie?> importSuggestion(MovieSuggestion suggestion) async {
    if (importingTmdbId != null) return null;
    importingTmdbId = suggestion.tmdbId;
    importError = null;
    _changed();
    try {
      return await _repository.importMovie(suggestion.tmdbId);
    } on ApiFailure catch (failure) {
      importError = switch (failure.statusCode) {
        404 => 'This film is no longer available on TMDB.',
        429 => 'Too many imports. Wait a minute and try again.',
        503 => 'TMDB is unavailable right now. Try again later.',
        null => failure.message,
        _ => 'The film could not be imported. Try again.',
      };
    } catch (_) {
      importError = 'The film could not be imported. Try again.';
    } finally {
      importingTmdbId = null;
      _changed();
    }
    return null;
  }

  void _changed() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
