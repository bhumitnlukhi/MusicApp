import 'dart:math' as math;

import '../data/models.dart';
import 'collaborative.dart';
import 'models.dart';
import 'similarity.dart';
import 'taste.dart';

/// Scores, then reranks for diversity. Pure functions so ranking can be
/// tested without the player or the network.
class Ranker {
  const Ranker({this.weights = const RankWeights()});

  final RankWeights weights;

  List<RankedTrack> rank({
    required List<Candidate> candidates,
    required TasteSnapshot taste,
    required List<Track> seeds,
    required CollaborativeIndex collaborative,
    required SequentialModel sequential,
    required DateTime now,
    String? previousTrackId,
    int limit = 24,
    Map<String, double> languagePrefs = const {},
    Set<String> excludeIds = const {},
    RankWeights? dynamicWeights,
    Set<String> lessLikeArtists = const {},
    bool continuousPlay = false,
    bool radio = false,
    bool isNewReleases = false,
    bool isMood = false,
  }) {
    final active =
        dynamicWeights ??
        RankWeights.forContext(
          taste: taste,
          now: now,
          continuousPlay: continuousPlay,
          radio: radio,
        );
    final seedIds = radio
        ? {for (final s in seeds) s.id}
        : {...taste.likedIds, ...taste.recentIds.take(8)};
    final recent = radio
        ? taste.recentIds.toSet()
        : taste.recentIds.take(8).toSet();
    final scored = <RankedTrack>[];
    for (final candidate in candidates) {
      final track = candidate.track;
      if (!_playable(track)) continue;
      if (excludeIds.contains(track.id)) continue;
      if (taste.blockedTrackIds.contains(track.id)) continue;
      final artist = ContentSimilarity.primaryArtist(track);
      if (taste.blockedArtists.contains(artist)) continue;
      if (radio && recent.contains(track.id)) continue;

      final parts = <String, double>{
        'longTerm': artistAffinity(taste.longArtists, track),
        'session': artistAffinity(taste.sessionArtists, track),
        'vector': taste.tasteVectorMatch(track),
        'content': ContentSimilarity.against(track, seeds),
        'collaborative': collaborative.score(track.id, seedIds),
        'search': radio ? 0.0 : _searchScore(track, taste.searchQueries),
        'discovery': _discovery(track, taste),
        'freshness': _freshness(track, now),
        'context': _context(track, taste, now),
        'sequential': radio
            ? 0.0
            : sequential.probability(previousTrackId, track.id),
        'relevance': _relevance(candidate),
        'language': languageFit(track, languagePrefs),
      };

      var score =
          active.longTerm * parts['longTerm']! +
          active.session * parts['session']! +
          0.10 * parts['vector']! +
          active.content * parts['content']! +
          active.collaborative * parts['collaborative']! +
          active.search * parts['search']! +
          active.discovery * parts['discovery']! +
          (isNewReleases ? 0.45 : active.freshness) * parts['freshness']! +
          (isMood ? 0.35 : active.context) * parts['context']! +
          active.sequential * parts['sequential']! +
          active.relevance * parts['relevance']! +
          active.language * parts['language']!;

      if (isNewReleases) {
        final year = int.tryParse(track.year ?? '');
        if (year != null && year >= now.year) {
          score *= 2.2;
        } else if (year != null && year >= now.year - 1) {
          score *= 1.6;
        } else if (year != null && year < now.year - 2) {
          score *= 0.15;
        }
      }

      if (isMood) {
        if (parts['context']! > 0.4) {
          score *= 1.8;
        }
        if (track.inferredMood.isNotEmpty) {
          score *= 1.4;
        }
      }

      // A song in a language the listener does not use is a poor next song
      // however similar it looks. It stays possible, just well behind.
      if (languagePrefs.isNotEmpty) {
        final lang = track.language?.toLowerCase() ?? '';
        if (lang.isNotEmpty && !languagePrefs.containsKey(lang)) score *= 0.3;
      }

      // "Less like this" soft-penalizes the same neighborhood of artists.
      if (lessLikeArtists.contains(artist)) score *= 0.35;

      // For You only soft-penalizes recent plays. Radio already dropped them.
      if (!radio && recent.contains(track.id)) score *= 0.15;
      if (!radio && taste.likedIds.contains(track.id)) score *= 1.05;

      // Radio must not reward another release of the seed (or of a seed
      // already in the pool). Title overlap that high is a cover, not a next song.
      if (radio && seeds.isNotEmpty) {
        final seed = seeds.first;
        if (nearDuplicateTitle(seed, track) || sameWork(seed, track)) {
          score *= 0.02;
        }
      }

      scored.add(
        RankedTrack(
          track: track,
          score: score,
          parts: parts,
          sources: candidate.sources,
        ),
      );
    }
    scored.sort((a, b) => b.score.compareTo(a.score));
    return diversify(scored, limit: limit);
  }

