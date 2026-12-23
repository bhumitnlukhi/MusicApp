import 'dart:math' as math;

import '../data/models.dart';
import '../recommendation/similarity.dart';
import 'query_intent.dart';

/// Scores catalog tracks and groups alternate versions under the canonical original.
class CanonicalRanker {
  CanonicalRanker._();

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
    'revisit',
    'flip',
    'dj',
  };

  /// Strips movie/soundtrack tags like `(From "Movie")` for title matching purposes.
  static String cleanTrackTitle(String title) {
    var t = title;
    t = t.replaceAll(
      RegExp(r'\((from|official|full video|audio|hd|4k)[^\)]*\)', caseSensitive: false),
      '',
    );
    t = t.replaceAll(
      RegExp(r'\[(from|official|full video|audio|hd|4k)[^\]]*\]', caseSensitive: false),
      '',
    );
    t = t.replaceAll(
      RegExp(r'-\s*(from|official|full video|audio)[^-]*$', caseSensitive: false),
      '',
    );
    return t.trim();
  }

  /// Calculates composite canonical score for a track (0.0 to 1.0).
  static double scoreTrack({
    required Track track,
    required QueryIntent intent,
    List<String>? listenerLanguages,
    double maxLogPopularity = 1.0,
  }) {
    final titleMatch = _scoreTitleMatch(track, intent);
    final artistMatch = _scoreArtistMatch(track, intent);
    final popularity = _scorePopularity(track, maxLogPopularity);
    final originality = _scoreOriginality(track, intent);
    final languageFit = _scoreLanguageFit(track, intent, listenerLanguages);
    final durationFit = _scoreDurationFit(track);
    final albumPresence = _scoreAlbumPresence(track);
    final freshness = _scoreFreshness(track, intent);

    final score = 0.28 * titleMatch +
        0.18 * artistMatch +
        0.16 * popularity +
        0.12 * originality +
        0.10 * languageFit +
        0.08 * durationFit +
        0.05 * albumPresence +
        0.03 * freshness;

    return score.clamp(0.0, 1.0);
  }

  /// Ranks candidates and collapses duplicate editions (`sameWork`) into `otherVersions`.
  static List<Track> rankAndCollapse(
    List<Track> candidates,
    String query, {
    List<String>? listenerLanguages,
    List<String>? knownArtists,
  }) {
    if (candidates.isEmpty) return const [];
    final intent = QueryIntent.classify(
      query,
      listenerLanguages: listenerLanguages,
      knownArtists: knownArtists,
    );

    // Calculate max log popularity for normalization
    double maxLogPop = 0.0;
    for (final t in candidates) {
      final p = t.playCount ?? 0;
      if (p > 0) {
        final logP = math.log(1 + p);
        if (logP > maxLogPop) maxLogPop = logP;
      }
    }
    if (maxLogPop == 0.0) maxLogPop = 1.0;

    // Score all candidates
    final scoredList = <(Track track, double score)>[];
    for (final track in candidates) {
      final s = scoreTrack(
        track: track,
        intent: intent,
        listenerLanguages: listenerLanguages,
        maxLogPopularity: maxLogPop,
      );
      scoredList.add((track, s));
    }

    // Sort by score descending
    scoredList.sort((a, b) => b.$2.compareTo(a.$2));

    // Collapse works using sameWork
    final canonicalGroups = <Track, List<Track>>{};
    for (final (track, _) in scoredList) {
      Track? existingCanonical;
      for (final canonical in canonicalGroups.keys) {
        if (sameWork(canonical, track)) {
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

    // Attach otherVersions to the top canonical track of each group
    final result = <Track>[];
    for (final entry in canonicalGroups.entries) {
      final canonical = entry.key;
      final others = entry.value;
      result.add(canonical.copyWith(otherVersions: others));
    }

    return result;
  }

  static double _scoreTitleMatch(Track track, QueryIntent intent) {
    final rawTitleLower = track.title.toLowerCase();
    final cleanTitleLower = cleanTrackTitle(track.title).toLowerCase();
    final queryLower = intent.cleanedQuery;

    if (rawTitleLower == queryLower || cleanTitleLower == queryLower) {
      return 1.0;
    }
    if (rawTitleLower.startsWith(queryLower) ||
        cleanTitleLower.startsWith(queryLower)) {
      return 0.88;
    }

    final tTokens = workTokens(track).toSet();
    final qTokens = intent.tokens;
    if (tTokens.isNotEmpty && qTokens.isNotEmpty) {
      final inter = tTokens.intersection(qTokens).length;
      final union = tTokens.union(qTokens).length;
      if (union > 0) {
        final jaccard = inter / union;
        if (jaccard >= 0.8) return 0.85;
        if (jaccard > 0) return 0.5 * jaccard + 0.3;
      }
    }

    if (rawTitleLower.contains(queryLower) ||
        cleanTitleLower.contains(queryLower)) {
      return 0.6;
    }
    return 0.0;
  }

  static double _scoreArtistMatch(Track track, QueryIntent intent) {
    final artistLower = track.artist.toLowerCase();
    final artistTokens = ContentSimilarity.tokens(artistLower);
    final queryTokens = intent.tokens;

    if (queryTokens.isEmpty) return 0.5;

    final inter = artistTokens.intersection(queryTokens).length;
    if (inter > 0) return 1.0;

    // Boost tracks with rich artist credits (multiple singers/composers) vs stray single artist uploads
    if (track.artist.contains(',') || track.artist.contains('&')) {
      return 0.6;
    }

    return 0.3;
  }

  static double _scorePopularity(Track track, double maxLogPop) {
    final p = track.playCount ?? 0;
    if (p <= 0) return 0.05;
    final logP = math.log(1 + p);
    return (logP / maxLogPop).clamp(0.0, 1.0);
  }

  static double _scoreOriginality(Track track, QueryIntent intent) {
    final titleLower = track.title.toLowerCase();
    final queryLower = intent.cleanedQuery;

    for (final ed in _editionKeywords) {
      if (titleLower.contains(ed)) {
        // If user explicitly asked for this edition, do not penalize!
        if (queryLower.contains(ed)) {
          return 1.0;
        }
        return 0.15; // Heavy edition penalty
      }
    }
    return 1.0;
  }

  static double _scoreLanguageFit(
    Track track,
    QueryIntent intent,
    List<String>? listenerLanguages,
  ) {
    final trackLang = track.language?.toLowerCase();
    final targetLang = intent.targetLanguage?.toLowerCase();

    if (targetLang != null && trackLang != null) {
      return trackLang == targetLang ? 1.0 : 0.1;
    }

    if (listenerLanguages != null && listenerLanguages.isNotEmpty) {
      if (trackLang == null || trackLang.isEmpty) return 0.4;
      final userLangs = listenerLanguages.map((l) => l.toLowerCase()).toSet();
      if (userLangs.contains(trackLang)) return 1.0;
      return 0.2;
    }

    return 0.8;
  }

  static double _scoreDurationFit(Track track) {
    final sec = track.duration.inSeconds;
    if (sec >= 120 && sec <= 480) return 1.0;
    if (sec >= 90 && sec < 120) return 0.7;
    if (sec > 480 && sec <= 600) return 0.7;
    if (sec < 90) return 0.2;
    return 0.5;
  }

  static double _scoreAlbumPresence(Track track) {
    if (track.albumId.isNotEmpty || (track.year != null && track.year!.isNotEmpty)) {
      return 1.0;
    }
    return 0.3;
  }

  static double _scoreFreshness(Track track, QueryIntent intent) {
    if (intent.type != QueryIntentType.latest) return 0.5;
    final y = int.tryParse(track.year ?? '');
    if (y == null) return 0.3;
    if (y >= 2025) return 1.0;
    if (y == 2024) return 0.8;
    if (y >= 2020) return 0.5;
    return 0.2;
  }
}
