import 'dart:async';
import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/catalog.dart';
import '../data/models.dart';
import '../data/music_repository.dart';
import '../personalization/languages.dart';
import '../personalization/personalization_controller.dart';
import '../recommendation/controller.dart';
import '../recommendation/similarity.dart';
import 'library_controller.dart';

/// A titled row of songs on the home screen.
class HomeSongs {
  const HomeSongs(this.title, this.tracks);
  final String title;
  final List<Track> tracks;
}

/// Home screen content, rebuilt for the listener on every app open.
///
/// The last catalog feed is saved so the screen paints at once; a fresh one
/// is fetched right away for the listener's current languages, and again
/// whenever the app comes back after a while or the languages change.
class HomeController extends ChangeNotifier with WidgetsBindingObserver {
  HomeController({
    required this.repository,
    required this.library,
    required this.recommendation,
    required this.personalization,
  });

  final MusicRepository repository;
  final LibraryController library;
  final RecommendationController recommendation;
  final PersonalizationController personalization;

  static const _kFeed = 'home_feed_v1';
  static const _staleAfter = Duration(minutes: 30);

  List<String> _languages = const [];
  String _selectedLanguageFilter = 'All';
  String _activeSelection = 'All';
  final Map<String, List<Track>> _pickedCache = {};
  final Map<String, List<HomeSongs>> _mixesCache = {};
  HomeFeed? _feed;
  List<Track> _picked = const [];
  List<HomeSongs> _dynamicMixes = const [];
  HomeSongs? _becausePlayed;
  HomeSongs? _becauseSearched;
  bool _loading = false;
  bool _disposed = false;
  int _generation = 0;
  DateTime? _refreshedAt;
  Timer? _languageDebounce;
  String _languageKey = '';

  /// Languages the current content was built for, most important first.
  List<String> get languages => _languages;
  String get languageLabel => _languages.map(MusicLanguages.label).join(' · ');
  bool get loading => _loading;
  DateTime? get refreshedAt => _refreshedAt;

