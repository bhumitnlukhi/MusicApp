import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import '../data/models.dart';
import '../data/music_repository.dart';
import '../state/library_controller.dart';
import 'collaborative.dart';
import 'models.dart';
import 'ranker.dart';
import 'similarity.dart';
import 'taste.dart';

/// Builds a recommendation list without touching playback.
///
/// Candidates come from the catalog's own recommendation endpoints first
/// (radio stations seeded with songs the listener played, "more like this",
/// artist radio, language-specific trending), then from the listener's recent
/// searches. Plain text search by title is only the last fallback, because it
/// matches words rather than taste. Everything is then ranked on-device.
class RecommendationEngine {
  RecommendationEngine({
    required this.repository,
    required this.library,
    TasteBuilder? taste,
    Ranker? ranker,
  }) : taste = taste ?? TasteBuilder(),
       ranker = ranker ?? const Ranker();

  final MusicRepository repository;
  final LibraryController library;
  final TasteBuilder taste;
  final Ranker ranker;
  final _collaborative = CollaborativeIndex();
  final _sequential = SequentialModel();
  bool _modelsStale = true;

  /// Rebuilt from the event log only when something reads them. Playback logs
  /// events constantly, and a rebuild walks the whole log and every playlist.
  CollaborativeIndex get collaborative {
    _refreshModels();
    return _collaborative;
  }

  SequentialModel get sequential {
    _refreshModels();
    return _sequential;
  }

  List<RecEvent> events = const [];
  Set<String> blockedTracks = {};
  Set<String> blockedArtists = {};
  String sessionId = '';
  bool personalization = true;
  bool continuousPlay = false;
  final Map<String, Track> knownTracks = {};
  Map<String, Map<String, double>> persistedCoOccurrence = const {};

  /// The listener's languages, most important first. Wired by the controller
  /// to the personalization settings.
  List<String> Function() languages = () => const [];

  /// Genres picked in the taste quiz.
  List<String> Function() genres = () => const [];

  /// Languages picked in the taste quiz. Each gets a share of For You.
  List<String> Function() chosenLanguages = () => const [];

  final _cache = <String, _CacheEntry>{};
  final _selectionCache = <String, _CacheEntry>{};
  final _inFlight = <String, Future<List<RankedTrack>>>{};
  int _cacheEpoch = 0;
  final _feeds = <String, HomeFeed>{};
  static const _cacheFor = Duration(minutes: 10);
  static const _feedFor = Duration(minutes: 10);
  static const _callTimeout = Duration(seconds: 7);
  static const candidateBudget = 120;

  /// How far a seedless list is ranked, whatever the caller shows of it. The
  /// rest is what the mixes are made from, so Home needs one candidate pass.
  static const _rankDepth = 60;

  void ingest(List<RecEvent> next) {
    events = next;
    _modelsStale = true;
  }

  void _refreshModels() {
    if (!_modelsStale) return;
    _modelsStale = false;
    _rememberLibraryTracks();
    // Always rebuild from the full event log + library. Persisted
    // co-occurrence is a snapshot for durability / future incremental work,
    // not merged here (that would double-count on every ingest).
    _collaborative.rebuild(events: events, library: library);
    _sequential.rebuild(events);
  }

  static const _maxKnownTracks = 2000;

  void rememberTracks(Iterable<Track> tracks) {
    for (final track in tracks) {
      if (track.id.isNotEmpty) {
        knownTracks.remove(track.id);
        knownTracks[track.id] = track;
      }
    }
    while (knownTracks.length > _maxKnownTracks) {
      knownTracks.remove(knownTracks.keys.first);
    }
  }

  void _rememberLibraryTracks() {
    rememberTracks([
      ...library.liked,
      ...library.recent,
      for (final p in library.playlists) ...p.tracks,
    ]);
  }

  Set<String> lessLikeArtists({Duration within = const Duration(days: 30)}) {
    final cutoff = DateTime.now().subtract(within);
    final out = <String>{};
    for (final e in events) {
      if (e.type != RecEventType.lessLikeThis) continue;
      if (e.at.isBefore(cutoff)) continue;
      final artist = (e.artist ?? '').split(',').first.trim().toLowerCase();
      if (artist.isNotEmpty) out.add(artist);
    }
    return out;
  }

  TasteSnapshot snapshot() => taste.build(
    events: events,
    library: library,
    blockedTrackIds: blockedTracks,
    blockedArtists: blockedArtists,
    sessionId: sessionId,
  );

  /// Language preference as listening weights, for the language settings.
  Map<String, double> languageHistory() {
    final out = <String, double>{};
    snapshot().languages.forEach((k, v) {
      if (v > 0) out[k] = v;
    });
    return out;
  }

  /// Catalog home content, cached per language list so the home screen, its
  /// language filter and For You share requests. [force] skips the cache (pull
  /// to refresh, new app open).
  Future<HomeFeed> homeFeed(List<String> langs, {bool force = false}) async {
    final key = langs.join(',');
    final cached = _feeds[key];
    if (!force &&
        cached != null &&
        DateTime.now().difference(cached.fetchedAt) < _feedFor) {
      return cached;
    }
    final fresh = await repository.homeFeed(langs);
    _feeds.remove(key);
    _feeds[key] = fresh;
    if (_feeds.length > 4) _feeds.remove(_feeds.keys.first);
    return fresh;
  }

