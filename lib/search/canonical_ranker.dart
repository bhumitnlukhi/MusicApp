import 'dart:math' as math;

import '../data/models.dart';
import '../recommendation/similarity.dart';
import 'query_intent.dart';
import 'text_match.dart';

/// Scores catalog tracks and groups alternate versions under the canonical original.
class CanonicalRanker {
  CanonicalRanker._();

  /// Words that mark a remake or a clip. Whole words, so "Discover" is not a cover.
  static final _editionWords = RegExp(
    r'\b(remix|lo ?fi|slowed|reverb|karaoke|instrumental|cover|8d|'
    r'(fe)?male version|unplugged|reprise|tribute|acoustic|sped up|speed up|'
    r'bass boosted|revisit(ed)?|flip|dj|mashup|teaser|trailer|promo|dialogues?)\b',
  );

  /// Words people add to a search that are not part of any title.
  static const _searchFillers = {'song', 'songs', 'by', 'from', 'official', 'video', 'audio'};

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

    // "sad hindi songs" names no song. Matching its words against titles only
    // finds compilations, so what people play decides instead.
    final score = intent.isDescriptive
        ? (_isCompilation(track, intent) ? 0.0 : 0.10) +
              0.30 * popularity +
              0.14 * originality +
              0.20 * languageFit +
              0.08 * durationFit +
              0.03 * albumPresence +
              0.15 * freshness
        : 0.28 * titleMatch +
              0.18 * artistMatch +
              0.16 * popularity +
              0.12 * originality +
              0.10 * languageFit +
              0.08 * durationFit +
              0.05 * albumPresence +
              0.03 * freshness;

    return score.clamp(0.0, 1.0);
  }

  /// [candidates] with their scores, best first. Equal scores keep the order
  /// the catalog returned.
  static List<Track> _byScore(
    List<Track> candidates,
    QueryIntent intent,
    List<String>? listenerLanguages,
  ) {
    // "तुम ही हो" shares no letters with "Tum Hi Ho". The catalog matched it
    // some other way, and its order is the only relevance there is.
    if (!intent.isLatin &&
        !candidates.any((t) => _scoreTitleMatch(t, intent) > 0)) {
      return candidates;
    }

    var maxLogPop = 0.0;
    for (final t in candidates) {
      maxLogPop = math.max(maxLogPop, math.log(1 + (t.playCount ?? 0)));
    }
    final scored = [
      for (final (i, track) in candidates.indexed)
        (
          track: track,
          index: i,
          score: scoreTrack(
            track: track,
            intent: intent,
            listenerLanguages: listenerLanguages,
            maxLogPopularity: maxLogPop == 0 ? 1 : maxLogPop,
          ),
        ),
    ];
    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      return byScore != 0 ? byScore : a.index.compareTo(b.index);
    });
    return [for (final s in scored) s.track];
  }

  /// Orders results that are already collapsed for one listener: the same
  /// match in a language they listen to comes first.
  static List<Track> rankForListener(
    List<Track> tracks,
    String query,
    List<String> languages,
  ) => languages.isEmpty
      ? tracks
      : _byScore(tracks, QueryIntent.classify(query), languages);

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

    // Collapse works using sameWork
    final canonicalGroups = <Track, List<Track>>{};
    for (final track in _byScore(candidates, intent, listenerLanguages)) {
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
      // The oldest release of the recording is when the song came out. The
      // one shown may come from a later compilation.
      var year = canonical.year;
      for (final other in others) {
        final (a, b) = (int.tryParse(year ?? ''), int.tryParse(other.year ?? ''));
        if (b != null && (a == null || b < a) && sameRecording(canonical, other)) {
          year = other.year;
        }
      }
      result.add(canonical.copyWith(otherVersions: others, year: year));
    }

    return result;
  }

  /// "Latest Punjabi Hits 2023" is a description of songs, not a song.
  static bool _isCompilation(Track track, QueryIntent intent) =>
      QueryIntent.classify(cleanTrackTitle(track.title)).isDescriptive ||
      wordCoverage(foldWords(track.title), intent.tokens) >= 0.6;

  static double _scoreTitleMatch(Track track, QueryIntent intent) {
    final query = intent.cleanedQuery;
    final raw = foldText(track.title);
    final title = foldText(cleanTrackTitle(track.title));
    if (raw == query || title == query) return 1.0;

    // Words of the query that are not the singer's name: "kesariya arijit".
    final artistWords = foldWords(track.artist);
    final wanted = [
      for (final word in intent.tokens)
        if (!_searchFillers.contains(word) &&
            !artistWords.any((a) => a == word || closeMatch(a, word)))
          word,
    ];
    // The query is only the singer. All of their songs match equally well.
    if (wanted.isEmpty) return 0.5;

    // Spelled slightly wrong is still the song they meant.
    if (closeMatch(title, query)) return 0.94;
    if (raw.startsWith(query) || title.startsWith(query)) return 0.88;

    final titleWords = foldWords(title);
    final found = wordCoverage(wanted, titleWords);
    if (found > 0) {
      final used = wordCoverage(titleWords, wanted);
      return found * (0.45 + 0.45 * used);
    }
    return raw.contains(query) ? 0.6 : 0.0;
  }

  static double _scoreArtistMatch(Track track, QueryIntent intent) {
    if (intent.tokens.isEmpty) return 0.5;

    // Only words the title leaves over can mean the singer. Otherwise a cover
    // account named after the song would beat the song itself.
    final titleWords = foldWords(track.title);
    final rest = intent.tokens.where((w) => !titleWords.contains(w)).toList();
    var best = 0.0;
    for (final name in creditedNames(track)) {
      best = math.max(best, wordCoverage(foldWords(name), rest));
    }
    if (best == 1) return 1.0;
    if (best > 0) return 0.8;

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
    final editions = [
      for (final m in _editionWords.allMatches(foldText(track.title))) m[0]!,
    ];
    if (editions.isEmpty) return 1.0;
    // If user explicitly asked for this edition, do not penalize!
    final asked = {
      for (final m in _editionWords.allMatches(intent.cleanedQuery)) m[0]!,
    };
    return editions.any(asked.contains) ? 1.0 : 0.15;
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
    final y = track.releaseYear;
    if (y == null) return 0.3;
    final age = DateTime.now().year - y;
    if (age <= 1) return 1.0;
    if (age == 2) return 0.8;
    if (age <= 6) return 0.5;
    return 0.2;
  }
}