  String get greeting {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) return 'Good Morning';
    if (hour >= 12 && hour < 17) return 'Good Afternoon';
    if (hour >= 17 && hour < 22) return 'Good Evening';
    return 'Late Night Vibe';
  }

  String get selectedLanguageFilter => _selectedLanguageFilter;
  set selectedLanguageFilter(String lang) {
    if (_selectedLanguageFilter == lang) return;
    _selectedLanguageFilter = lang;
    _notify();
    unawaited(setSelection(_activeSelection));
  }

  String get activeSelection => _activeSelection;

  Future<void> setSelection(String sel) async {
    final target = sel.trim();
    _activeSelection = target;
    _notify();

    final lang = _selectedLanguageFilter == 'All' ? null : _selectedLanguageFilter;
    final cacheKey = '${target}_${lang ?? "all"}';

    if (_pickedCache.containsKey(cacheKey) && _mixesCache.containsKey(cacheKey)) {
      _picked = _pickedCache[cacheKey]!;
      _dynamicMixes = _mixesCache[cacheKey]!;
      _notify();
      return;
    }

    final generation = _generation;
    bool stale() => _disposed || generation != _generation || _activeSelection != target;

    try {
      final queryTarget = (target == 'All' || target == 'Overview') ? 'For You' : target;
      final tracks = await recommendation.forSelection(queryTarget, language: lang, limit: 20);
      if (stale()) return;
      if (tracks.isNotEmpty) {
        _picked = tracks;
        _pickedCache[cacheKey] = tracks;
      }

      final mixes = await recommendation.dynamicMixesForSelection(queryTarget, language: lang, limit: 10);
      if (stale()) return;
      if (mixes.isNotEmpty) {
        _dynamicMixes = [for (final m in mixes) HomeSongs(m.title, m.tracks)];
        _mixesCache[cacheKey] = _dynamicMixes;
      }

      _notify();
    } catch (e) {
      debugPrint('Selection update failed for $target (lang: $lang): $e');
    }
  }

  HomeFeed? get feed => _feed;
  List<Track> get picked => _picked;
  List<HomeSongs> get dynamicMixes => _dynamicMixes;
  HomeSongs? get becausePlayed => _becausePlayed;
  HomeSongs? get becauseSearched => _becauseSearched;

  /// Trending and new songs, filtered by active language filter if specified.
  List<Track> get trending {
    final all = _feed?.tracks ?? const [];
    if (_selectedLanguageFilter == 'All') return _byLanguage(all);
    final target = _selectedLanguageFilter.toLowerCase();
    final filtered = all.where((t) => (t.language ?? '').toLowerCase() == target).toList();
    return filtered.isNotEmpty ? filtered : _byLanguage(all);
  }

  List<PlaylistSummary> get charts {
    final all = _feed?.charts ?? const [];
    if (_selectedLanguageFilter == 'All') return _byTitle(all);
    final target = _selectedLanguageFilter.toLowerCase();
    final filtered = all.where((p) => p.title.toLowerCase().contains(target) || p.subtitle.toLowerCase().contains(target)).toList();
    return filtered.isNotEmpty ? filtered : _byTitle(all);
  }

  List<PlaylistSummary> get playlists {
    final all = _feed?.playlists ?? const [];
    if (_selectedLanguageFilter == 'All') return _byTitle(all);
    final target = _selectedLanguageFilter.toLowerCase();
    final filtered = all.where((p) => p.title.toLowerCase().contains(target) || p.subtitle.toLowerCase().contains(target)).toList();
    return filtered.isNotEmpty ? filtered : _byTitle(all);
  }

  List<AlbumSummary> get albums {
    final all = _feed?.albums ?? const [];
    if (_selectedLanguageFilter == 'All') return all;
    final target = _selectedLanguageFilter.toLowerCase();
    final filtered = all.where((a) => a.title.toLowerCase().contains(target) || a.artist.toLowerCase().contains(target)).toList();
    return filtered.isNotEmpty ? filtered : all;
  }

  List<ArtistSummary> get artists {
    final all = _feed?.artists ?? const [];
    if (_selectedLanguageFilter == 'All') return const [];
    final target = _selectedLanguageFilter.toLowerCase();
    return all.where((a) => a.name.toLowerCase().contains(target)).toList();
  }

  // Mixes rebuilt around the listener's active selection & languages.
  Mix get hero {
    final activeLangs = _selectedLanguageFilter == 'All'
        ? _languages
        : [_selectedLanguageFilter.toLowerCase(), ..._languages];
    return LocalCatalog.heroForSelection(_activeSelection, activeLangs);
  }

  List<Mix> get mixes {
    final activeLangs = _selectedLanguageFilter == 'All'
        ? _languages
        : [_selectedLanguageFilter.toLowerCase(), ..._languages];
    return LocalCatalog.madeForYouSelection(_activeSelection, activeLangs);
  }

  Map<String, Mix> get filters {
    final activeLangs = _selectedLanguageFilter == 'All'
        ? _languages
        : [_selectedLanguageFilter.toLowerCase(), ..._languages];
    return LocalCatalog.filters(activeLangs);
  }

  Future<void>? _starting;

  Future<void> start() => _starting ??= _start();

  Future<void> _start() async {
    // Languages depend on saved settings and listening history.
    await Future.wait([personalization.start(), recommendation.start()]);
    WidgetsBinding.instance.addObserver(this);
    personalization.addListener(_onLanguageSettings);

    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kFeed);
    if (raw != null) {
      try {
        _feed = HomeFeed.fromJson(jsonDecode(raw) as Map<String, dynamic>);
      } catch (e) {
        debugPrint('Discarding corrupt home feed: $e');
      }
    }
    _languages = personalization.languages;
    _languageKey = _languages.join(',');
    _notify();
    await refresh(force: true);
  }

  /// Rebuilds every section. [force] bypasses the engine's caches, which is
  /// what a new app open and pull-to-refresh want.
  Future<void> refresh({bool force = false}) async {
    if (_disposed) return;
    final generation = ++_generation;
    _loading = true;
    _languages = personalization.languages;
    _languageKey = _languages.join(',');
    final langs = _languages;
    _notify();

    if (force) {
      recommendation.engine.clearCache();
      _pickedCache.clear();
      _mixesCache.clear();
    }

    bool stale() => _disposed || generation != _generation;

    try {
      if (_activeSelection != 'All' && _activeSelection != 'Overview') {
        final lang = _selectedLanguageFilter == 'All' ? null : _selectedLanguageFilter;
        final tracks = await recommendation.forSelection(_activeSelection, language: lang, limit: 20);
        if (!stale()) {
          _picked = tracks;
        }
        final mixes = await recommendation.dynamicMixesForSelection(_activeSelection, language: lang, limit: 10);
        if (!stale()) {
          _dynamicMixes = [for (final m in mixes) HomeSongs(m.title, m.tracks)];
        }
      } else {
        await Future.wait([
          _loadFeed(langs, force: force, stale: stale, notifyOnFinish: false),
          _loadPicked(stale, notifyOnFinish: false),
          _loadDynamicMixes(stale, notifyOnFinish: false),
          _loadBecausePlayed(stale, notifyOnFinish: false),
          _loadBecauseSearched(stale, notifyOnFinish: false),
        ]);
      }
    } finally {
      if (!stale()) {
        _loading = false;
        _refreshedAt = DateTime.now();
        _notify();
      }
    }
  }

  Future<void> _loadFeed(
    List<String> langs, {
    required bool force,
    required bool Function() stale,
    bool notifyOnFinish = true,
  }) async {
    try {
      final fresh = await recommendation.engine.homeFeed(langs, force: force);
      if (stale()) return;
      if (!fresh.isEmpty) {
        _feed = fresh;
        if (notifyOnFinish) _notify();
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString(_kFeed, jsonEncode(fresh.toJson()));
      }
    } catch (e) {
      // Keep whatever is on screen (the saved feed) when offline.
      debugPrint('Home feed failed: $e');
    }
  }

  Future<void> _loadPicked(bool Function() stale, {bool notifyOnFinish = true}) async {
    try {
      final tracks = await recommendation.forYou(limit: 20);
      if (stale()) return;
      _picked = tracks;
      if (notifyOnFinish) _notify();
    } catch (e) {
      debugPrint('Picked for you failed: $e');
    }
  }

  Future<void> _loadDynamicMixes(bool Function() stale, {bool notifyOnFinish = true}) async {
    if (!recommendation.personalization) {
      _dynamicMixes = const [];
      return;
    }
    try {
      final mixes = await recommendation.dynamicMixes();
      if (stale()) return;
      _dynamicMixes = [for (final m in mixes) HomeSongs(m.title, m.tracks)];
      if (notifyOnFinish) _notify();
    } catch (e) {
      debugPrint('Dynamic mixes failed: $e');
    }
  }

  Future<void> _loadBecausePlayed(bool Function() stale, {bool notifyOnFinish = true}) async {
    if (!recommendation.personalization) {
      _becausePlayed = null;
      return;
    }
    final seed = library.recent
        .where((t) => !t.id.startsWith('local_'))
        .firstOrNull;
    if (seed == null) {
      _becausePlayed = null;
      return;
    }
    try {
      final tracks = await recommendation.radio(seed, limit: 14);
      if (stale()) return;
      _becausePlayed = tracks.length >= 4
          ? HomeSongs('Because you played ${seed.title}', tracks)
          : null;
      if (notifyOnFinish) _notify();
    } catch (e) {
      debugPrint('Because you played failed: $e');
    }
  }

  Future<void> _loadBecauseSearched(bool Function() stale, {bool notifyOnFinish = true}) async {
    if (!recommendation.personalization) {
      _becauseSearched = null;
      return;
    }
    final query = recommendation.recentSearches(limit: 1).firstOrNull;
    if (query == null) {
      _becauseSearched = null;
      return;
    }
    try {
      final hits = await repository.searchTracks(query, limit: 10);
      var more = const <Track>[];
      final lead = hits.firstOrNull;
      if (lead != null) {
        try {
          more = await repository.similarTracks(lead, limit: 12);
        } catch (_) {
          // Search results alone are still a fine row.
        }
      }
      if (stale()) return;
      final blocked = recommendation.engine.blockedTracks;
      final out = <Track>[];
      for (final t in [...hits.take(5), ...more, ...hits.skip(5)]) {
        if (blocked.contains(t.id)) continue;
        if (out.any((o) => o.id == t.id || sameWork(o, t))) continue;
        out.add(t);
        if (out.length >= 16) break;
      }
      _becauseSearched = out.length >= 4
          ? HomeSongs('Because you searched “$query”', out)
          : null;
      if (notifyOnFinish) _notify();
    } catch (e) {
      debugPrint('Because you searched failed: $e');
    }
  }

  // ---- triggers ------------------------------------------------------------

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final at = _refreshedAt;
    if (at == null || DateTime.now().difference(at) > _staleAfter) {
      unawaited(personalization.refreshRegion());
      unawaited(refresh(force: true));
    }
  }

  void _onLanguageSettings() {
    // Settings can notify for unrelated reasons; only a real change in the
    // resulting languages is worth refetching.
    if (personalization.languages.join(',') == _languageKey) return;
    _languageDebounce?.cancel();
    _languageDebounce = Timer(
      const Duration(milliseconds: 400),
      () => unawaited(refresh(force: true)),
    );
  }

  // ---- ordering ------------------------------------------------------------

  List<Track> _byLanguage(List<Track> tracks) {
    if (_languages.isEmpty) return tracks;
    int rank(Track t) {
      final i = _languages.indexOf((t.language ?? '').toLowerCase());
      return i == -1 ? _languages.length : i;
    }

    final indexed = [for (var i = 0; i < tracks.length; i++) (i, tracks[i])];
    indexed.sort((a, b) {
      final byLanguage = rank(a.$2).compareTo(rank(b.$2));
      return byLanguage != 0 ? byLanguage : a.$1.compareTo(b.$1);
    });
    return [for (final e in indexed) e.$2];
  }

  /// Playlists carry the language in their title ("Gujarati: India Superhits
  /// Top 50"); put the listener's languages first.
  List<PlaylistSummary> _byTitle(List<PlaylistSummary> lists) {
    if (_languages.isEmpty) return lists;
    int rank(PlaylistSummary p) {
      final title = p.title.toLowerCase();
      for (var i = 0; i < _languages.length; i++) {
        if (title.contains(_languages[i])) return i;
      }
      return _languages.length;
    }

    final indexed = [for (var i = 0; i < lists.length; i++) (i, lists[i])];
    indexed.sort((a, b) {
      final byLanguage = rank(a.$2).compareTo(rank(b.$2));
      return byLanguage != 0 ? byLanguage : a.$1.compareTo(b.$1);
    });
    return [for (final e in indexed) e.$2];
  }

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _languageDebounce?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    personalization.removeListener(_onLanguageSettings);
    super.dispose();
  }
}