  /// Songs offered in earlier sessions this week and never played since, with
  /// the number of sessions they were offered in.
  Map<String, int> unplayedShows() {
    final cutoff = DateTime.now().subtract(const Duration(days: 7));
    final sessions = <String, Set<String>>{};
    for (final e in events) {
      final id = e.trackId;
      if (id == null || e.at.isBefore(cutoff)) continue;
      switch (e.type) {
        case RecEventType.recommendationShown:
          if (e.sessionId != sessionId) {
            sessions.putIfAbsent(id, () => {}).add(e.sessionId);
          }
        case RecEventType.trackStarted ||
            RecEventType.trackCompleted ||
            RecEventType.trackLiked ||
            RecEventType.searchPlayed:
          sessions.remove(id);
        default:
          break;
      }
    }
    return {for (final e in sessions.entries) e.key: e.value.length};
  }

  /// Shares one run between callers that ask for the same list at the same
  /// time, and drops results that [clearCache] made outdated while loading.
  Future<List<RankedTrack>> _cachedRun(
    Map<String, _CacheEntry> cache,
    String key,
    Future<List<RankedTrack>> Function() run, {
    required int keep,
  }) {
    final hit = cache[key];
    if (hit != null && DateTime.now().difference(hit.at) < _cacheFor) {
      return Future.value(hit.tracks);
    }
    final running = _inFlight[key];
    if (running != null) return running;
    final epoch = _cacheEpoch;
    late final Future<List<RankedTrack>> job;
    job = () async {
      try {
        final result = await run();
        // An empty list is a failed load, not an answer worth keeping.
        if (epoch == _cacheEpoch && result.isNotEmpty) {
          cache[key] = _CacheEntry(DateTime.now(), result);
          if (cache.length > keep) cache.remove(cache.keys.first);
        }
        return result;
      } finally {
        if (epoch == _cacheEpoch) unawaited(_inFlight.remove(key));
      }
    }();
    return _inFlight[key] = job;
  }

  /// [seed] biases radio modes. Null means a general For You list.
  Future<List<RankedTrack>> recommend({
    Track? seed,
    String? artistName,
    String? language,
    int limit = 24,
    bool radio = false,
  }) async {
    final profile = snapshot();
    final langs = _languageOrder(language);
    // Diversifying is greedy, so a shorter list is a prefix of a longer one.
    final depth = seed == null ? math.max(limit, _rankDepth) : limit;
    final key = [
      'recommend',
      personalization,
      seed?.id,
      artistName,
      language?.toLowerCase(),
      langs.join(','),
      depth,
      radio,
      profile.interactionCount,
      profile.recentIds.take(3).join(','),
      sessionId,
    ].join('|');
    final ranked = await _cachedRun(
      _cache,
      key,
      () => _recommend(
        profile: profile,
        langs: langs,
        seed: seed,
        artistName: artistName,
        onlyLanguage: language?.toLowerCase(),
        limit: depth,
        radio: radio,
      ),
      keep: 24,
    );
    return ranked.length <= limit ? ranked : ranked.sublist(0, limit);
  }

  List<String> _languageOrder(String? first) {
    final lead = first?.trim().toLowerCase() ?? '';
    return [
      if (lead.isNotEmpty) lead,
      for (final l in languages())
        if (l != lead) l,
    ];
  }

