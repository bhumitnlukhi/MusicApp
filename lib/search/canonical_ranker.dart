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
  static const _searchFillers = {
    ...QueryIntent.songWords,
    'by',
    'from',
    'official',
    'video',
    'audio',
  };

  static final _guestCredit = RegExp(
    r'[\(\[](feat|ft|featuring|with)\b[^\)\]]*[\)\]]',
    caseSensitive: false,
  );

  static final _filmTag = RegExp(
    r'\(from\s+"?([^"\)]+)',
    caseSensitive: false,
  );

  /// The film in `(From "Movie")`, folded, or null.
  static String? filmOf(Track track) {
    final name = _filmTag.firstMatch(track.title)?.group(1);
    return name == null ? null : foldText(name);
  }

  /// [words] without the ones that ask for songs instead of naming them.
  static List<String> namingWords(Iterable<String> words) {
    final sentence = words.any(
      (w) => QueryIntent.songWords.contains(w) || w.startsWith('wal'),
    );
    return [
      for (final w in words)
        if (!_searchFillers.contains(w) &&
            !(sentence && QueryIntent.particles.contains(w)))
          w,
    ];
  }

  /// Whether [other] is another release of [canonical]. The same title by
  /// unrelated singers is two songs, unless one is marked as a cover or remix,
  /// or the title is a traditional work anyone may sing ("Hanuman Chalisa").
  static bool isVersionOf(Track canonical, Track other) =>
      sameWork(canonical, other) &&
      (_shareCredit(canonical, other) ||
          isEdition(canonical) ||
          isEdition(other) ||
          isTraditionalWork(canonical));

  static bool isEdition(Track track) =>
      _editionWords.hasMatch(foldText(track.title));

  static bool _shareCredit(Track a, Track b) {
    Set<String> credits(Track t) => {
      for (final name in creditedNames(t)) foldText(name),
      for (final name in (t.music ?? '').split(','))
        if (name.trim().isNotEmpty) foldText(name),
    };
    return credits(a).any(credits(b).contains);
  }

  /// Strips movie/soundtrack tags like `(From "Movie")` for title matching purposes.
  static String cleanTrackTitle(String title) {
    var t = title.replaceAll(_guestCredit, '');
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

  static const _hugeHit = 10000000;
  static const _giantHit = 100000000;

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
    final bySubject =
        intent.subject != null &&
        candidates.any((t) => _creditsSubject(t, intent));
    final matches = [for (final t in candidates) _scoreTitleMatch(t, intent)];

    // "tum hi ho lofi" names a release, so it is not a line from a lyric.
    final isLine =
        intent.type == QueryIntentType.lyric &&
        !_editionWords.hasMatch(intent.cleanedQuery);

    // A long line that a title repeats almost word for word.
    bool nearLine(int i) =>
        intent.tokens.length >= 5 && matches[i] >= 0.6 && matches[i] < 0.9;

    // A barely played upload must not beat a song that matches about as well
    // and is played a hundred times more. A lyric line matches no title, so
    // there every song the catalog found for it counts, except that a near copy
    // of a long line gives way only to one of the very biggest songs.
    double guard(int i) {
      var peak = 0;
      for (var j = 0; j < candidates.length; j++) {
        if (intent.isDescriptive ||
            (isLine &&
                (!nearLine(i) ||
                    (candidates[j].playCount ?? 0) >= _giantHit)) ||
            (matches[j] > 0 && matches[j] >= matches[i] * 0.7)) {
          peak = math.max(peak, candidates[j].playCount ?? 0);
        }
      }
      final plays = candidates[i].playCount;
      return plays != null && peak >= 1000000 && plays < peak / 100 ? 0.7 : 1;
    }

    // A listener's languages break near ties. They must not bury a very large
    // hit that matches as well as anything in them and is far more played.
    bool outgrowsLanguage(int i) {
      final own = listenerLanguages ?? const <String>[];
      final plays = candidates[i].playCount ?? 0;
      if (own.isEmpty || plays < _hugeHit || matches[i] < 0.8) return false;
      final wanted = {for (final l in own) l.toLowerCase()};
      for (var j = 0; j < candidates.length; j++) {
        if (wanted.contains(candidates[j].language?.toLowerCase()) &&
            matches[j] >= matches[i] &&
            (candidates[j].playCount ?? 0) * 10 > plays) {
          return false;
        }
      }
      return !wanted.contains(candidates[i].language?.toLowerCase());
    }

    final scored = [
      for (final (i, track) in candidates.indexed)
        (
          track: track,
          index: i,
          score:
              guard(i) *
              (bySubject
                  ? _scoreForSubject(
                      track,
                      intent,
                      listenerLanguages,
                      maxLogPop == 0 ? 1 : maxLogPop,
                    )
                  : scoreTrack(
                      track: track,
                      intent: intent,
                      listenerLanguages: outgrowsLanguage(i)
                          ? null
                          : listenerLanguages,
                      maxLogPopularity: maxLogPop == 0 ? 1 : maxLogPop,
                    )),
        ),
    ];
    scored.sort((a, b) {
      final byScore = b.score.compareTo(a.score);
      return byScore != 0 ? byScore : a.index.compareTo(b.index);
    });
    return [for (final s in scored) s.track];
  }

  static bool _creditsSubject(Track track, QueryIntent intent) {
    final wanted = foldWords(intent.subject ?? '');
    return creditedNames(
      track,
    ).any((name) => wordCoverage(wanted, foldWords(name)) == 1);
  }

  /// "arijit singh ke sad songs": their songs, the popular ones first, and
  /// not one that says it is a different kind.
  static double _scoreForSubject(
    Track track,
    QueryIntent intent,
    List<String>? listenerLanguages,
    double maxLogPopularity,
  ) {
    final wanted = textKind(intent.moodKeyword ?? '');
    final kind = songKind(track);
    final mood = kind == SongKind.unknown || wanted == SongKind.unknown
        ? 0.0
        : kind == wanted
        ? 0.1
        : -0.3;
    return ((_creditsSubject(track, intent) ? 0.45 : 0.0) +
            0.3 * _scorePopularity(track, maxLogPopularity) +
            0.15 * _scoreOriginality(track, intent) +
            0.1 * _scoreLanguageFit(track, intent, listenerLanguages) +
            mood)
        .clamp(0.0, 1.0);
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
        if (!isVersionOf(canonical, track)) continue;
        existingCanonical ??= canonical;
        // A remix belongs with the song its own singer released.
        if (_shareCredit(canonical, track)) {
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

  static final _brackets = RegExp(r'\([^)]*\)|\[[^\]]*\]');

  static String _withoutEdition(String text) => foldWords(
    foldText(text).replaceAll(_editionWords, ' '),
  ).join(' ');

  static double _scoreTitleMatch(Track track, QueryIntent intent) {
    final query = intent.cleanedQuery;
    final raw = foldText(track.title);
    final title = foldText(cleanTrackTitle(track.title));
    if (raw == query || title == query) return 1.0;

    // "tum hi ho lofi" is "Tum Hi Ho (Lo-Fi)" exactly, not a mix that only
    // has those words somewhere in a longer name.
    if (_editionWords.hasMatch(query) &&
        isEdition(track) &&
        _withoutEdition(track.title.replaceAll(_brackets, ' ')) ==
            _withoutEdition(query)) {
      return 1.0;
    }

    // Words of the query that are not the singer's name: "kesariya arijit".
    final artistWords = foldWords(track.artist);
    final wanted = [
      for (final word in namingWords(intent.tokens))
        if (_editionWords.hasMatch(word) ||
            !artistWords.any((a) => a == word || closeMatch(a, word)))
          word,
    ];
    // The query is only the singer. All of their songs match equally well.
    if (wanted.isEmpty) return 0.5;

    // "pushpa 2 song" names the film, not the song.
    final film = filmOf(track) ?? foldText(track.album);
    final fromFilm = wordCoverage(wanted, foldWords(film)) == 1 ? 0.7 : 0.0;

    // Spelled slightly wrong is still the song they meant.
    if (closeMatch(title, query)) return 0.94;
    if (raw.startsWith(query) || title.startsWith(query)) return 0.88;

    final titleWords = foldWords(title);
    final found = wordCoverage(wanted, titleWords);
    if (found > 0) {
      final used = wordCoverage(titleWords, wanted);
      return math.max(fromFilm, found * (0.45 + 0.45 * used));
    }
    return raw.contains(query) ? 0.6 : fromFilm;
  }

  static double _scoreArtistMatch(Track track, QueryIntent intent) {
    if (intent.tokens.isEmpty) return 0.5;

    // Only words the title leaves over can mean the singer. Otherwise a cover
    // account named after the song would beat the song itself.
    final titleWords = foldWords(track.title);
    // "lofi" asks for a kind of release, even when an uploader is called that.
    final rest = namingWords(intent.tokens)
        .where((w) => !titleWords.contains(w) && !_editionWords.hasMatch(w))
        .toList();
    var best = 0.0;
    for (final name in creditedNames(track)) {
      best = math.max(best, wordCoverage(foldWords(name), rest));
    }
    if (best == 1) return 1.0;
    if (best > 0) return 0.8;

    return 0.3;
  }

  static double _scorePopularity(Track track, double maxLogPop) {
    final p = track.playCount ?? 0;
    if (p <= 0) return 0.05;
    final logP = math.log(1 + p);
    return (logP / maxLogPop).clamp(0.0, 1.0);
  }

  static double _scoreOriginality(Track track, QueryIntent intent) {
    // "Lo-Fi" folds to two words and is the same kind as "lofi".
    String kind(RegExpMatch m) => m[0]!.replaceAll(' ', '');
    final editions = [
      for (final m in _editionWords.allMatches(foldText(track.title))) kind(m),
    ];
    // If user explicitly asked for this edition, do not penalize!
    final asked = {
      for (final m in _editionWords.allMatches(intent.cleanedQuery)) kind(m),
    };
    // The plain song is not what "tum hi ho lofi" asks for.
    if (editions.isEmpty) return asked.isEmpty ? 1.0 : 0.3;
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
