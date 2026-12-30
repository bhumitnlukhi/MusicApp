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
  lessLikeThis,
  hideArtist,
  tasteSeed,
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
    this.language,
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

  /// Catalog language of the song, when it had one. Lets taste learn which
  /// languages are listened to without looking every track up again.
  final String? language;

  double get completionRatio {
    final pos = positionMs ?? 0;
    final dur = durationMs ?? 0;
    if (dur <= 0) return 0.0;
    return (pos / dur).clamp(0.0, 1.0);
  }

  bool get isEarlySkip => type == RecEventType.trackSkipped && completionRatio < 0.20;
  bool get isLateSkip => type == RecEventType.trackSkipped && completionRatio >= 0.50;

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
    'language': language,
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
    language: json['language'] as String?,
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
    this.chartRank,
  });

  final Track track;
  final double score;
  final Map<String, double> parts;
  final Set<String> sources;
  final int? chartRank;

  /// Calculated match percentage for display (78% to 99%).
  int get matchPercentage {
    final base = (score * 22).clamp(0.0, 20.0);
    final vector = parts['vector'] ?? 0.5;
    final val = 75 + base.toInt() + (vector * 4).toInt();
    return val.clamp(78, 99);
  }

  /// User-facing explainability reason.
  String get explainabilityTag {
    if (chartRank != null && chartRank! > 0) {
      return '#$chartRank Chart Hit';
    }
    final yearStr = track.year ?? '';
    final yearInt = int.tryParse(yearStr);
    final currentYear = DateTime.now().year;
    if (yearInt != null && yearInt >= currentYear - 1) {
      return '$yearInt Release';
    }
    final long = parts['longTerm'] ?? 0.0;
    final sess = parts['session'] ?? 0.0;
    final content = parts['content'] ?? 0.0;
    final collab = parts['collaborative'] ?? 0.0;
    final search = parts['search'] ?? 0.0;

    if (long > 0.4 || sess > 0.4) return 'Top Taste Match';
    if (content > 0.4) return 'Based on recent plays';
    if (collab > 0.3) return 'Listeners like you love this';
    if (search > 0.3) return 'Matches search history';
    if (sources.contains('new_release')) return 'New Release';
    if (sources.contains('radio')) return 'Similar Vibe';
    if (sources.contains('popular')) return 'Trending Track';
    final mood = track.inferredMood;
    if (mood.isNotEmpty) {
      return '${mood[0].toUpperCase()}${mood.substring(1)} Vibe';
    }
    return '$matchPercentage% Match';
  }
}

/// Starting rank weights. Only their ratios matter, since ranking compares
/// scores against each other. Sequential compatibility is a separate next-song
/// term because the catalog has no audio model.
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
    this.relevance = 0.22,
    this.language = 0.10,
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

  /// How strongly the catalog's own similarity/radio ranking vouched for the
  /// song (stations, "more like this"). Plain search hits score low here.
  final double relevance;

  /// Fit with the listener's languages.
  final double language;

  RankWeights copyWith({
    double? longTerm,
    double? session,
    double? content,
    double? collaborative,
    double? search,
    double? discovery,
    double? freshness,
    double? context,
    double? sequential,
    double? relevance,
    double? language,
  }) => RankWeights(
    longTerm: longTerm ?? this.longTerm,
    session: session ?? this.session,
    content: content ?? this.content,
    collaborative: collaborative ?? this.collaborative,
    search: search ?? this.search,
    discovery: discovery ?? this.discovery,
    freshness: freshness ?? this.freshness,
    context: context ?? this.context,
    sequential: sequential ?? this.sequential,
    relevance: relevance ?? this.relevance,
    language: language ?? this.language,
  );

  /// Context-aware weight scaling for continuous play, weekends, and cold start.
  static RankWeights forContext({
    required TasteSnapshot taste,
    required DateTime now,
    bool continuousPlay = false,
    bool radio = false,
  }) {
    var w = radio
        ? const RankWeights(
            relevance: 0.45,
            language: 0.12,
            longTerm: 0.18,
            session: 0.16,
            discovery: 0.04,
          )
        : const RankWeights();
    if (continuousPlay) {
      w = w.copyWith(session: w.session + 0.08, longTerm: w.longTerm - 0.04);
    }
    if (now.weekday == DateTime.saturday || now.weekday == DateTime.sunday) {
      w = w.copyWith(freshness: w.freshness + 0.05, discovery: w.discovery + 0.03);
    }
    if (taste.coldStart) {
      w = w.copyWith(language: w.language + 0.12, relevance: w.relevance + 0.05);
    }
    return w;
  }
}

/// Onboarding taste seeds persisted in SQLite.
class TasteProfile {
  const TasteProfile({
    required this.languages,
    required this.artistIds,
    required this.artistNames,
    required this.genres,
    this.completedAt,
  });

  final List<String> languages;
  final List<String> artistIds;
  final List<String> artistNames;
  final List<String> genres;
  final DateTime? completedAt;

  bool get isComplete => completedAt != null;

  Map<String, dynamic> toJson() => {
    'languages': languages,
    'artistIds': artistIds,
    'artistNames': artistNames,
    'genres': genres,
    'completedAt': completedAt?.millisecondsSinceEpoch,
  };

  factory TasteProfile.fromJson(Map<String, dynamic> json) => TasteProfile(
    languages: [
      for (final e in (json['languages'] as List? ?? const [])) '$e',
    ],
    artistIds: [
      for (final e in (json['artistIds'] as List? ?? const [])) '$e',
    ],
    artistNames: [
      for (final e in (json['artistNames'] as List? ?? const [])) '$e',
    ],
    genres: [for (final e in (json['genres'] as List? ?? const [])) '$e'],
    completedAt: json['completedAt'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(json['completedAt'] as int),
  );

  static const empty = TasteProfile(
    languages: [],
    artistIds: [],
    artistNames: [],
    genres: [],
  );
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