  Future<List<RankedTrack>> _recommend({
    required TasteSnapshot profile,
    required List<String> langs,
    required int limit,
    required bool radio,
    Track? seed,
    String? artistName,
    String? onlyLanguage,
  }) async {
    final prefs = languagePrefs(langs, seed: seed, radio: radio);
    final exclude = _excluded(seed: seed, radio: radio);
    final seededRadio = radio && seed != null;
    final useHistory = personalization && !seededRadio;

    // Radio follows the song that is playing. History and likes stay out of
    // that list so a bhajan from earlier cannot steer a romantic queue.
    final seeds = <Track>[
      ?seed,
      if (useHistory) ...library.recent.take(6),
      if (useHistory) ...library.liked.take(6),
    ];

    final pool = _CandidatePool((track) {
      if (onlyLanguage != null && !_inLanguage(track, onlyLanguage)) {
        return false;
      }
      if (seed != null && nearDuplicateTitle(seed, track)) return false;
      if (seededRadio) {
        if (songKindsConflict(seed, track)) return false;
        // Unless the seed itself is a lofi/remix/cover, neither is Next.
        if (!_hasEditionKeyword(seed.title) &&
            _hasEditionKeyword(track.title)) {
          return false;
        }
        // A score cue or a mashup is not a next song either.
        if (!_isCueOrMashup(seed.title) && _isCueOrMashup(track.title)) {
          return false;
        }
      }
      // Next-up is new songs. Anything already in listening history stays out.
      return !(radio && _isRecentHistory(track));
    });

    // Liked songs and playlists are taste for For You. On radio they are
    // history, and a liked bhajan would otherwise sit in a romantic queue.
    if (useHistory) {
      for (final track in library.liked) {
        pool.consider(track, 'library', 0.4);
      }
      for (final track in playlistNeighbors(library, {
        ?seed?.id,
        ...profile.likedIds,
      })) {
        pool.consider(track, 'playlist', 0.5);
      }
    }

    var devotionalRadio = false;

    // Stage 2: local co-listening neighbors as candidates.
    _coOccurrenceCandidates(
      seed: seed,
      profile: profile,
      consider: pool.consider,
      history: useHistory,
    );

    if (seed != null) {
      final devotional = await _seedCandidates(
        seed,
        artistName,
        pool.considerAll,
      );
      devotionalRadio = radio && devotional;
    } else {
      await _tasteCandidates(profile, langs, pool.considerAll);
    }

    final share = seed == null && onlyLanguage == null && personalization
        ? [for (final l in chosenLanguages()) l.toLowerCase()]
        : const <String>[];
    if (share.length > 1) {
      // A share needs songs to fill it.
      await Future.wait([
        for (final l in share)
          if (pool.candidates
                  .where((c) => c.track.language?.toLowerCase() == l)
                  .length <
              limit ~/ (share.length + 1))
            _searched('$l hits', 20).then(
              (t) => pool.considerAll(t, 'trending', 0.5, 0.35),
            ),
      ]);
    }

    // Plain search is the fallback when the catalog endpoints gave too few.
    if (pool.length < 14) {
      final queries = _queries(
        profile: profile,
        seed: seed,
        artistName: artistName,
        languages: onlyLanguage == null ? langs : [onlyLanguage],
      );
      for (
        var i = 0;
        i < queries.length && pool.length < candidateBudget;
        i += 3
      ) {
        final batch = queries.skip(i).take(3).toList();
        final pages = await Future.wait(
          batch.map((q) => _searched(q, 12)),
        );
        for (var b = 0; b < pages.length; b++) {
          final source = _sourceFor(batch[b], profile, seed, artistName);
          for (final track in pages[b]) {
            // A search for the singer also finds their film songs.
            if (devotionalRadio && !looksDevotional(track)) continue;
            pool.consider(track, source, 0.4);
          }
        }
      }
    }

    final ranked = ranker.rank(
      candidates: pool.candidates,
      taste: _effective(profile),
      seeds: seeds,
      collaborative: collaborative,
      sequential: sequential,
      now: DateTime.now(),
      previousTrackId:
          seed?.id ?? (useHistory ? library.recent.firstOrNull?.id : null),
      limit: limit,
      languagePrefs: prefs,
      excludeIds: exclude,
      continuousPlay: continuousPlay,
      radio: radio,
      lessLikeArtists: lessLikeArtists(),
      unplayedShows: personalization ? unplayedShows() : const {},
      shareLanguages: share,
    );
    rememberTracks([for (final r in ranked) r.track]);
    return ranked;
  }

  /// What ranking may know about the listener. Blocks are settings, so they
  /// still apply with personalization off. History does not.
  TasteSnapshot _effective(TasteSnapshot profile) => personalization
      ? profile
      : TasteSnapshot(
          longArtists: const {},
          sessionArtists: const {},
          languages: const {},
          likedIds: const {},
          recentIds: const [],
          blockedTrackIds: profile.blockedTrackIds,
          blockedArtists: profile.blockedArtists,
          hourAffinity: const {},
          searchQueries: const [],
          interactionCount: 0,
        );

  /// Songs with no language tag stay: the catalog leaves some untagged.
  static bool _inLanguage(Track track, String language) {
    final own = track.language?.toLowerCase() ?? '';
    return own.isEmpty || own == language;
  }

  void clearCache() {
    _cacheEpoch++;
    _cache.clear();
    _selectionCache.clear();
    _inFlight.clear();
    _feeds.clear();
  }

  /// Home mixes, each from a different angle and none repeating a song from
  /// another or from [exclude] (the rows already on screen).
  ///
  /// The ranked list keeps this to the candidate pass Home already made. Only
  /// Language Focus asks for more, when that list is short on the language.
  Future<List<({String id, String title, List<Track> tracks})>> dynamicMixes({
    int limit = 14,
    String? language,
    Iterable<Track> exclude = const [],
  }) async {
    final langs = _languageOrder(language);
    final primary = langs.firstOrNull ?? 'hindi';
    final primaryLabel = _titleCase(primary);
    final used = _UsedWorks(exclude);

    final pool = await recommend(language: language, limit: _rankDepth);
    final daily = used.takeFrom(pool.map((r) => r.track), limit);

    // Artists new to the listener and songs that are not big hits, best match
    // first. Sorting by fewest plays put near-unknown uploads on top.
    final deep = used.takeFrom(
      pool
          .where((r) => (r.parts['discovery'] ?? 0) >= 0.45)
          .map((r) => r.track)
          .where((t) => _isHeard(t) && (t.playCount ?? 0) < 10000000),
      limit,
    );

    bool inPrimary(Track t) => (t.language ?? '').toLowerCase() == primary;
    final focus = used.takeFrom(
      pool.map((r) => r.track).where(inPrimary),
      limit,
    );
    if (focus.length < limit) {
      final pages = await Future.wait([
        for (final q in ['$primary hits', 'top $primary songs'])
          _searched(q, 16),
      ]);
      final allowed = [
        for (final t in pages.expand((p) => p))
          if (inPrimary(t) && _mayOffer(t)) t,
      ];
      focus.addAll(used.takeFrom(allowed, limit - focus.length));
    }

    return [
      (id: 'daily_mix', title: 'Daily Mix', tracks: daily),
      (
        id: 'language_focus',
        title: 'Language Focus · $primaryLabel',
        tracks: focus,
      ),
      (id: 'deep_cuts', title: 'Deep Cuts', tracks: deep),
    ].where((m) => m.tracks.length >= 4).toList();
  }

