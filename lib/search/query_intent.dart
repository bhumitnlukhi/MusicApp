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
  });

  final QueryIntentType type;
  final String originalQuery;

  /// The query as [foldText] words, ready to compare with folded titles.
  final String cleanedQuery;
  final Set<String> tokens;
  final String? moodKeyword;
  final String? targetLanguage;

  /// True when the query describes a kind of song instead of naming one.
  final bool isDescriptive;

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

  static final _year = RegExp(r'^(19|20)\d\d$');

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

    final wordList = foldWords(raw);
    final words = wordList.toSet();
    final language = words.where(_languageKeywords.contains).firstOrNull;
    final mood = words.where(_moodKeywords.contains).firstOrNull;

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
    final descriptive =
        describes && !ambiguous && (words.length > 1 || mood != null);

    QueryIntent of(QueryIntentType type, {String? moodKeyword}) => QueryIntent(
      type: type,
      originalQuery: raw,
      // Nothing but symbols: keep them, there is nothing better to compare.
      cleanedQuery: wordList.isEmpty ? raw.toLowerCase() : wordList.join(' '),
      tokens: words,
      isDescriptive: descriptive,
      moodKeyword: moodKeyword,
      targetLanguage: language,
    );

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