  /// Caps one artist, drops duplicate recordings, and keeps a discovery slot.
  List<RankedTrack> diversify(List<RankedTrack> ranked, {int limit = 24}) {
    final picked = <RankedTrack>[];
    final artistCount = <String, int>{};
    for (final item in ranked) {
      if (picked.length >= limit) break;
      if (picked.any(
        (p) =>
            sameWork(p.track, item.track) ||
            nearDuplicateTitle(p.track, item.track),
      )) {
        continue;
      }
      final artist = ContentSimilarity.primaryArtist(item.track);
      final used = artistCount[artist] ?? 0;
      // Favourite artists may appear twice, not dominate the list.
      if (used >= 2) continue;
      picked.add(item);
      artistCount[artist] = used + 1;
    }
    return picked;
  }

  /// Best score any generator gave this song. Station and "more like this"
  /// scores come from the catalog's own ranking; text search is flat.
  static double _relevance(Candidate candidate) {
    var best = 0.0;
    for (final v in candidate.sourceScores.values) {
      if (v > best) best = v;
    }
    return best.clamp(0.0, 1.0);
  }

  /// 1 for the listener's first language, less for later ones, 0 for a
  /// language they do not use, neutral when either side is unknown.
  static double languageFit(Track track, Map<String, double> prefs) {
    if (prefs.isEmpty) return 0.5;
    final lang = track.language?.toLowerCase() ?? '';
    if (lang.isEmpty) return 0.5;
    return prefs[lang] ?? 0.0;
  }

  static bool _playable(Track track) =>
      track.id.isNotEmpty && track.streamUrl.isNotEmpty;

  static double _searchScore(Track track, List<String> queries) {
    if (queries.isEmpty) return 0;
    final hay = '${track.title} ${track.artist} ${track.album}'.toLowerCase();
    var hits = 0;
    for (final q in queries) {
      if (q.isNotEmpty && hay.contains(q.toLowerCase())) hits++;
    }
    return (hits / queries.length).clamp(0.0, 1.0);
  }

  static double _discovery(Track track, TasteSnapshot taste) {
    final artist = ContentSimilarity.primaryArtist(track);
    final known = (taste.longArtists[artist] ?? 0) > 0.4;
    final plays = track.playCount;
    // Unknown popularity is not treated as "emerging".
    final modest = plays == null ? 0.35 : (1 / (1 + math.log(plays + 1) / 8));
    if (known) return modest * 0.25;
    return (0.55 + 0.45 * modest).clamp(0.0, 1.0);
  }

  static double _freshness(Track track, DateTime now) {
    final year = int.tryParse(track.year ?? '');
    if (year == null) return 0.25;
    final age = (now.year - year).clamp(0, 40);
    if (age == 0) return 1.0;
    if (age == 1) return 0.85;
    if (age == 2) return 0.60;
    return (1 - age / 40).clamp(0.0, 0.35);
  }