  /// Playable and not blocked, for songs that skip the ranker.
  bool _mayOffer(Track track) =>
      track.id.isNotEmpty &&
      track.streamUrl.isNotEmpty &&
      !blockedTracks.contains(track.id) &&
      !ContentSimilarity.creditedArtists(track).any(blockedArtists.contains);

  /// [tracks] without anything the listener blocked or hid.
  List<Track> allowed(Iterable<Track> tracks) => [
    for (final t in tracks)
      if (_mayOffer(t)) t,
  ];

  /// Returns ranked recommendation candidate tracks specifically tuned for a
  /// given tab filter or sub-vibe selection (e.g. 'For You', 'Chill', 'Focus',
  /// 'Workout', 'Romance', 'Party', 'New Releases', 'Charts').
  Future<List<RankedTrack>> recommendForSelection(
    String selection, {
    String? language,
    int limit = 24,
  }) async {
    final sel = selection.trim().toLowerCase();
    if (_isForYou(sel)) return recommend(language: language, limit: limit);

    final langs = _languageOrder(language);
    final depth = math.max(limit, _rankDepth);
    final ranked = await _cachedRun(
      _selectionCache,
      'selection|$personalization|$sel|${language?.toLowerCase()}|'
          '${langs.join(',')}|$depth',
      () => _recommendForSelection(
        selection,
        sel,
        langs,
        onlyLanguage: language?.toLowerCase(),
        limit: depth,
      ),
      keep: 20,
    );
    return ranked.length <= limit ? ranked : ranked.sublist(0, limit);
  }

  static bool _isForYou(String sel) =>
      sel == 'for you' || sel == 'all' || sel == 'overview' || sel.isEmpty;

