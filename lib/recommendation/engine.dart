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
  final collaborative = CollaborativeIndex();
  final sequential = SequentialModel();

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

  final _cache = <String, _CacheEntry>{};
  final _selectionCache = <String, _CacheEntry>{};
  HomeFeed? _feed;
  String _feedKey = '';
  static const _cacheFor = Duration(minutes: 10);
  static const _feedFor = Duration(minutes: 10);
  static const _callTimeout = Duration(seconds: 7);
  static const candidateBudget = 120;

  void ingest(List<RecEvent> next) {
    events = next;
    _rememberLibraryTracks();
    // Always rebuild from the full event log + library. Persisted
    // co-occurrence is a snapshot for durability / future incremental work,
    // not merged here (that would double-count on every ingest).
    collaborative.rebuild(events: events, library: library);
    sequential.rebuild(events);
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

  /// Catalog home content, cached so the home screen and For You share one
  /// request. [force] skips the cache (pull to refresh, new app open).
  Future<HomeFeed> homeFeed(List<String> langs, {bool force = false}) async {
    final key = langs.join(',');
    final cached = _feed;
    if (!force &&
        cached != null &&
        _feedKey == key &&
        DateTime.now().difference(cached.fetchedAt) < _feedFor) {
      return cached;
    }
    final fresh = await repository.homeFeed(langs);
    _feed = fresh;
    _feedKey = key;
    return fresh;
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
    final langs = <String>[
      ?language?.toLowerCase(),
      for (final l in languages())
        if (l != language?.toLowerCase()) l,
    ];
    final prefs = languagePrefs(langs, seed: seed, radio: radio);
    final exclude = _excluded(seed: seed, radio: radio);

    final cacheKey = [
      personalization,
      seed?.id,
      artistName,
      langs.join(','),
      limit,
      radio,
      profile.interactionCount,
      profile.recentIds.take(3).join(','),
      sessionId,
    ].join('|');
    final cached = _cache[cacheKey];
    if (cached != null && DateTime.now().difference(cached.at) < _cacheFor) {
      return cached.tracks;
    }

    // Radio follows the song that is playing. History and likes stay out of
    // that list so a bhajan from earlier cannot steer a romantic queue.
    final seeds = <Track>[
      ?seed,
      if (!(radio && seed != null)) ...library.recent.take(6),
      if (!(radio && seed != null)) ...library.liked.take(6),
    ];

    final found = <String, Candidate>{};
    void consider(Track track, String source, double score) {
      if (track.id.isEmpty || track.streamUrl.isEmpty) return;
      if (seed != null &&
          (sameWork(seed, track) || nearDuplicateTitle(seed, track))) {
        return;
      }
      if (radio && seed != null && songKindsConflict(seed, track)) return;
      // Originality filter: unless seed itself is an edition/lofi, drop edition candidates in radio
      if (radio && seed != null && !_hasEditionKeyword(seed.title) && _hasEditionKeyword(track.title)) {
        return;
      }
      // Next-up is new songs. Anything already in listening history stays out.
      if (radio && _isRecentHistory(track)) return;
      if (found.values.any(
        (c) => sameWork(c.track, track) || nearDuplicateTitle(c.track, track),
      )) {
        return;
      }
      final existing = found[track.id];
      if (existing == null) {
        found[track.id] = Candidate(
          track: track,
          sources: {source},
          sourceScores: {source: score},
        );
      } else {
        existing.add(source, score);
      }
    }

    // The catalog's order is its own relevance ranking: keep it as a score.
    void considerAll(
      List<Track> tracks,
      String source,
      double top,
      double low,
    ) {
      for (var i = 0; i < tracks.length; i++) {
        final t = tracks.length <= 1 ? 0.0 : i / (tracks.length - 1);
        consider(tracks[i], source, top - (top - low) * t);
      }
    }

    // Liked songs and playlists are taste for For You. On radio they are
    // history, and a liked bhajan would otherwise sit in a romantic queue.
    if (!(radio && seed != null)) {
      for (final track in library.liked) {
        consider(track, 'library', 0.4);
      }
      for (final track in playlistNeighbors(library, {
        ?seed?.id,
        ...profile.likedIds,
      })) {
        consider(track, 'playlist', 0.5);
      }
    }

    // Stage 2: local co-listening neighbors as candidates.
    _coOccurrenceCandidates(
      seed: seed,
      profile: profile,
      consider: consider,
      history: !(radio && seed != null),
    );

    if (seed != null) {
      await _seedCandidates(seed, artistName, considerAll);
    } else {
      await _tasteCandidates(profile, langs, considerAll);
    }

    // Plain search is the fallback when the catalog endpoints gave too few.
    if (found.length < 14) {
      final queries = _queries(
        profile: profile,
        seed: seed,
        artistName: artistName,
        languages: langs,
      );
      for (
        var i = 0;
        i < queries.length && found.length < candidateBudget;
        i += 3
      ) {
        final batch = queries.skip(i).take(3).toList();
        final pages = await Future.wait(
          batch.map((q) => _safe(() => repository.searchTracks(q, limit: 12))),
        );
        for (var b = 0; b < pages.length; b++) {
          final source = _sourceFor(batch[b], profile, seed, artistName);
          for (final track in pages[b]) {
            consider(track, source, 0.4);
          }
        }
      }
    }

    final effective = personalization
        ? profile
        : TasteSnapshot(
            longArtists: const {},
            sessionArtists: const {},
            languages: profile.languages,
            likedIds: const {},
            recentIds: profile.recentIds,
            blockedTrackIds: profile.blockedTrackIds,
            blockedArtists: profile.blockedArtists,
            hourAffinity: const {},
            searchQueries: const [],
            interactionCount: 0,
          );

    final ranked = ranker.rank(
      candidates: found.values.toList(),
      taste: effective,
      seeds: seeds,
      collaborative: collaborative,
      sequential: sequential,
      now: DateTime.now(),
      previousTrackId: seed?.id ?? library.recent.firstOrNull?.id,
      limit: limit,
      languagePrefs: prefs,
      excludeIds: exclude,
      continuousPlay: continuousPlay,
      radio: radio,
      lessLikeArtists: lessLikeArtists(),
    );
    rememberTracks([for (final r in ranked) r.track]);

    // Cold start and empty personalization still return catalog results, but
    // never something the listener blocked or just skipped.
    final result = ranked.isNotEmpty
        ? ranked
        : [
            for (final c in found.values)
              if (!exclude.contains(c.track.id) &&
                  !blockedTracks.contains(c.track.id) &&
                  !(radio && _isRecentHistory(c.track)) &&
                  (seed == null ||
                      (!sameWork(seed, c.track) &&
                          !nearDuplicateTitle(seed, c.track) &&
                          !(radio && songKindsConflict(seed, c.track)))))
                RankedTrack(
                  track: c.track,
                  score: 0,
                  parts: const {},
                  sources: c.sources,
                ),
          ].take(limit).toList();
    _cache[cacheKey] = _CacheEntry(DateTime.now(), result);
    if (_cache.length > 24) {
      _cache.remove(_cache.keys.first);
    }
    return result;
  }

  void clearCache() {
    _cache.clear();
    _selectionCache.clear();
    _feed = null;
  }

  /// Generative on-device mixes ranked through the same pipeline.
  /// One ranked pool keeps Home refresh to a single candidate pass.
  Future<List<({String id, String title, List<Track> tracks})>> dynamicMixes({
    int limit = 14,
  }) async {
    final profile = snapshot();
    final langs = languages();
    final primary = langs.firstOrNull ?? 'hindi';
    final primaryLabel = primary.isEmpty
        ? 'Hits'
        : '${primary[0].toUpperCase()}${primary.substring(1)}';
    final label = profile.coldStart
        ? 'Daily Mix 1'
        : 'Daily Mix: $primaryLabel';

    final pool = await recommend(limit: math.max(limit * 2, 24));
    final daily = pool.take(limit).toList();
    final focus = [
      for (final r in pool)
        if ((r.track.language ?? '').toLowerCase() == primary) r,
    ].take(limit).toList();
    final deep = ranker.diversify([
      for (final r in pool)
        if ((r.parts['discovery'] ?? 0) >= 0.45) r,
    ], limit: limit);

    List<Track> tracksOf(List<RankedTrack> ranked) => [
      for (final r in ranked) r.track,
    ];

    return [
      (id: 'daily_mix', title: label, tracks: tracksOf(daily)),
      (
        id: 'language_focus',
        title: 'Language Focus · $primaryLabel',
        tracks: tracksOf(focus.length >= 4 ? focus : daily),
      ),
      (
        id: 'deep_cuts',
        title: 'Deep Cuts',
        tracks: tracksOf(
          deep.length >= 4 ? deep : pool.reversed.take(limit).toList(),
        ),
      ),
    ].where((m) => m.tracks.length >= 4).toList();
  }

  /// Returns ranked recommendation candidate tracks specifically tuned for a
  /// given tab filter or sub-vibe selection (e.g. 'For You', 'Chill', 'Focus',
  /// 'Workout', 'Romance', 'Party', 'New Releases', 'Charts').
  Future<List<RankedTrack>> recommendForSelection(
    String selection, {
    String? language,
    int limit = 24,
  }) async {
    final sel = selection.trim().toLowerCase();
    if (sel == 'for you' || sel == 'all' || sel == 'overview') {
      return recommend(language: language, limit: limit);
    }

    final cacheKey = '${sel}_${language ?? "all"}_$limit';
    final cached = _selectionCache[cacheKey];
    if (cached != null && DateTime.now().difference(cached.at) < _cacheFor) {
      return cached.tracks;
    }

    final langs = <String>[
      if (language != null && language.isNotEmpty) language.toLowerCase(),
      for (final l in languages())
        if (l != language?.toLowerCase()) l,
    ];
    final primaryLang = langs.firstOrNull ?? 'hindi';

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
        for (final l in langs.skip(1).take(2)) ...[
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
        for (final l in langs.skip(1).take(2)) ...[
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
        for (final l in langs.skip(1).take(2)) ...[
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
        for (final l in langs.skip(1).take(2)) ...[
          'latest $l songs $curYear',
          'new releases $curYear $l',
        ],
        'top new releases 2025',
        'fresh hits 2025',
      ];
    } else if (isCharts) {
      final curYear = DateTime.now().year;
      queries = [
        'spotify top 50 global $curYear',
        'billboard hot 100 $curYear',
        'top 50 $primaryLang hits $curYear',
        '$primaryLang top charts $curYear',
        'viral hits $curYear global',
        for (final l in langs.skip(1).take(2)) ...[
          'top 50 $l hits $curYear',
          'spotify top 50 $l',
        ],
      ];
    } else {
      queries = ['$primaryLang $selection', selection];
    }

    final profile = snapshot();
    final found = <String, Candidate>{};

    void consider(Track track, String source, double score) {
      if (track.id.isEmpty || track.streamUrl.isEmpty) return;
      if (found.values.any((c) => sameWork(c.track, track) || nearDuplicateTitle(c.track, track))) {
        return;
      }
      final existing = found[track.id];
      if (existing == null) {
        found[track.id] = Candidate(
          track: track,
          sources: {source},
          sourceScores: {source: score},
        );
      } else {
        existing.add(source, score);
      }
    }

    if (isNewReleases) {
      try {
        final feed = await homeFeed(langs);
        for (final track in feed.tracks) {
          consider(track, 'new_release', 0.85);
        }
      } catch (_) {}
    } else if (isCharts) {
      try {
        final feed = await homeFeed(langs);
        for (final track in feed.tracks) {
          consider(track, 'chart', 0.88);
        }
        final playlistDetails = await Future.wait(
          feed.charts.take(5).map((p) async {
            try {
              return await repository.catalogPlaylist(p.id, languages: langs);
            } catch (_) {
              return null;
            }
          }),
        );
        for (final details in playlistDetails) {
          if (details == null) continue;
          for (final track in details.tracks) {
            consider(track, 'chart', 0.95);
          }
        }
      } catch (_) {}
    }

    final pages = await Future.wait(
      queries.map((q) => _safe(() => repository.searchTracks(q, limit: 14))),
    );
    for (var i = 0; i < pages.length; i++) {
      for (final track in pages[i]) {
        consider(track, isNewReleases ? 'new_release' : sel, 0.5 + (0.5 * (1.0 - i / pages.length)));
      }
    }

    for (final track in library.liked) {
      final mood = track.inferredMood.toLowerCase();
      if (mood.contains(sel) || (sel.contains('chill') && (mood == 'chill' || mood == 'sleep'))) {
        consider(track, 'library', 0.6);
      }
    }

    final seeds = library.recent.take(6).toList();
    final ranked = ranker.rank(
      candidates: found.values.toList(),
      taste: profile,
      seeds: seeds,
      collaborative: collaborative,
      sequential: sequential,
      now: DateTime.now(),
      limit: limit,
      languagePrefs: languagePrefs(langs),
      excludeIds: blockedTracks,
      lessLikeArtists: lessLikeArtists(),
      isNewReleases: isNewReleases,
      isMood: isMood,
    );

    List<RankedTrack> result = ranked;
    if (isCharts) {
      final withRanks = <RankedTrack>[];
      for (var i = 0; i < ranked.length; i++) {
        final r = ranked[i];
        withRanks.add(
          RankedTrack(
            track: r.track,
            score: r.score,
            parts: r.parts,
            sources: r.sources,
            chartRank: i + 1,
          ),
        );
      }
      result = withRanks;
    }

    _selectionCache[cacheKey] = _CacheEntry(DateTime.now(), result);
    if (_selectionCache.length > 20) {
      _selectionCache.remove(_selectionCache.keys.first);
    }

    rememberTracks([for (final r in result) r.track]);
    return result;
  }

  /// Generates dynamic playlists and mixes for the chosen tab or vibe selection.
  Future<List<({String id, String title, List<Track> tracks})>> dynamicMixesForSelection(
    String selection, {
    String? language,
    int limit = 12,
  }) async {
    final sel = selection.trim().toLowerCase();
    if (sel == 'for you' || sel == 'all' || sel == 'overview') {
      return dynamicMixes(limit: limit);
    }

    final pool = await recommendForSelection(selection, language: language, limit: limit * 2);
    if (pool.isEmpty) return dynamicMixes(limit: limit);

    if (sel == 'mood') {
      final chill = pool.where((r) => r.track.inferredMood == 'chill' || r.track.inferredMood == 'sleep').map((r) => r.track).toList();
      final romantic = pool.where((r) => r.track.inferredMood == 'romantic').map((r) => r.track).toList();
      final happy = pool.where((r) => r.track.inferredMood == 'happy' || r.track.inferredMood == 'workout').map((r) => r.track).toList();
      final focus = pool.where((r) => r.track.inferredMood == 'focus').map((r) => r.track).toList();

      final result = <({String id, String title, List<Track> tracks})>[];
      if (chill.length >= 3) {
        result.add((id: 'mix_mood_chill', title: 'Chill & Relax', tracks: chill.take(limit).toList()));
      }
      if (romantic.length >= 3) {
        result.add((id: 'mix_mood_romantic', title: 'Romantic Melodies', tracks: romantic.take(limit).toList()));
      }
      if (happy.length >= 3) {
        result.add((id: 'mix_mood_happy', title: 'Feel Good & Energy', tracks: happy.take(limit).toList()));
      }
      if (focus.length >= 3) {
        result.add((id: 'mix_mood_focus', title: 'Lo-Fi Focus', tracks: focus.take(limit).toList()));
      }
      if (result.isNotEmpty) return result;
    }

    final half = (pool.length / 2).floor();
    final mainMix = pool.take(half).map((r) => r.track).toList();
    final altMix = pool.skip(half).take(half).map((r) => r.track).toList();

    final titlePrefix = selection.isEmpty
        ? 'Curated'
        : '${selection[0].toUpperCase()}${selection.substring(1)}';

    final result = <({String id, String title, List<Track> tracks})>[];
    if (mainMix.length >= 3) {
      result.add((
        id: 'mix_${sel}_1',
        title: '$titlePrefix Essentials',
        tracks: mainMix,
      ));
    }
    if (altMix.length >= 3) {
      result.add((
        id: 'mix_${sel}_2',
        title: '$titlePrefix Radio & Deep Cuts',
        tracks: altMix,
      ));
    }
    return result;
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

  Future<void> _seedCandidates(
    Track seed,
    String? artistName,
    void Function(List<Track>, String, double, double) add,
  ) async {
    final seedLanguage = seed.language?.toLowerCase();
    final artist = artistName ?? _displayArtist(seed);
    // Radio is only the song that is playing. History companions used to
    // drag earlier listens (and their mood) into the station.

    final results = await Future.wait([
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
    add(results[0], 'station', 0.95, 0.55);
    add(results[1], 'similar', 0.9, 0.5);
    add(results[2], 'artist', 0.7, 0.45);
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
      if (!profile.coldStart) {
        final artists = profile.longArtists.entries.toList()
          ..sort((a, b) => b.value.compareTo(a.value));
        for (final e in artists.where((e) => e.value > 0).take(2)) {
          jobs.add(
            _safe(
              () => repository.artistStation(
                _titleCase(e.key),
                language: top.firstOrNull,
                limit: 10,
              ),
            ).then((t) => add(t, 'taste', 0.7, 0.4)),
          );
        }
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
      final artists = profile.sessionArtists.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      for (final e in artists.take(3)) {
        add(e.key);
      }
      final lasting = profile.longArtists.entries.toList()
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

  static const _editionKeywords = {
    'remix',
    'lofi',
    'slowed',
    'reverb',
    'karaoke',
    'instrumental',
    'cover',
    '8d',
    'female version',
    'male version',
    'unplugged',
    'reprise',
    'tribute',
    'acoustic',
    'speed',
    'slowed reverb',
    'bass boosted',
    'flip',
  };

  static bool _hasEditionKeyword(String title) {
    final lower = title.toLowerCase();
    for (final kw in _editionKeywords) {
      if (lower.contains(kw)) return true;
    }
    return false;
  }
}

class _CacheEntry {
  _CacheEntry(this.at, this.tracks);
  final DateTime at;
  final List<RankedTrack> tracks;
}