  static double _context(Track track, TasteSnapshot taste, DateTime now) {
    var score = 0.0;
    var parts = 0;
    final lang = track.language?.toLowerCase();
    if (lang != null && lang.isNotEmpty && taste.languages.isNotEmpty) {
      var max = 0.0;
      for (final v in taste.languages.values) {
        if (v > max) max = v;
      }
      score += max <= 0 ? 0 : ((taste.languages[lang] ?? 0) / max);
      parts++;
    }
    if (taste.hourAffinity.isNotEmpty) {
      final here = taste.hourAffinity[now.hour] ?? 0;
      var max = 0.0;
      for (final v in taste.hourAffinity.values) {
        if (v > max) max = v;
      }
      score += max <= 0 ? 0 : here / max;
      parts++;
    }

    // Time-of-day mood alignment:
    final hour = now.hour;
    final mood = track.inferredMood;
    if (hour >= 5 && hour < 12) {
      // Morning: boost energetic, happy, workout, focus
      if (mood == 'happy' || mood == 'workout' || mood == 'focus') {
        score += 0.8;
        parts++;
      }
    } else if (hour >= 22 || hour < 5) {
      // Late night: boost chill, romantic, sleep, relaxed
      if (mood == 'chill' || mood == 'romantic' || mood == 'sleep') {
        score += 0.8;
        parts++;
      }
    }

    if (parts == 0) return 0;
    return (score / parts).clamp(0.0, 1.0);
  }
}

/// Offline metrics from impressions and the feedback that followed.
EvalReport evaluate({
  required List<RecEvent> events,
  required List<String> recommendedIds,
  required Set<String> relevantIds,
  required List<Track> recommendedTracks,
  int k = 10,
}) {
  final top = recommendedIds.take(k).toList();
  final hits = top.where(relevantIds.contains).length;
  final precision = top.isEmpty ? 0.0 : hits / top.length;
  final recall = relevantIds.isEmpty ? 0.0 : hits / relevantIds.length;
  var dcg = 0.0;
  for (var i = 0; i < top.length; i++) {
    if (relevantIds.contains(top[i])) {
      dcg += 1 / (math.log(i + 2) / math.ln2);
    }
  }
  var idcg = 0.0;
  final ideal = math.min(k, relevantIds.length);
  for (var i = 0; i < ideal; i++) {
    idcg += 1 / (math.log(i + 2) / math.ln2);
  }
  final ndcg = idcg == 0 ? 0.0 : dcg / idcg;

  int count(RecEventType type) => events.where((e) => e.type == type).length;
  final started = count(RecEventType.trackStarted);
  final artists = <String>{};
  final langs = <String>{};
  for (final t in recommendedTracks) {
    artists.add(ContentSimilarity.primaryArtist(t));
    if ((t.language ?? '').isNotEmpty) langs.add(t.language!.toLowerCase());
  }
  final knownArtists = events
      .where((e) => e.type == RecEventType.trackCompleted)
      .map((e) => (e.artist ?? '').split(',').first.trim().toLowerCase())
      .where((a) => a.isNotEmpty)
      .toSet();
  final discovered = artists.where((a) => !knownArtists.contains(a)).length;

  return EvalReport(
    precisionAtK: precision,
    recallAtK: recall,
    ndcgAtK: ndcg,
    hitRateAtK: hits > 0 ? 1 : 0,
    skipRate: started == 0 ? 0 : count(RecEventType.trackSkipped) / started,
    completionRate: started == 0
        ? 0
        : count(RecEventType.trackCompleted) / started,
    likeRate: started == 0 ? 0 : count(RecEventType.trackLiked) / started,
    saveRate: started == 0 ? 0 : count(RecEventType.trackSaved) / started,
    repeatRate: started == 0 ? 0 : count(RecEventType.trackReplayed) / started,
    artistDiscoveryRate: artists.isEmpty ? 0 : discovered / artists.length,
    coverage: recommendedIds.toSet().length.toDouble(),
    diversity: recommendedTracks.isEmpty
        ? 0
        : artists.length / recommendedTracks.length,
    samples: events.length,
  );
}