  Future<List<RankedTrack>> _recommendForSelection(
    String selection,
    String sel,
    List<String> langs, {
    required String? onlyLanguage,
    required int limit,
  }) async {
    final primaryLang = langs.firstOrNull ?? 'hindi';
    final others = onlyLanguage == null
        ? langs.skip(1).take(2).toList()
        : const <String>[];

    List<String> queries;
    final isNewReleases = sel.contains('new') || sel.contains('release');
    final isMood = sel == 'mood' || sel.contains('mood');
    final isCharts = sel.contains('chart') || sel.contains('hit');
    final isInstaReels = sel.contains('insta') || sel.contains('reel') || sel.contains('viral');
    final isTrending = sel.contains('trend');

    if (isTrending) {
      final curYear = DateTime.now().year;
      queries = [
        'latest $primaryLang songs $curYear',
        'trending now $primaryLang $curYear',
        'viral trending songs $curYear',
        'top trending hits $curYear',
        for (final l in others) ...[
          'trending $l songs $curYear',
          'latest $l hits $curYear',
        ],
      ];
    } else if (isInstaReels) {
      final curYear = DateTime.now().year;
      queries = [
        'instagram trending songs $curYear',
        'insta reels viral hits $curYear',
        'trending reels songs $primaryLang $curYear',
        'viral reels music $curYear',
        'top instagram reels audio $curYear',
        for (final l in others) ...[
          'trending reels $l $curYear',
          'insta reels $l hits',
        ],
      ];
    } else if (isMood) {
      queries = [
        '$primaryLang chill songs',
        '$primaryLang romantic hits',
        '$primaryLang happy feel good songs',
        '$primaryLang workout party hits',
        'lofi focus study beats',
        for (final l in others) ...[
          '$l chill unplugged',
          '$l romantic love songs',
        ],
      ];
    } else if (sel.contains('chill') || sel.contains('relax')) {
      queries = [
        '$primaryLang chill songs',
        '$primaryLang acoustic unplugged',
        'lofi chill beats',
        'weekend chill vibes',
      ];
    } else if (sel.contains('focus') || sel.contains('study')) {
      queries = [
        'lofi study beats',
        'ambient focus music',
        'instrumental chill',
        'focus deep work',
      ];
    } else if (sel.contains('workout') || sel.contains('energy')) {
      queries = [
        '$primaryLang workout songs',
        'high energy gym beats',
        'party motivation anthems',
        'dance cardio hits',
      ];
    } else if (sel.contains('romance') || sel.contains('love')) {
      queries = [
        '$primaryLang romantic hits',
        '$primaryLang love songs',
        'acoustic love ballads',
        'heart touching romance',
      ];
    } else if (sel.contains('party') || sel.contains('dance')) {
      queries = [
        '$primaryLang party hits',
        'club dance beats',
        'bhangra pop party',
        'top dance tracks',
      ];
    } else if (isNewReleases) {
      final curYear = DateTime.now().year;
      queries = [
        'latest $primaryLang songs $curYear',
        'new releases $curYear $primaryLang',
        'latest $primaryLang singles $curYear',
        for (final l in others) ...[
          'latest $l songs $curYear',
          'new releases $curYear $l',
        ],
        'top new releases $curYear',
        'fresh hits $curYear',
      ];
    } else if (isCharts) {
      final curYear = DateTime.now().year;
      queries = [
        'spotify top 50 global $curYear',
        'billboard hot 100 $curYear',
        'top 50 $primaryLang hits $curYear',
        '$primaryLang top charts $curYear',
        'viral hits $curYear global',
        for (final l in others) ...[
          'top 50 $l hits $curYear',
          'spotify top 50 $l',
        ],
      ];
    } else {
      queries = ['$primaryLang $selection', selection];
    }

    final exclude = _excluded(radio: false);
    final pool = _CandidatePool(
      (track) => onlyLanguage == null || _inLanguage(track, onlyLanguage),
    );
    final chart = <Track>[];
    final chartRanks = <String, int>{};

    if (isNewReleases || isCharts || isTrending) {
      try {
        final feed = await homeFeed(langs).timeout(_callTimeout);
        if (isCharts) {
          final charts = [
            for (final l in langs)
              ...feed.charts.where((c) => c.title.toLowerCase().contains(l)),
          ];
          final ordered = {...charts, ...feed.charts}.take(3).toList();
          final pages = await Future.wait([
            for (final p in ordered)
              _safe(
                () async => (await repository.catalogPlaylist(
                  p.id,
                  languages: langs,
                )).tracks,
              ),
          ]);
          for (var p = 0; p < pages.length; p++) {
            for (var i = 0; i < pages[p].length; i++) {
              final track = pages[p][i];
              chart.add(track);
              // Only the lead chart gives numbers, or two songs would be #1.
              if (p == 0) chartRanks.putIfAbsent(track.id, () => i + 1);
            }
          }
        } else {
          pool.considerAll(
            feed.tracks,
            isNewReleases ? 'new_release' : 'trending',
            0.95,
            0.6,
          );
        }
      } catch (e) {
        debugPrint('Catalog feed unavailable for $selection: $e');
      }
    }

    // A chart is a chart: its own order, not this listener's taste.
    if (chart.isNotEmpty) {
      final used = _UsedWorks(const []);
      final result = [
        for (final track in used.takeFrom(
          chart.where(
            (t) =>
                _mayOffer(t) &&
                (onlyLanguage == null || _inLanguage(t, onlyLanguage)),
          ),
          limit,
        ))
          RankedTrack(
            track: track,
            score: 0,
            parts: const {},
            sources: const {'chart'},
            chartRank: chartRanks[track.id],
          ),
      ];
      if (result.length >= 8) {
        rememberTracks([for (final r in result) r.track]);
        return result;
      }
      pool.considerAll(chart, 'chart', 0.95, 0.7);
    }

    final source = isNewReleases
        ? 'new_release'
        : isTrending || isInstaReels
        ? 'trending'
        : sel;
    final pages = await Future.wait(
      queries.map((q) => _searched(q, 14)),
    );
    for (var i = 0; i < pages.length; i++) {
      final top = 0.5 + 0.4 * (1 - i / pages.length);
      pool.considerAll(pages[i], source, top, top - 0.25);
    }

    if (personalization) {
      for (final track in library.liked) {
        final mood = track.knownMood ?? '';
        if (mood.isEmpty) continue;
        if (mood.contains(sel) ||
            (sel.contains('chill') && (mood == 'chill' || mood == 'sleep'))) {
          pool.consider(track, 'library', 0.6);
        }
      }
    }

    final result = ranker.rank(
      candidates: pool.candidates,
      taste: _effective(snapshot()),
      seeds: personalization ? library.recent.take(6).toList() : const [],
      collaborative: collaborative,
      sequential: sequential,
      now: DateTime.now(),
      limit: limit,
      languagePrefs: languagePrefs(langs),
      excludeIds: exclude,
      lessLikeArtists: lessLikeArtists(),
      isNewReleases: isNewReleases,
      isMood: isMood,
      unplayedShows: personalization ? unplayedShows() : const {},
    );
    rememberTracks([for (final r in result) r.track]);
    return result;
  }

