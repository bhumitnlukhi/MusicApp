import 'dart:async';

import 'package:flutter/foundation.dart';

import '../data/catalog.dart';
import '../data/models.dart';
import '../data/music_repository.dart';
import '../state/library_controller.dart';
import 'collaborative.dart';
import 'models.dart';
import 'ranker.dart';
import 'similarity.dart';
import 'taste.dart';

/// Builds a recommendation list without touching playback.
/// Candidate fetches are cached; ranking stays in memory.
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

  final _cache = <String, _CacheEntry>{};
  static const _cacheFor = Duration(minutes: 10);
  static const candidateBudget = 120;

  void ingest(List<RecEvent> next) {
    events = next;
    collaborative.rebuild(events: events, library: library);
    sequential.rebuild(events);
  }

  TasteSnapshot snapshot() => taste.build(
    events: events,
    library: library,
    blockedTrackIds: blockedTracks,
    blockedArtists: blockedArtists,
    sessionId: sessionId,
  );

  /// [seed] biases radio modes. Null means a general For You list.
  Future<List<RankedTrack>> recommend({
    Track? seed,
    String? artistName,
    String? language,
    int limit = 24,
    bool radio = false,
  }) async {
    final profile = snapshot();
    final cacheKey = [
      personalization,
      seed?.id,
      artistName,
      language,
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

    final seeds = <Track>[
      ?seed,
      ...library.recent.take(6),
      ...library.liked.take(6),
    ];
    final queries = _queries(
      profile: profile,
      seed: seed,
      artistName: artistName,
      language: language,
    );

    final found = <String, Candidate>{};
    void consider(Track track, String source, double score) {
      if (track.id.isEmpty || track.streamUrl.isEmpty) return;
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

    for (final track in library.liked) {
      consider(track, 'library', 0.4);
    }
    for (final track in playlistNeighbors(library, {
      ?seed?.id,
      ...profile.likedIds,
    })) {
      consider(track, 'playlist', 0.5);
    }

    // Search in small batches. A failed query does not fail the request.
    for (
      var i = 0;
      i < queries.length && found.length < candidateBudget;
      i += 3
    ) {
      final batch = queries.skip(i).take(3);
      final pages = await Future.wait(
        batch.map((q) async {
          try {
            return await repository.searchTracks(q, limit: 12);
          } catch (e) {
            debugPrint('Recommendation search failed for "$q": $e');
            return const <Track>[];
          }
        }),
      );
      for (var b = 0; b < pages.length; b++) {
        final source = _sourceFor(queries[i + b], profile, seed, artistName);
        for (final track in pages[b]) {
          consider(track, source, 0.5);
        }
      }
    }

    final ranked = ranker.rank(
      candidates: found.values.toList(),
      taste: personalization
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
            ),
      seeds: seeds,
      collaborative: collaborative,
      sequential: sequential,
      now: DateTime.now(),
      previousTrackId: seed?.id ?? library.recent.firstOrNull?.id,
      limit: limit,
    );

    // Cold start and empty personalization still return catalog results.
    final result = ranked.isNotEmpty
        ? ranked
        : [
            for (final c in found.values.take(limit))
              RankedTrack(
                track: c.track,
                score: 0,
                parts: const {},
                sources: c.sources,
              ),
          ];
    _cache[cacheKey] = _CacheEntry(DateTime.now(), result);
    if (_cache.length > 24) {
      _cache.remove(_cache.keys.first);
    }
    return result;
  }

  void clearCache() => _cache.clear();

  List<String> _queries({
    required TasteSnapshot profile,
    Track? seed,
    String? artistName,
    String? language,
  }) {
    final queries = <String>[];
    void add(String? q) {
      final text = q?.trim() ?? '';
      if (text.length < 2) return;
      if (!queries.contains(text)) queries.add(text);
    }

    add(artistName);
    add(seed?.artist.split(',').first);
    add(seed?.title);
    if (personalization && !profile.coldStart) {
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
      for (final q in profile.searchQueries.take(2)) {
        add(q);
      }
    }
    add(language);
    // Cold start and fallback: catalog popularity, not invented taste.
    for (final q in Catalog.trending.queries) {
      add(q);
    }
    for (final name in Catalog.popularArtists.take(4)) {
      add(name);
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
}

class _CacheEntry {
  _CacheEntry(this.at, this.tracks);
  final DateTime at;
  final List<RankedTrack> tracks;
}
