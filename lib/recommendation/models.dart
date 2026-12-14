import '../data/models.dart';

/// Playback and library signals the recommender can learn from.
/// Only identifiers, timestamps, and catalog metadata are stored.
enum RecEventType {
  trackStarted,
  trackCompleted,
  trackSkipped,
  trackReplayed,
  trackLiked,
  trackUnliked,
  trackSaved,
  trackRemoved,
  artistFollowed,
  playlistCreated,
  searchPerformed,
  searchPlayed,
  recommendationShown,
  recommendationSelected,
  recommendationIgnored,
  autoplayChanged,
  notInterested,
}

class RecEvent {
  const RecEvent({
    required this.id,
    required this.type,
    required this.at,
    required this.sessionId,
    this.trackId,
    this.artistId,
    this.artist,
    this.query,
    this.positionMs,
    this.durationMs,
    this.source,
  });

  final String id;
  final RecEventType type;
  final DateTime at;
  final String sessionId;
  final String? trackId;
  final String? artistId;
  final String? artist;
  final String? query;
  final int? positionMs;
  final int? durationMs;
  final String? source;

  Map<String, dynamic> toJson() => {
    'id': id,
    'type': type.name,
    'at': at.millisecondsSinceEpoch,
    'sessionId': sessionId,
    'trackId': trackId,
    'artistId': artistId,
    'artist': artist,
    'query': query,
    'positionMs': positionMs,
    'durationMs': durationMs,
    'source': source,
  };

  factory RecEvent.fromJson(Map<String, dynamic> json) => RecEvent(
    id: json['id'] as String? ?? '',
    type: RecEventType.values.firstWhere(
      (t) => t.name == json['type'],
      orElse: () => RecEventType.trackStarted,
    ),
    at: DateTime.fromMillisecondsSinceEpoch(json['at'] as int? ?? 0),
    sessionId: json['sessionId'] as String? ?? '',
    trackId: json['trackId'] as String?,
    artistId: json['artistId'] as String?,
    artist: json['artist'] as String?,
    query: json['query'] as String?,
    positionMs: json['positionMs'] as int?,
    durationMs: json['durationMs'] as int?,
    source: json['source'] as String?,
  );
}

/// One scored candidate. [sources] keeps every generator that proposed it.
class Candidate {
  Candidate({
    required this.track,
    required this.sources,
    required this.sourceScores,
  });

  final Track track;
  final Set<String> sources;
  final Map<String, double> sourceScores;

  void add(String source, double score) {
    sources.add(source);
    final prev = sourceScores[source] ?? 0;
    if (score > prev) sourceScores[source] = score;
  }
}

class RankedTrack {
  const RankedTrack({
    required this.track,
    required this.score,
    required this.parts,
    required this.sources,
  });

  final Track track;
  final double score;
  final Map<String, double> parts;
  final Set<String> sources;
}

/// Starting rank weights. They sum to 1. Sequential compatibility is applied
/// as a separate next-song term because the catalog has no audio model.
class RankWeights {
  const RankWeights({
    this.longTerm = 0.25,
    this.session = 0.20,
    this.content = 0.15,
    this.collaborative = 0.12,
    this.search = 0.10,
    this.discovery = 0.08,
    this.freshness = 0.05,
    this.context = 0.05,
    this.sequential = 0.08,
  });

  final double longTerm;
  final double session;
  final double content;
  final double collaborative;
  final double search;
  final double discovery;
  final double freshness;
  final double context;
  final double sequential;
}

class TasteSnapshot {
  const TasteSnapshot({
    required this.longArtists,
    required this.sessionArtists,
    required this.languages,
    required this.likedIds,
    required this.recentIds,
    required this.blockedTrackIds,
    required this.blockedArtists,
    required this.hourAffinity,
    required this.searchQueries,
    required this.interactionCount,
  });

  final Map<String, double> longArtists;
  final Map<String, double> sessionArtists;
  final Map<String, double> languages;
  final Set<String> likedIds;
  final List<String> recentIds;
  final Set<String> blockedTrackIds;
  final Set<String> blockedArtists;
  final Map<int, double> hourAffinity;
  final List<String> searchQueries;
  final int interactionCount;

  bool get coldStart => interactionCount < 4 && likedIds.isEmpty;
}

class EvalReport {
  const EvalReport({
    required this.precisionAtK,
    required this.recallAtK,
    required this.ndcgAtK,
    required this.hitRateAtK,
    required this.skipRate,
    required this.completionRate,
    required this.likeRate,
    required this.saveRate,
    required this.repeatRate,
    required this.artistDiscoveryRate,
    required this.coverage,
    required this.diversity,
    required this.samples,
  });

  final double precisionAtK;
  final double recallAtK;
  final double ndcgAtK;
  final double hitRateAtK;
  final double skipRate;
  final double completionRate;
  final double likeRate;
  final double saveRate;
  final double repeatRate;
  final double artistDiscoveryRate;
  final double coverage;
  final double diversity;
  final int samples;
}