  /// Generates dynamic playlists and mixes for the chosen tab or vibe selection.
  Future<List<({String id, String title, List<Track> tracks})>> dynamicMixesForSelection(
    String selection, {
    String? language,
    int limit = 12,
    Iterable<Track> exclude = const [],
  }) async {
    final sel = selection.trim().toLowerCase();
    if (_isForYou(sel)) {
      return dynamicMixes(limit: limit, language: language, exclude: exclude);
    }

    final pool = await recommendForSelection(
      selection,
      language: language,
      limit: _rankDepth,
    );
    if (pool.isEmpty) {
      return dynamicMixes(limit: limit, language: language, exclude: exclude);
    }
    final used = _UsedWorks(exclude);

    if (sel == 'mood') {
      List<Track> pick(Set<String> moods) => used.takeFrom(
        pool.map((r) => r.track).where((t) => moods.contains(t.inferredMood)),
        limit,
      );
      final result = [
        (
          id: 'mix_mood_chill',
          title: 'Chill & Relax',
          tracks: pick(const {'chill', 'sleep'}),
        ),
        (
          id: 'mix_mood_romantic',
          title: 'Romantic Melodies',
          tracks: pick(const {'romantic'}),
        ),
        (
          id: 'mix_mood_happy',
          title: 'Feel Good & Energy',
          tracks: pick(const {'happy', 'workout'}),
        ),
        (
          id: 'mix_mood_focus',
          title: 'Lo-Fi Focus',
          tracks: pick(const {'focus'}),
        ),
      ].where((m) => m.tracks.length >= 3).toList();
      if (result.isNotEmpty) return result;
    }

    final prefix = _titleCase(selection.trim());
    return [
      (
        id: 'mix_${sel}_1',
        title: '$prefix Essentials',
        tracks: used.takeFrom(pool.map((r) => r.track), limit),
      ),
      (
        id: 'mix_${sel}_2',
        title: '$prefix Radio & Deep Cuts',
        tracks: used.takeFrom(pool.map((r) => r.track), limit),
      ),
    ].where((m) => m.tracks.length >= 3).toList();
  }

  void _coOccurrenceCandidates({
    required Track? seed,
    required TasteSnapshot profile,
    required void Function(Track track, String source, double score) consider,
    required bool history,
  }) {
    final seeds = <String>{
      ?seed?.id,
      if (history) ...profile.likedIds.take(12),
      if (history) ...profile.recentIds.take(12),
    };
    for (final id in seeds) {
      final neighbors = collaborative.neighborsOf(id, limit: 8);
      for (var i = 0; i < neighbors.length; i++) {
        final track = knownTracks[neighbors[i]];
        if (track == null) continue;
        final score = 0.75 - (0.04 * i);
        consider(track, 'cooccur', score.clamp(0.35, 0.75));
      }
    }
  }

  /// Language → weight in 0..1, most important first. With a [seed], radio
  /// stays in the seed's language and only borrows other languages lightly.
  static Map<String, double> languagePrefs(
    List<String> langs, {
    Track? seed,
    bool radio = false,
  }) {
    final prefs = <String, double>{};
    for (var i = 0; i < langs.length; i++) {
      prefs[langs[i]] = (1.0 - 0.2 * i).clamp(0.4, 1.0);
    }
    final seedLanguage = seed?.language?.toLowerCase() ?? '';
    if (radio && seedLanguage.isNotEmpty) {
      prefs.updateAll((_, v) => v * 0.6);
      prefs[seedLanguage] = 1.0;
    }
    return prefs;
  }

  /// Songs that must not come back: just skipped, the seed's own recording,
  /// and, in radio, the whole listening history so Next is not a replay list.
  Set<String> _excluded({Track? seed, required bool radio}) {
    final out = <String>{?seed?.id};
    final cutoff = DateTime.now().subtract(const Duration(days: 14));
    for (final e in events) {
      if (e.type != RecEventType.trackSkipped || e.trackId == null) continue;
      if (e.at.isBefore(cutoff)) continue;
      final dur = e.durationMs ?? 0;
      final early = dur <= 0
          ? (e.positionMs ?? 0) < 30000
          : (e.positionMs ?? 0) < dur * 0.5;
      if (early) out.add(e.trackId!);
    }
    if (radio) out.addAll(library.recent.map((t) => t.id));
    return out;
  }

  /// True when [track] is (or is another release of) something already played.
  bool _isRecentHistory(Track track) {
    for (final past in library.recent) {
      if (past.id == track.id) return true;
      if (sameWork(past, track) || nearDuplicateTitle(past, track)) return true;
    }
    return false;
  }

  /// A queue that started with a bhajan is devotional even when the title does
  /// not say so, and then so is most of its station.
  static bool _isDevotional(Track seed, List<Track> station) =>
      songKind(seed) == SongKind.devotional ||
      (songKind(seed) == SongKind.unknown &&
          station.length >= 5 &&
          station.where(looksDevotional).length * 2 > station.length);

  /// Adds what the catalog plays after [seed]. True when that is devotional.
  Future<bool> _seedCandidates(
    Track seed,
    String? artistName,
    void Function(List<Track>, String, double, double) add,
  ) async {
    final seedLanguage = seed.language?.toLowerCase();
    final artist = artistName ?? _displayArtist(seed);
    // Radio is only the song that is playing. History companions used to
    // drag earlier listens (and their mood) into the station.

    final results = await Future.wait([
      // Radio asks for a long batch, so that the station alone can usually
      // fill the queue.
      _safe(
        () => repository.stationTracks(
          [seed],
          language: seedLanguage,
          limit: 20,
        ),
      ),
      _safe(() => repository.similarTracks(seed, limit: 20)),
      if (artist.isNotEmpty)
        _safe(
          () => repository.artistStation(
            artist,
            language: seedLanguage,
            limit: 10,
          ),
        )
      else
        Future.value(const <Track>[]),
    ]);
    final station = results[0];
    // Outside the station, a title that says nothing is a film song often
    // enough to spoil a devotional queue.
    final devotional = _isDevotional(seed, station);
    List<Track> fitting(List<Track> tracks) =>
        devotional ? tracks.where(looksDevotional).toList() : tracks;
    add(station, 'station', 0.95, 0.55);
    add(fitting(results[1]), 'similar', 0.9, 0.5);
    if (!_isNamesake(seed, artist, results[2])) {
      add(fitting(results[2]), 'artist', 0.7, 0.45);
    }
    return devotional;
  }

