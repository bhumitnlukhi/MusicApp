import 'text_match.dart';

enum QueryIntentType {
  empty,
  artist,
  title,
  lyric,
  mood,
  latest,
}

/// Classifies search queries before ranking and fetching results.
class QueryIntent {
  const QueryIntent({
    required this.type,
    required this.originalQuery,
    required this.cleanedQuery,
    required this.tokens,
    this.isDescriptive = false,
    this.moodKeyword,
    this.targetLanguage,
    this.subject,
    this.era,
  });

  final QueryIntentType type;
  final String originalQuery;

  /// The query as [foldText] words, ready to compare with folded titles.
  final String cleanedQuery;
  final Set<String> tokens;
  final String? moodKeyword;
  final String? targetLanguage;

  /// The name in "arijit singh ke sad songs", when the query reads that way.
  /// It may be part of a title instead, so the results have to confirm it.
  final String? subject;

  /// True when the query describes a kind of song instead of naming one.
  final bool isDescriptive;

  /// '1970s' to '2010s', or 'old', in "90s hindi songs" and "purane gaane".
  final String? era;

  /// Song titles in the catalog use Latin letters, so only these queries can
  /// be compared with them.
  bool get isLatin => _latin.hasMatch(cleanedQuery);
  static final _latin = RegExp(r'^[a-z0-9 ]+$');

  static const _moodKeywords = {
    'sad',
    'romantic',
    'party',
    'lofi',
    'bhajan',
    'bhajans',
    'workout',
    'chill',
    'devotional',
    'dance',
    'love',
    'pop',
  };

  static const _latestKeywords = {'latest', 'new', 'fresh', 'recent'};

  /// Words that name a kind of song and are also common in song titles. Alone
  /// they are read as a title.
  static const _ambiguousAlone = {'love', 'dance', 'pop', 'party', 'new', 'fresh', 'recent'};

  /// Words around a description that name nothing themselves.
  static const _fillers = {
    'song',
    'songs',
    'music',
    'hit',
    'hits',
    'gaane',
    'gane',
    'gana',
    'track',
    'tracks',
    'playlist',
    'mix',
    'top',
    'best',
    'old',
    'trending',
    'bollywood',
    'indian',
    'the',
    'and',
    'of',
    'for',
  };

  /// Hindi joining words in a sentence about songs: "arijit ke sad songs".
  static const particles = {'ke', 'ka', 'ki', 'wala', 'wale', 'wali'};

  /// Words for "song" and "songs".
  static const songWords = {'song', 'songs', 'gana', 'gaana', 'gaane', 'gane'};

  static final _year = RegExp(r'^(19|20)\d\d$');

  static final _decade = RegExp(r'^(19|20)?\d0s$');

  static const _oldWords = {'old', 'purane', 'purana', 'puraane', 'retro'};

  /// Words that may stand beside an era without naming a song.
  static const _eraFillers = {'is', 'gold', 'all', 'time', 'evergreen', 'ke'};

  /// The era [words] ask for, or null. Any word that could belong to a title
  /// means the query names a song ("old town road").
  static String? _eraOf(List<String> words) {
    String? decade;
    var old = false;
    for (var i = 0; i < words.length; i++) {
      final w = words[i];
      // "90s", "1990s", and "90 ke gaane".
      final bare = RegExp(r'^[5-9]0$').hasMatch(w) &&
          i + 1 < words.length &&
          particles.contains(words[i + 1]);
      if (_decade.hasMatch(w) || bare) {
        final digits = w.replaceAll('s', '');
        final year = int.parse(digits);
        decade = '${digits.length == 4 ? year : (year < 30 ? 2000 : 1900) + year}s';
      } else if (_oldWords.contains(w)) {
        old = true;
      } else if (!_fillers.contains(w) &&
          !_eraFillers.contains(w) &&
          !particles.contains(w) &&
          !songWords.contains(w) &&
          !_moodKeywords.contains(w) &&
          !_languageKeywords.contains(w)) {
        return null;
      }
    }
    if (decade != null) return decade;
    return old && words.length > 1 ? 'old' : null;
  }

