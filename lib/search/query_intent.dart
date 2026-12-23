enum QueryIntentType {
  empty,
  artist,
  title,
  titleArtist,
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
    this.moodKeyword,
    this.targetLanguage,
  });

  final QueryIntentType type;
  final String originalQuery;
  final String cleanedQuery;
  final Set<String> tokens;
  final String? moodKeyword;
  final String? targetLanguage;

  static const _moodKeywords = {
    'sad',
    'romantic',
    'party',
    'lofi',
    'bhajan',
    'workout',
    'chill',
    'devotional',
    'dance',
    'love',
    'pop',
  };

  static const _latestKeywords = {
    'latest',
    'new',
    '2024',
    '2025',
    '2026',
    'fresh',
    'recent',
  };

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

    final cleaned = raw.toLowerCase();
    final wordList = cleaned
        .replaceAll(RegExp(r'[^\w\s]'), ' ')
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .toList();
    final tokenSet = wordList.toSet();

    // Check for target language in query
    String? languageInQuery;
    for (final lang in _languageKeywords) {
      if (tokenSet.contains(lang)) {
        languageInQuery = lang;
        break;
      }
    }

    // 1. Mood intent check
    String? matchedMood;
    for (final mood in _moodKeywords) {
      if (tokenSet.contains(mood)) {
        matchedMood = mood;
        break;
      }
    }
    if (matchedMood != null) {
      return QueryIntent(
        type: QueryIntentType.mood,
        originalQuery: raw,
        cleanedQuery: cleaned,
        tokens: tokenSet,
        moodKeyword: matchedMood,
        targetLanguage: languageInQuery,
      );
    }

    // 2. Latest intent check
    for (final l in _latestKeywords) {
      if (tokenSet.contains(l)) {
        return QueryIntent(
          type: QueryIntentType.latest,
          originalQuery: raw,
          cleanedQuery: cleaned,
          tokens: tokenSet,
          targetLanguage: languageInQuery,
        );
      }
    }

    // 3. Artist / titleArtist check
    if (knownArtists != null && knownArtists.isNotEmpty) {
      final queryText = cleaned;
      final isKnownArtist = knownArtists.any(
        (a) => a.toLowerCase() == queryText,
      );
      if (isKnownArtist) {
        return QueryIntent(
          type: QueryIntentType.artist,
          originalQuery: raw,
          cleanedQuery: cleaned,
          tokens: tokenSet,
        );
      }
    }

    // 4. Lyric intent check (Spotify rule: 3+ words, or 2+ words with lyric particles)
    if (wordList.length >= 3) {
      final particleCount = wordList.where((w) => _lyricParticles.contains(w)).length;
      if (particleCount >= 1 || wordList.length >= 4) {
        return QueryIntent(
          type: QueryIntentType.lyric,
          originalQuery: raw,
          cleanedQuery: cleaned,
          tokens: tokenSet,
          targetLanguage: languageInQuery,
        );
      }
    }

    // 5. Default: Title or Title+Artist
    final hasArtistCluster = wordList.length >= 2 &&
        (tokenSet.contains('arijit') ||
            tokenSet.contains('pritam') ||
            tokenSet.contains('shreya') ||
            tokenSet.contains('jubin') ||
            tokenSet.contains('mithoon') ||
            tokenSet.contains('tanishk') ||
            tokenSet.contains('sanam') ||
            tokenSet.contains('anirudh'));

    return QueryIntent(
      type: hasArtistCluster ? QueryIntentType.titleArtist : QueryIntentType.title,
      originalQuery: raw,
      cleanedQuery: cleaned,
      tokens: tokenSet,
      targetLanguage: languageInQuery,
    );
  }
}