  /// Artist stations are found by name, and two people can share one. The
  /// catalog's artist id tells them apart, and so does the language.
  static bool _isNamesake(Track seed, String artist, List<Track> station) {
    final name = artist.trim().toLowerCase();
    if (seed.artistId != null &&
        ContentSimilarity.primaryArtist(seed) == name) {
      final ids = [
        for (final t in station)
          if (ContentSimilarity.primaryArtist(t) == name) ?t.artistId,
      ];
      if (ids.isNotEmpty) return !ids.contains(seed.artistId);
    }
    final language = seed.language?.toLowerCase() ?? '';
    if (language.isEmpty) return false;
    final tagged = [
      for (final t in station)
        if ((t.language ?? '').isNotEmpty) t.language!.toLowerCase(),
    ];
    return tagged.isNotEmpty &&
        tagged.where((l) => l == language).length * 2 < tagged.length;
  }

  Future<void> _tasteCandidates(
    TasteSnapshot profile,
    List<String> langs,
    void Function(List<Track>, String, double, double) add,
  ) async {
    final jobs = <Future<void>>[];
    final top = langs.take(2).toList();

    if (personalization) {
      // One station per language, seeded with what was played in it.
      for (final lang in top) {
        final seeds = _seedsFor(lang);
        if (seeds.isEmpty) continue;
        jobs.add(
          _safe(
            () => repository.stationTracks(seeds, language: lang, limit: 16),
          ).then((t) => add(t, 'station', 0.85, 0.5)),
        );
      }
      final latest = library.recent.firstOrNull ?? library.liked.firstOrNull;
      if (latest != null) {
        jobs.add(
          _safe(
            () => repository.similarTracks(latest, limit: 12),
          ).then((t) => add(t, 'similar', 0.8, 0.45)),
        );
      }
      final artists = profile.longArtists.entries
          .where((e) => e.value > 0)
          .toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      for (final name in _artistsOfTheDay([for (final e in artists) e.key])) {
        jobs.add(
          _safe(
            () => repository.artistStation(
              _titleCase(name),
              // A favourite may not sing in the first language.
              language: langs.length > 1 ? null : top.firstOrNull,
              limit: 10,
            ),
          ).then((t) => add(t, 'taste', 0.7, 0.4)),
        );
      }
      // The quiz genres matter most before there is listening to learn from.
      final genreTop = profile.interactionCount < 40 ? 0.65 : 0.45;
      for (final genre in genres().take(3)) {
        final query = '${top.firstOrNull ?? ''} $genre'.trim();
        jobs.add(
          _searched(query, 10).then((t) => add(t, 'genre', genreTop, 0.35)),
        );
      }
    }

    // Trending for the listener's languages doubles as the cold-start list.
    jobs.add(
      Future<void>(() async {
        try {
          final feed = await homeFeed(langs).timeout(_callTimeout);
          add(feed.tracks, 'trending', 0.55, 0.35);
        } catch (e) {
          debugPrint('Trending unavailable: $e');
        }
      }),
    );
    await Future.wait(jobs);
  }

  /// Five favourites to build stations from: always the top three, plus two of
  /// the next ones that change by the day, so Home does not freeze around the
  /// same few names.
  static List<String> _artistsOfTheDay(List<String> favourites) {
    final rest = favourites.skip(3).take(10).toList();
    final day = DateTime.now().difference(DateTime(2020)).inDays;
    return [
      ...favourites.take(3),
      for (var i = 0; i < math.min(2, rest.length); i++)
        rest[(day * 2 + i) % rest.length],
    ];
  }

  /// Up to three songs the listener played or liked in [language], one per
  /// artist, newest first.
  List<Track> _seedsFor(String language) {
    final out = <Track>[];
    final artists = <String>{};
    for (final t in [...library.recent, ...library.liked]) {
      if ((t.language ?? '').toLowerCase() != language) continue;
      if (t.id.startsWith('local_')) continue;
      if (!artists.add(ContentSimilarity.primaryArtist(t))) continue;
      out.add(t);
      if (out.length >= 3) break;
    }
    return out;
  }

  /// Songs for a text query. Searching a description also finds uploads named
  /// after it ("High Energy Gym Anthem", 15 plays), so those are left out.
  Future<List<Track>> _searched(String query, int limit) async => [
    for (final t in await _safe(
      () => repository.searchTracks(query, limit: limit),
    ))
      if (_isHeard(t)) t,
  ];

  /// Lesser known is fine, next to never played is not. Unknown counts pass.
  static bool _isHeard(Track track) => (track.playCount ?? 1000) >= 1000;

  Future<List<Track>> _safe(Future<List<Track>> Function() load) async {
    try {
      return await load().timeout(_callTimeout);
    } catch (e) {
      debugPrint('Recommendation source failed: $e');
      return const <Track>[];
    }
  }

