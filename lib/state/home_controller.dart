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
  static const _retryAfter = Duration(seconds: 20);

  List<String> _languages = const [];
  String _selectedLanguageFilter = 'All';
  String _activeSelection = 'All';
  final Map<String, ({List<Track> picked, List<HomeSongs> mixes})> _rowsCache =
      {};
  final Map<String, HomeFeed> _languageFeeds = {};
  HomeFeed? _feed;
  List<Track> _picked = const [];
  List<HomeSongs> _dynamicMixes = const [];
  List<String> _artistNames = const [];
  HomeSongs? _becausePlayed;
  HomeSongs? _becauseSearched;
  bool _loading = false;
  bool _feedFailed = false;
  Timer? _retry;
  int _failures = 0;
  bool _disposed = false;
  int _generation = 0;
  int _rowsToken = 0;
  DateTime? _refreshedAt;
  Timer? _refreshDebounce;
  String _languageKey = '';
  String _tasteKey = '';
  int _blockCount = 0;

  /// Languages the current content was built for, most important first.
  List<String> get languages => _languages;
  String get languageLabel => _languages.map(MusicLanguages.label).join(' · ');
  bool get loading => _loading;

  /// The last try to reach the catalog failed. Saved content may still show.
  bool get feedFailed => _feedFailed;
  DateTime? get refreshedAt => _refreshedAt;

  /// Goes up with every refresh, so a tab that loads its own list knows when
  /// to load it again.
  int get contentVersion => _generation;

  String get greeting {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) return 'Good morning';
    if (hour >= 12 && hour < 17) return 'Good afternoon';
    if (hour >= 17 && hour < 22) return 'Good evening';
    return 'Late night';
  }

  String get selectedLanguageFilter => _selectedLanguageFilter;
  set selectedLanguageFilter(String lang) {
    if (_selectedLanguageFilter == lang) return;
    _selectedLanguageFilter = lang;
    // The old language's rows must not sit under the new language's name.
    _picked = const [];
    _dynamicMixes = const [];
    _notify();
    unawaited(_loadRows());
    unawaited(_loadLanguageFeed());
  }

  /// The filter as a catalog language, or null for "All".
  String? get activeLanguage => _selectedLanguageFilter == 'All'
      ? null
      : _selectedLanguageFilter.toLowerCase();

  String get activeSelection => _activeSelection;

  /// Switches the tab. The Overview rows stay loaded behind the other tabs,
  /// which load their own list, so coming back is instant.
  void setSelection(String sel) {
    final target = sel.trim();
    if (_activeSelection == target) return;
    _activeSelection = target;
    _notify();
  }

  HomeFeed? get feed => _feed;
  List<Track> get picked => _picked;
  List<HomeSongs> get dynamicMixes => _dynamicMixes;
  HomeSongs? get becausePlayed => _becausePlayed;
  HomeSongs? get becauseSearched => _becauseSearched;

  /// Artists for the listener: the ones they play most, then the biggest names
  /// in their languages.
  List<String> get artistNames {
    final lang = activeLanguage;
    if (lang != null) return LocalCatalog.popularArtists([lang]);
    return _artistNames.isEmpty
        ? LocalCatalog.popularArtists(_languages)
        : _artistNames;
  }

  /// The catalog feed for the active language filter, once it has loaded.
  HomeFeed? get _filterFeed => _languageFeeds[activeLanguage];

  /// Trending and new songs, filtered by active language filter if specified.
  List<Track> get trending {
    final lang = activeLanguage;
    if (lang == null) return _byLanguage(_allowed(_feed?.tracks ?? const []));
    final all = (_filterFeed ?? _feed)?.tracks ?? const <Track>[];
    return _allowed([
      for (final t in all)
        if ((t.language ?? '').toLowerCase() == lang) t,
    ]);
  }

  List<PlaylistSummary> get charts => _filtered((feed) => feed.charts);

  List<PlaylistSummary> get playlists => _filtered((feed) => feed.playlists);

  List<PlaylistSummary> _filtered(
    List<PlaylistSummary> Function(HomeFeed feed) of,
  ) {
    final lang = activeLanguage;
    final feed = lang == null ? _feed : _filterFeed ?? _feed;
    final all = feed == null ? const <PlaylistSummary>[] : of(feed);
    if (lang == null) return _byTitle(all, _languages);
    final named = all
        .where((p) => '${p.title} ${p.subtitle}'.toLowerCase().contains(lang))
        .toList();
    return named.isNotEmpty ? named : _byTitle(all, _languages);
  }

  /// Albums carry no language, so the filter uses the feed the catalog built
  /// for that language.
  List<AlbumSummary> get albums =>
      (activeLanguage == null ? _feed : _filterFeed ?? _feed)?.albums ??
      const [];

  List<String> get _activeLanguages {
    final lang = activeLanguage;
    if (lang == null) return _languages;
    return [
      lang,
      for (final l in _languages)
        if (l != lang) l,
    ];
  }

  // Mixes rebuilt around the listener's active selection & languages.
  Mix get hero =>
      LocalCatalog.heroForSelection(_activeSelection, _activeLanguages);

  List<Mix> get mixes =>
      LocalCatalog.madeForYouSelection(_activeSelection, _activeLanguages);

  Map<String, Mix> get filters => LocalCatalog.filters(_activeLanguages);

  Future<void>? _starting;

  Future<void> start() => _starting ??= _start();

  Future<void> _start() async {
    // Languages depend on saved settings and listening history.
    await Future.wait([personalization.start(), recommendation.start()]);
    if (_disposed) return;
    WidgetsBinding.instance.addObserver(this);
    personalization.addListener(_onLanguageSettings);
    _rememberTaste();
    recommendation.addListener(_onRecommendation);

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
  ///
  /// Sections appear as they load. One slow source does not hold the rest.
  Future<void> refresh({bool force = false}) async {
    if (_disposed) return;
    final generation = ++_generation;
    _loading = true;
    _languages = personalization.languages;
    _languageKey = _languages.join(',');
    final langs = _languages;

    if (force) {
      recommendation.engine.clearCache();
      _rowsCache.clear();
      _languageFeeds.clear();
    }
    _updateArtistNames();
    _notify();

    bool stale() => _disposed || generation != _generation;

    try {
      final rows = _loadRows();
      await Future.wait([
        _loadFeed(langs, force: force, stale: stale),
        _loadLanguageFeed(),
        rows,
        _loadBecausePlayed(stale, rows),
        _loadBecauseSearched(stale, rows),
      ]);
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
  }) async {
    try {
      final fresh = await recommendation.engine.homeFeed(langs, force: force);
      if (stale()) return;
      _setFeedFailed(fresh.isEmpty);
      if (fresh.isEmpty) return;
      _feed = fresh;
      _notify();
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_kFeed, jsonEncode(fresh.toJson()));
    } catch (e) {
      // Keep whatever is on screen (the saved feed) when offline.
      debugPrint('Home feed failed: $e');
      if (!stale()) _setFeedFailed(true);
    }
  }

  /// After a failure, tries again by itself so Home recovers when the
  /// connection comes back.
  void _setFeedFailed(bool failed) {
    _retry?.cancel();
    if (failed) {
      // 20 s, 40 s, 80 s, then every 160 s.
      _retry = Timer(
        _retryAfter * (1 << _failures.clamp(0, 3)),
        () => unawaited(refresh(force: true)),
      );
    }
    _failures = failed ? _failures + 1 : 0;
    _feedFailed = failed;
    _notify();
  }

  /// Trending, charts and albums made for the filtered language.
  Future<void> _loadLanguageFeed() async {
    final lang = activeLanguage;
    if (lang == null || _languageFeeds.containsKey(lang)) return;
    try {
      final fresh = await recommendation.engine.homeFeed([lang]);
      if (_disposed || fresh.isEmpty) return;
      _languageFeeds[lang] = fresh;
      _notify();
    } catch (e) {
      debugPrint('Home feed for $lang failed: $e');
    }
  }

  /// "Picked For You", then the mixes made from what it left over.
  Future<void> _loadRows() async {
    final token = ++_rowsToken;
    final lang = activeLanguage == null ? null : _selectedLanguageFilter;
    final key = lang ?? 'All';
    // A newer language or refresh owns the rows from the moment it starts.
    bool stale() => _disposed || token != _rowsToken;

    final cached = _rowsCache[key];
    if (cached != null) {
      _picked = cached.picked;
      _dynamicMixes = cached.mixes;
      _notify();
      return;
    }

    try {
      final tracks = await recommendation.forSelection(
        'For You',
        language: lang,
        limit: 20,
      );
      if (stale()) return;
      // Nothing came back: keep the last good row rather than blank it.
      if (tracks.isNotEmpty) {
        _picked = tracks;
        _notify();
      }

      final mixes = await recommendation.dynamicMixesForSelection(
        'For You',
        language: lang,
        limit: 14,
        exclude: tracks,
      );
      if (stale()) return;
      if (tracks.isNotEmpty) {
        _dynamicMixes = [for (final m in mixes) HomeSongs(m.title, m.tracks)];
        if (mixes.isNotEmpty) {
          _rowsCache[key] = (picked: _picked, mixes: _dynamicMixes);
        }
        _notify();
      }
    } catch (e) {
      debugPrint('Picked for you failed (lang: $lang): $e');
    }
  }

  Future<void> _loadBecausePlayed(
    bool Function() stale,
    Future<void> rows,
  ) async {
    final seed = recommendation.personalization
        ? library.recent.where((t) => !t.id.startsWith('local_')).firstOrNull
        : null;
    if (seed == null) {
      _becausePlayed = null;
      return;
    }
    try {
      final tracks = await recommendation.radio(seed, limit: 20);
      await rows;
      if (stale()) return;
      final row = _notOnScreen(tracks).take(14).toList();
      _becausePlayed = row.length >= 4
          ? HomeSongs('Because you played ${seed.title}', row)
          : null;
      _notify();
    } catch (e) {
      debugPrint('Because you played failed: $e');
    }
  }

  Future<void> _loadBecauseSearched(
    bool Function() stale,
    Future<void> rows,
  ) async {
    final query = recommendation.personalization
        ? recommendation.recentSearches(limit: 1).firstOrNull
        : null;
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
      await rows;
      if (stale()) return;
      final out = <Track>[];
      for (final t in _notOnScreen(
        _allowed([...hits.take(5), ...more, ...hits.skip(5)]),
      )) {
        if (out.any((o) => sameWork(o, t))) continue;
        out.add(t);
        if (out.length >= 16) break;
      }
      _becauseSearched = out.length >= 4
          ? HomeSongs('Because you searched “$query”', out)
          : null;
      _notify();
    } catch (e) {
      debugPrint('Because you searched failed: $e');
    }
  }

  List<Track> _allowed(List<Track> tracks) =>
      recommendation.engine.allowed(tracks);

  /// [tracks] without the songs the rows above already show, unless that
  /// would leave too few for a row of its own.
  List<Track> _notOnScreen(List<Track> tracks) {
    final shown = [
      ..._picked,
      for (final mix in _dynamicMixes) ...mix.tracks,
    ];
    final fresh = [
      for (final t in tracks)
        if (!shown.any((s) => sameWork(s, t))) t,
    ];
    return fresh.length >= 4 ? fresh : tracks;
  }

  void _updateArtistNames() {
    if (!recommendation.personalization) {
      _artistNames = const [];
      return;
    }
    final seen = <String>{};
    _artistNames = [
      for (final name in [
        for (final a in recommendation.topArtists(limit: 4)) a.artist,
        ...LocalCatalog.popularArtists(_languages),
      ])
        if (!recommendation.blockedArtists.contains(name.toLowerCase()) &&
            seen.add(name.toLowerCase()))
          name,
    ].take(10).toList();
  }

  // ---- triggers ------------------------------------------------------------

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) return;
    final at = _refreshedAt;
    if (at == null ||
        _feedFailed ||
        DateTime.now().difference(at) > _staleAfter) {
      unawaited(personalization.refreshRegion());
      unawaited(refresh(force: true));
    }
  }

  void _onLanguageSettings() {
    // Settings can notify for unrelated reasons; only a real change in the
    // resulting languages is worth refetching.
    if (personalization.languages.join(',') == _languageKey) return;
    _refreshSoon();
  }

  /// Remembers what the current rows were built from.
  void _rememberTaste() {
    _tasteKey =
        '${recommendation.personalization}|'
        '${recommendation.tasteProfile.completedAt}';
    _blockCount =
        recommendation.blockedTracks.length +
        recommendation.blockedArtists.length;
  }

  /// "Not interested" and "hide artist" take the song off the screen at once.
  /// A finished taste quiz or the personalization switch rebuilds everything.
  void _onRecommendation() {
    final tasteKey = _tasteKey;
    final blocks = _blockCount;
    _rememberTaste();
    if (_blockCount > blocks) {
      HomeSongs? trim(HomeSongs? row) => row == null
          ? null
          : HomeSongs(row.title, _allowed(row.tracks));
      _picked = _allowed(_picked);
      _dynamicMixes = [for (final m in _dynamicMixes) trim(m)!];
      _becausePlayed = trim(_becausePlayed);
      _becauseSearched = trim(_becauseSearched);
      _rowsCache.clear();
      _updateArtistNames();
      _notify();
    }
    // An undone block brings its songs back.
    if (_tasteKey != tasteKey || _blockCount < blocks) _refreshSoon();
  }

  void _refreshSoon() {
    _refreshDebounce?.cancel();
    _refreshDebounce = Timer(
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
  List<PlaylistSummary> _byTitle(
    List<PlaylistSummary> lists,
    List<String> languages,
  ) {
    if (languages.isEmpty) return lists;
    int rank(PlaylistSummary p) {
      final title = p.title.toLowerCase();
      for (var i = 0; i < languages.length; i++) {
        if (title.contains(languages[i])) return i;
      }
      return languages.length;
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
    _refreshDebounce?.cancel();
    _retry?.cancel();
    recommendation.removeListener(_onRecommendation);
    WidgetsBinding.instance.removeObserver(this);
    personalization.removeListener(_onLanguageSettings);
    super.dispose();
  }
}
