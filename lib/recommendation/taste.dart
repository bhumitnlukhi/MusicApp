import 'dart:math' as math;

import '../data/models.dart';
import '../state/library_controller.dart';
import 'models.dart';
import 'similarity.dart';

/// Long-term taste and the current session, kept separate.
/// Session weight never overwrites the long-term artist scores; ranking
/// reads both.
class TasteBuilder {
  TasteBuilder({
    this.shortWindow = const Duration(days: 7),
    this.longWindow = const Duration(days: 180),
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final Duration shortWindow;
  final Duration longWindow;
  final DateTime Function() _clock;

  TasteSnapshot build({
    required List<RecEvent> events,
    required LibraryController library,
    required Set<String> blockedTrackIds,
    required Set<String> blockedArtists,
    String? sessionId,
  }) {
    final now = _clock();
    final longArtists = <String, double>{};
    final sessionArtists = <String, double>{};
    final languages = <String, double>{};
    final hours = <int, double>{};
    final searches = <String>[];
    var interactions = 0;

    void bump(Map<String, double> map, String key, double amount) {
      if (key.isEmpty) return;
      map[key] = (map[key] ?? 0) + amount;
    }

    // Older events predate the language field. Fall back to the library's
    // copy of the track, which carries the catalog's language tag.
    final knownLanguage = <String, String>{};
    for (final track in [
      ...library.liked,
      ...library.recent,
      for (final p in library.playlists) ...p.tracks,
    ]) {
      final language = track.language?.toLowerCase() ?? '';
      if (language.isNotEmpty) knownLanguage[track.id] = language;
    }

    for (final track in library.liked) {
      bump(longArtists, ContentSimilarity.primaryArtist(track), 3);
      if ((track.language ?? '').isNotEmpty) {
        bump(languages, track.language!.toLowerCase(), 2);
      }
    }
    for (final track in library.recent) {
      bump(languages, track.language?.toLowerCase() ?? '', 1);
    }
    for (final artist in library.followedArtists) {
      bump(longArtists, artist.name.toLowerCase(), 2.5);
    }
    for (final playlist in library.playlists) {
      for (final track in playlist.tracks) {
        bump(longArtists, ContentSimilarity.primaryArtist(track), 1.2);
      }
    }

    final recentCutoff = now.subtract(shortWindow);
    final longCutoff = now.subtract(longWindow);

    for (final event in events) {
      if (event.at.isBefore(longCutoff)) continue;
      final ageDays = now.difference(event.at).inHours / 24.0;
      final longDecay = math.exp(-ageDays / 60);
      final sessionDecay = math.exp(-ageDays / 3);
      final inSession = sessionId != null && event.sessionId == sessionId;
      final inShort = !event.at.isBefore(recentCutoff);
      final artist = (event.artist ?? '').split(',').first.trim().toLowerCase();

      final positive = switch (event.type) {
        RecEventType.trackCompleted => 1.4,
        RecEventType.trackReplayed => 2.2,
        RecEventType.trackLiked => 3.0,
        RecEventType.trackSaved => 2.6,
        RecEventType.artistFollowed => 2.4,
        RecEventType.searchPlayed => 1.6,
        RecEventType.recommendationSelected => 1.8,
        RecEventType.trackStarted => 0.35,
        _ => 0.0,
      };
      final positiveSeed = event.type == RecEventType.tasteSeed ? 3.5 : 0.0;
      final negative = switch (event.type) {
        RecEventType.trackSkipped => skipPenalty(event),
        RecEventType.notInterested => 2.5,
        RecEventType.lessLikeThis => 1.5,
        RecEventType.hideArtist => 3.0,
        RecEventType.trackUnliked => 1.2,
        RecEventType.recommendationIgnored => 0.15,
        _ => 0.0,
      };
      final delta = positive + positiveSeed - negative;
      if (delta == 0 && event.type != RecEventType.searchPerformed) continue;
      interactions++;

      final language = (event.language ?? knownLanguage[event.trackId] ?? '')
          .toLowerCase();
      if (language.isNotEmpty && delta != 0) {
        bump(languages, language, delta * longDecay);
      }

      if (artist.isNotEmpty && delta != 0) {
        bump(longArtists, artist, delta * longDecay);
        if (inShort || inSession) {
          bump(
            sessionArtists,
            artist,
            delta * sessionDecay * (inSession ? 1.4 : 1),
          );
        }
      }
      if (event.type == RecEventType.searchPerformed &&
          event.source != RecEvent.onboardingSource &&
          (event.query ?? '').trim().isNotEmpty &&
          inShort) {
        // A query is a weak hint until the user actually plays a result.
        searches.add(event.query!.trim());
      }
      if (event.type == RecEventType.trackCompleted ||
          event.type == RecEventType.trackReplayed) {
        hours[event.at.hour] = (hours[event.at.hour] ?? 0) + longDecay;
      }
    }

    return TasteSnapshot(
      longArtists: longArtists,
      sessionArtists: sessionArtists,
      languages: languages,
      likedIds: {for (final t in library.liked) t.id},
      recentIds: [for (final t in library.recent) t.id],
      blockedTrackIds: blockedTrackIds,
      blockedArtists: blockedArtists,
      hourAffinity: hours,
      searchQueries: searches.reversed.take(8).toList().reversed.toList(),
      interactionCount: interactions + library.liked.length,
    );
  }

  /// Early skips are weak negative evidence. A skip near the end is not.
  static double skipPenalty(RecEvent event) {
    final pos = event.positionMs ?? 0;
    final dur = event.durationMs ?? 0;
    if (dur <= 0) return pos < 30000 ? 0.8 : 0.2;
    final frac = pos / dur;
    if (frac < 0.2) return 1.0;
    if (frac < 0.5) return 0.45;
    return 0.1;
  }
}

double artistAffinity(Map<String, double> scores, Track track) {
  if (scores.isEmpty) return 0;
  // The composer is often credited first ("Pritam, Arijit Singh"), so a liked
  // singer further down the credits still counts, slightly less.
  final credited = ContentSimilarity.creditedArtists(track);
  var raw = 0.0;
  for (var i = 0; i < credited.length; i++) {
    final own = (scores[credited[i]] ?? 0) * (i == 0 ? 1 : 0.85);
    if (own > raw) raw = own;
  }
  var max = 0.0;
  for (final v in scores.values) {
    if (v > max) max = v;
  }
  if (max <= 0) return 0;
  return (raw / max).clamp(0.0, 1.0);
}

extension TasteSnapshotVector on TasteSnapshot {
  /// Weighted combination of long-term (70%) and short-term recent (30%) artist preference:
  /// P_user = alpha * P_long + beta * P_recent
  double combinedArtistAffinity(Track track, {double alpha = 0.70, double beta = 0.30}) {
    final longScore = artistAffinity(longArtists, track);
    final shortScore = artistAffinity(sessionArtists, track);
    return (alpha * longScore + beta * shortScore).clamp(0.0, 1.0);
  }

  /// Vector similarity score combining taste vector affinity, audio attributes, and language.
  double tasteVectorMatch(Track track) {
    final artistAff = combinedArtistAffinity(track);
    final langAff = languages.containsKey((track.language ?? '').toLowerCase()) ? 0.9 : 0.4;
    final energyScore = track.energy ?? 0.5;
    final valenceScore = track.valence ?? 0.5;
    return (0.50 * artistAff + 0.30 * langAff + 0.10 * energyScore + 0.10 * valenceScore).clamp(0.0, 1.0);
  }
}
