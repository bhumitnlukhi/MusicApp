import 'dart:math' as math;

import '../data/lyrics_repository.dart';
import '../data/models.dart';
import '../data/music_repository.dart';
import '../recommendation/similarity.dart';
import 'canonical_ranker.dart';
import 'query_intent.dart';

class LyricResolutionResult {
  const LyricResolutionResult({
    required this.track,
    required this.hit,
    required this.confidence,
    this.otherVersions = const [],
  });

  final Track? track;
  final LyricSearchHit? hit;
  final double confidence;
  final List<Track> otherVersions;
}

/// Resolves a lyric query or LRCLIB hit to the canonical catalog recording.
class LyricResolver {
  LyricResolver._();

  /// Re-ranks LRCLIB search hits by snippet relevance, synced bonus, and duration.
  static List<LyricSearchHit> rankLyricHits(
    List<LyricSearchHit> hits,
    String query,
  ) {
    if (hits.isEmpty) return const [];
    final qLower = query.toLowerCase().trim();
    final qTokens = ContentSimilarity.tokens(qLower);

    final scored = <(LyricSearchHit hit, double score)>[];
    for (final hit in hits) {
      var score = 0.0;
      final snippetLower = hit.snippet.toLowerCase();

      if (snippetLower.contains(qLower)) {
        score += 0.5;
      } else {
        final snipTokens = ContentSimilarity.tokens(snippetLower);
        if (snipTokens.isNotEmpty && qTokens.isNotEmpty) {
          final inter = snipTokens.intersection(qTokens).length;
          final union = snipTokens.union(qTokens).length;
          score += 0.4 * (union == 0 ? 0 : inter / union);
        }
      }

      if (hit.hasSynced) score += 0.2;
      if (hit.duration > Duration.zero) score += 0.1;

      final titleLower = hit.title.toLowerCase();
      if (titleLower.contains('karaoke') ||
          titleLower.contains('instrumental') ||
          titleLower.contains('cover')) {
        score -= 0.3;
      }

      scored.add((hit, score));
    }

    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return scored.map((e) => e.$1).toList();
  }

  /// Resolves a lyric search or LRCLIB hit to the canonical catalog recording.
  static Future<LyricResolutionResult> resolve({
    required String query,
    required MusicRepository musicRepo,
    required LyricsRepository lyricsRepo,
    LyricSearchHit? initialHit,
    List<String>? listenerLanguages,
  }) async {
    final intent = QueryIntent.classify(
      query,
      listenerLanguages: listenerLanguages,
    );

    // 1. Fetch & re-rank LRCLIB hits
    List<LyricSearchHit> hits = const [];
    if (initialHit != null) {
      hits = [initialHit];
    } else {
      try {
        final rawHits = await lyricsRepo.search(query, limit: 10);
        hits = rankLyricHits(rawHits, query);
      } catch (_) {
        // The catalog can still match the words by itself, below.
      }
    }

    final topHits = hits.take(3).toList();
    final candidateTracks = <Track>[];
    final seenIds = <String>{};

    // 2. Query catalog in parallel for top lyric hits
    if (topHits.isNotEmpty) {
      final catalogFutures = <Future<List<Track>>>[];
      for (final h in topHits) {
        final cleanTitle = CanonicalRanker.cleanTrackTitle(h.title);
        final primaryArtist = h.artist.split(',').first.trim();
        for (final text in ['$cleanTitle $primaryArtist', cleanTitle]) {
          // One failed lookup must not sink the others.
          catalogFutures.add(
            musicRepo
                .searchTracks(text, limit: 6)
                .then((t) => t, onError: (Object _) => const <Track>[]),
          );
        }
      }
      final results = await catalogFutures.wait;
      for (final list in results) {
        for (final t in list) {
          if (seenIds.add(t.id)) candidateTracks.add(t);
        }
      }
    }

    // 3. Fallback: query catalog directly using query text if candidates are sparse
    if (candidateTracks.isEmpty) {
      final fallbackList = await musicRepo.searchTracks(query, limit: 15);
      for (final t in fallbackList) {
        if (seenIds.add(t.id)) candidateTracks.add(t);
      }
    }

    if (candidateTracks.isEmpty) {
      return LyricResolutionResult(
        track: null,
        hit: topHits.isNotEmpty ? topHits.first : null,
        confidence: 0.0,
      );
    }

    // Calculate max log popularity
    double maxLogPop = 0.0;
    for (final t in candidateTracks) {
      final p = t.playCount ?? 0;
      if (p > 0) {
        final logP = math.log(1 + p);
        if (logP > maxLogPop) maxLogPop = logP;
      }
    }
    if (maxLogPop == 0.0) maxLogPop = 1.0;

    // 4. Score candidate tracks against lyric context + CanonicalRanker
    final bestHit = topHits.isNotEmpty ? topHits.first : null;
    final scoredTracks = <(Track track, double score)>[];

    for (final track in candidateTracks) {
      var score = CanonicalRanker.scoreTrack(
        track: track,
        intent: intent,
        listenerLanguages: listenerLanguages,
        maxLogPopularity: maxLogPop,
      );

      if (bestHit != null) {
        // Duration proximity bonus
        if (track.duration > Duration.zero && bestHit.duration > Duration.zero) {
          final diff = (track.duration.inSeconds - bestHit.duration.inSeconds).abs();
          if (diff <= 8) {
            score += 0.15;
          } else if (diff <= 20) {
            score += 0.08;
          }
        }

        // Artist match bonus
        final trackArtistLower = track.artist.toLowerCase();
        final hitArtistLower = bestHit.artist.toLowerCase();
        final hitArtistPrimary = hitArtistLower.split(',').first.trim();

        if (trackArtistLower.contains(hitArtistPrimary) ||
            hitArtistLower.contains(trackArtistLower.split(',').first.trim())) {
          score += 0.15;
        }

        // Title workKey match
        final tWork = workTokens(track).join(' ');
        final hWork = workTokens(
          Track(
            id: 'temp',
            title: bestHit.title,
            artist: bestHit.artist,
            album: '',
            albumId: '',
            imageUrl: '',
            streamUrl: '',
            duration: Duration.zero,
          ),
        ).join(' ');
        if (tWork.isNotEmpty && tWork == hWork) {
          score += 0.15;
        }
      }

      scoredTracks.add((track, score));
    }

    scoredTracks.sort((a, b) => b.$2.compareTo(a.$2));

    // Collapse alternate versions
    final canonicalGroups = <Track, List<Track>>{};
    for (final (track, _) in scoredTracks) {
      Track? existingCanonical;
      for (final canonical in canonicalGroups.keys) {
        if (CanonicalRanker.isVersionOf(canonical, track)) {
          existingCanonical = canonical;
          break;
        }
      }
      if (existingCanonical != null) {
        canonicalGroups[existingCanonical]!.add(track);
      } else {
        canonicalGroups[track] = <Track>[];
      }
    }

    final topTrack = canonicalGroups.keys.first;
    final others = canonicalGroups[topTrack] ?? const [];
    final confidence = scoredTracks.first.$2.clamp(0.0, 1.0);

    return LyricResolutionResult(
      track: topTrack.copyWith(otherVersions: others),
      hit: bestHit,
      confidence: confidence,
      otherVersions: others,
    );
  }
}