  List<String> _queries({
    required TasteSnapshot profile,
    Track? seed,
    String? artistName,
    required List<String> languages,
  }) {
    final queries = <String>[];
    final seedKind = seed == null ? SongKind.unknown : songKind(seed);
    void add(String? q) {
      final text = q?.trim() ?? '';
      if (text.length < 2) return;
      if (seed != null && kindsConflict(seedKind, textKind(text))) return;
      if (!queries.any((e) => e.toLowerCase() == text.toLowerCase())) {
        queries.add(text);
      }
    }

    final lang = languages.firstOrNull;
    add(artistName);
    add(seed == null ? null : _displayArtist(seed));
    if (seed != null) {
      for (final q in siblingQueries(seed)) {
        add(q);
      }
    }
    // Old searches and favourite artists belong to For You. On a seeded
    // queue they pull in whatever was played last, including another mood.
    if (seed == null && personalization && !profile.coldStart) {
      final artists = profile.sessionArtists.entries
          .where((e) => e.value > 0)
          .toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      for (final e in artists.take(3)) {
        add(e.key);
      }
      final lasting = profile.longArtists.entries
          .where((e) => e.value > 0)
          .toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      for (final e in lasting.take(3)) {
        add(e.key);
      }
      for (final q in profile.searchQueries.reversed.take(2)) {
        add(q);
      }
    }
    // Language-pure fallbacks: the catalog treats a language word in the
    // query as a filter, so these stay in the listener's languages.
    for (final l in languages.take(2)) {
      add('latest $l songs');
      add('$l hits');
    }
    if (lang == null) {
      add('latest hindi songs');
      add('hindi hits');
    }
    return queries.take(10).toList();
  }

  String _sourceFor(
    String query,
    TasteSnapshot profile,
    Track? seed,
    String? artistName,
  ) {
    final q = query.toLowerCase();
    if (artistName != null && q == artistName.toLowerCase()) return 'artist';
    if (seed != null && q == ContentSimilarity.primaryArtist(seed)) {
      return 'similar';
    }
    if (profile.searchQueries.any((s) => s.toLowerCase() == q)) return 'search';
    if (profile.longArtists.containsKey(q) ||
        profile.sessionArtists.containsKey(q)) {
      return 'taste';
    }
    return 'trending';
  }

  static String _displayArtist(Track track) =>
      track.artist.split(',').first.trim();

  static String _titleCase(String s) => s
      .split(' ')
      .map((w) => w.isEmpty ? w : w[0].toUpperCase() + w.substring(1))
      .join(' ');

  /// Whole words only: "Discover" is not a cover and "Speedy" is not sped up.
  static final _editionKeyword = RegExp(
    r'\b(remix|lo-?fi|slowed|reverb|karaoke|instrumental|cover|8d|'
    r'(fe)?male version|unplugged|reprise|tribute|acoustic|sped up|speed up|'
    r'bass boosted|flip)\b',
    caseSensitive: false,
  );

  static bool _hasEditionKeyword(String title) =>
      _editionKeyword.hasMatch(title);

  static final _cueOrMashup = RegExp(
    r'\b(theme|bgm|background score|mashup)\b',
    caseSensitive: false,
  );

  static bool _isCueOrMashup(String title) => _cueOrMashup.hasMatch(title);
}

/// Candidates from every source, one entry per song.
class _CandidatePool {
  _CandidatePool(this._accepts);

  final bool Function(Track track) _accepts;
  final _byId = <String, Candidate>{};

  int get length => _byId.length;
  List<Candidate> get candidates => _byId.values.toList();

  void consider(Track track, String source, double score) {
    if (track.id.isEmpty || track.streamUrl.isEmpty) return;
    // Several sources naming one song is evidence for it, so merge first.
    final existing = _byId[track.id];
    if (existing != null) {
      existing.add(source, score);
      return;
    }
    if (!_accepts(track)) return;
    for (final other in _byId.values) {
      if (!nearDuplicateTitle(other.track, track)) continue;
      // Another release by the same artist counts for the one already here.
      if (sameRecording(other.track, track)) other.add(source, score);
      return;
    }
    _byId[track.id] = Candidate(
      track: track,
      sources: {source},
      sourceScores: {source: score},
    );
  }

  /// The catalog's order is its own relevance ranking: keep it as a score.
  void considerAll(List<Track> tracks, String source, double top, double low) {
    for (var i = 0; i < tracks.length; i++) {
      final t = tracks.length <= 1 ? 0.0 : i / (tracks.length - 1);
      consider(tracks[i], source, top - (top - low) * t);
    }
  }
}

/// Songs already handed out, so the next row takes different ones.
class _UsedWorks {
  _UsedWorks(Iterable<Track> tracks) : _tracks = [...tracks];

  final List<Track> _tracks;

  List<Track> takeFrom(Iterable<Track> tracks, int limit) {
    final out = <Track>[];
    for (final track in tracks) {
      if (out.length >= limit) break;
      if (_tracks.any((t) => nearDuplicateTitle(t, track))) continue;
      out.add(track);
      _tracks.add(track);
    }
    return out;
  }
}

class _CacheEntry {
  _CacheEntry(this.at, this.tracks);
  final DateTime at;
  final List<RankedTrack> tracks;
}