  static const _lyricParticles = {
    'hai',
    'ho',
    'na',
    'dil',
    'bin',
    'gaya',
    're',
    'launga',
    'teraa',
    'tere',
    'meri',
    'mera',
    'phir',
    'kyun',
    'tum',
    'hum',
    'se',
    'ko',
    'main',
    'ne',
    'hoga',
    'hogi',
    'chahiye',
  };

  static const _languageKeywords = {
    'hindi',
    'gujarati',
    'punjabi',
    'english',
    'tamil',
    'telugu',
    'marathi',
    'bengali',
    'kannada',
    'malayalam',
  };

  static QueryIntent classify(
    String query, {
    List<String>? listenerLanguages,
    List<String>? knownArtists,
  }) {
    final raw = query.trim();
    if (raw.isEmpty) {
      return const QueryIntent(
        type: QueryIntentType.empty,
        originalQuery: '',
        cleanedQuery: '',
        tokens: {},
      );
    }

    // "90's" is one word.
    final wordList = foldWords(
      raw.replaceAllMapped(RegExp(r"(\d0)['\u2019]s\b"), (m) => '${m[1]}s'),
    );
    final words = wordList.toSet();
    final language = words.where(_languageKeywords.contains).firstOrNull;
    final mood = words.where(_moodKeywords.contains).firstOrNull;

    // "<name> ke <mood> songs".
    String? subject;
    if (wordList.length >= 3 &&
        songWords.contains(wordList.last) &&
        _moodKeywords.contains(wordList[wordList.length - 2])) {
      final rest = [
        for (final w in wordList.take(wordList.length - 2))
          if (!particles.contains(w)) w,
      ];
      final names = rest.any(
        (w) =>
            !_moodKeywords.contains(w) &&
            !_latestKeywords.contains(w) &&
            !_languageKeywords.contains(w) &&
            !_fillers.contains(w),
      );
      if (names) subject = rest.join(' ');
    }

    // 1. "sad hindi songs", "latest punjabi hits 2026". Every word must be
    // part of the description, or "Love Dose" would stop being a song title.
    final years = words.where(_year.hasMatch).toSet();
    final latest = words.any(_latestKeywords.contains);
    final describes = words.every(
      (w) =>
          _moodKeywords.contains(w) ||
          _latestKeywords.contains(w) ||
          _languageKeywords.contains(w) ||
          _fillers.contains(w) ||
          years.contains(w),
    );
    final ambiguous = words.length == 1 && _ambiguousAlone.contains(words.first);
    final era = _eraOf(wordList);
    final descriptive =
        era != null ||
        (describes && !ambiguous && (words.length > 1 || mood != null));

    QueryIntent of(QueryIntentType type, {String? moodKeyword}) => QueryIntent(
      type: type,
      originalQuery: raw,
      // Nothing but symbols: keep them, there is nothing better to compare.
      cleanedQuery: wordList.isEmpty ? raw.toLowerCase() : wordList.join(' '),
      tokens: words,
      isDescriptive: descriptive,
      moodKeyword:
          moodKeyword ??
          (subject == null ? null : wordList[wordList.length - 2]),
      targetLanguage: language,
      subject: subject,
      era: era,
    );

    if (era != null) return of(QueryIntentType.mood, moodKeyword: mood);

    if (descriptive) {
      if (mood != null) return of(QueryIntentType.mood, moodKeyword: mood);
      if (latest || years.isNotEmpty) return of(QueryIntentType.latest);
    }

    // 2. A name the caller knows.
    if ((knownArtists ?? const []).any((a) => closeMatch(a, raw))) {
      return of(QueryIntentType.artist);
    }

    // 3. Four words, or three with a common lyric word, read like a line.
    if (wordList.length >= 4 ||
        (wordList.length == 3 && wordList.any(_lyricParticles.contains))) {
      return of(QueryIntentType.lyric);
    }

    return of(QueryIntentType.title);
  }
}
