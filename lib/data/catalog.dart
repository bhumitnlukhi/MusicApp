import '../personalization/languages.dart';
import 'models.dart';
import 'music_repository.dart';

/// Hand-picked content for the home and search screens. Edit freely — each
/// mix is just a list of search queries.
class Catalog {
  Catalog._();

  static const heroMix = Mix(
    id: 'todays-vibes',
    title: "Today's Vibes",
    subtitle: 'Chill tracks for\na better day',
    queries: ['weekend chill', 'acoustic chill', 'prateek kuhad'],
  );

  static const madeForYou = [
    Mix(
      id: 'midnight',
      title: 'Midnight',
      subtitle: 'After-dark drives &\nslow-burn R&B',
      queries: ['late night drive', 'the weeknd', 'anuv jain'],
    ),
    Mix(
      id: 'focus',
      title: 'Focus Mode',
      subtitle: 'Lo-fi beats to lock in\nand get things done',
      queries: ['lofi focus', 'lofi study'],
    ),
    Mix(
      id: 'chill',
      title: 'Chill Mix',
      subtitle: 'Easy acoustic grooves\nfor slow mornings',
      queries: ['weekend chill', 'acoustic chill', 'coldplay'],
    ),
    Mix(
      id: 'workout',
      title: 'Workout',
      subtitle: 'High-energy anthems\nto push harder',
      queries: ['imagine dragons', 'eminem', 'party hits'],
    ),
    Mix(
      id: 'romance',
      title: 'Romance',
      subtitle: 'Love songs for\nevery heartbeat',
      queries: ['hindi romantic', 'arijit singh', 'bollywood hits'],
    ),
  ];

  static const popularArtists = [
    'Billie Eilish',
    'The Weeknd',
    'Arijit Singh',
    'Taylor Swift',
    'Diljit Dosanjh',
    'Drake',
  ];

  /// Discover filter chips (other than "All").
  static const discoverFilters = {
    'For You': Mix(
      id: 'for-you',
      title: 'For You',
      queries: ['arijit singh', 'the weeknd', 'taylor swift', 'diljit dosanjh'],
    ),
    'Mood': Mix(
      id: 'mood',
      title: 'Mood',
      queries: ['weekend chill', 'hindi romantic', 'acoustic chill'],
    ),
    'New Releases': Mix(
      id: 'new-releases',
      title: 'New Releases',
      queries: ['latest hindi songs', 'latest punjabi songs'],
    ),
    'Charts': Mix(
      id: 'charts',
      title: 'Charts',
      queries: ['bollywood hits', 'drake', 'punjabi hits', 'taylor swift'],
    ),
  };

  static const trending = Mix(
    id: 'trending',
    title: 'Trending Now',
    queries: ['latest hindi songs', 'bollywood hits', 'punjabi hits'],
  );

  static const genres = [
    Mix(
      id: 'pop',
      title: 'Pop',
      queries: ['taylor swift', 'billie eilish', 'ed sheeran', 'the weeknd'],
    ),
    Mix(
      id: 'hiphop',
      title: 'Hip Hop',
      queries: ['drake', 'eminem', 'kendrick lamar', 'divine'],
    ),
    Mix(
      id: 'rock',
      title: 'Rock',
      queries: ['linkin park', 'imagine dragons', 'rock classics', 'coldplay'],
    ),
    Mix(id: 'lofi', title: 'Lo-Fi', queries: ['lofi focus', 'lofi study']),
    Mix(
      id: 'punjabi',
      title: 'Punjabi',
      queries: ['punjabi hits', 'diljit dosanjh'],
    ),
    Mix(
      id: 'indie',
      title: 'Indie',
      queries: ['prateek kuhad', 'anuv jain', 'tame impala'],
    ),
  ];
}

/// Mixes rebuilt around the listener's languages. Search treats a language
/// name in the query as a strong filter ("gujarati romantic songs" returns
/// only Gujarati songs), so these stay pure without any extra API support.
class LocalCatalog {
  LocalCatalog._();

  static String label(String language) => language.isEmpty
      ? language
      : language[0].toUpperCase() + language.substring(1);

  static Mix hero(List<String> languages) => heroForSelection('All', languages);

  static List<Mix> madeForYou(List<String> languages) => madeForYouSelection('All', languages);

  static Mix heroForSelection(String selection, List<String> languages) {
    final sel = selection.trim().toLowerCase();
    final p = _primary(languages);
    final curYear = DateTime.now().year;

    if (sel.contains('chill') || sel.contains('relax')) {
      return Mix(
        id: 'hero-chill-$p',
        title: 'Chill Essentials',
        subtitle: 'Easy acoustic grooves &\nslow ${label(p)} mornings',
        queries: ['$p chill songs', '$p acoustic unplugged', 'lofi chill beats'],
        language: p,
      );
    } else if (sel.contains('focus') || sel.contains('study')) {
      return Mix(
        id: 'hero-focus',
        title: 'Deep Focus',
        subtitle: 'Instrumental & lo-fi beats\nto lock in and produce',
        queries: ['lofi study beats', 'ambient focus music', 'instrumental chill'],
      );
    } else if (sel.contains('workout') || sel.contains('energy')) {
      return Mix(
        id: 'hero-workout-$p',
        title: 'Gym Anthems',
        subtitle: 'High-energy ${label(p)}\nbeats to push your limits',
        queries: ['$p workout songs', 'high energy gym beats', 'dance cardio hits'],
        language: p,
      );
    } else if (sel.contains('romance') || sel.contains('love')) {
      return Mix(
        id: 'hero-romance-$p',
        title: 'Romantic Love',
        subtitle: 'Heart-touching ${label(p)}\nballads for every moment',
        queries: ['$p romantic hits', '$p love songs', 'acoustic love ballads'],
        language: p,
      );
    } else if (sel.contains('party') || sel.contains('dance')) {
      return Mix(
        id: 'hero-party-$p',
        title: 'Party & Dance',
        subtitle: 'Club anthems &\nupbeat ${label(p)} party hits',
        queries: ['$p party hits', 'club dance beats', 'bhangra pop party'],
        language: p,
      );
    } else if (sel.contains('insta') || sel.contains('reel') || sel.contains('viral')) {
      return Mix(
        id: 'hero-insta-$p',
        title: '🔥 Trending Instagram Reels',
        subtitle: 'The most viral audio &\ntrending ${label(p)} reel hits',
        queries: ['instagram trending songs $curYear', 'insta reels viral hits $curYear', 'trending reels $p'],
        language: p,
      );
    } else if (sel.contains('new') || sel.contains('release')) {
      return Mix(
        id: 'hero-new-$p',
        title: 'Fresh Out $curYear',
        subtitle: 'Brand new ${label(p)}\nsingles & album drops',
        queries: ['latest $p songs $curYear', 'new releases $curYear $p', 'fresh hits $curYear'],
        language: p,
      );
    } else if (sel.contains('chart') || sel.contains('hit')) {
      return Mix(
        id: 'hero-charts-$p',
        title: 'Top 50 Live Charts',
        subtitle: 'World & ${label(p)}\nreal-time top ranking hits',
        queries: ['spotify top 50 global $curYear', 'top 50 $p hits $curYear', 'viral hits $curYear'],
        language: p,
      );
    }

    return Mix(
      id: 'todays-vibes-$p',
      title: "Today's ${label(p)} Vibes",
      subtitle: 'Hand-picked ${label(p)}\ntracks for a better day',
      queries: ['$p chill songs', '$p top hits', '$p acoustic songs'],
      language: p,
    );
  }

  static List<Mix> madeForYouSelection(String selection, List<String> languages) {
    final sel = selection.trim().toLowerCase();
    final p = _primary(languages);
    final s = _secondary(languages);
    final curYear = DateTime.now().year;

    if (sel.contains('chill') || sel.contains('relax')) {
      return [
        Mix(
          id: 'midnight-$p',
          title: 'Midnight Drive',
          subtitle: 'After-dark drives &\nslow ${label(p)} R&B',
          queries: ['$p late night songs', '$p lofi songs'],
          language: p,
        ),
        Mix(
          id: 'unplugged-$s',
          title: 'Acoustic Unplugged',
          subtitle: 'Stripped down acoustic\nmasterpieces',
          queries: ['$s acoustic unplugged', '$s chill songs'],
          language: s,
        ),
        Catalog.madeForYou[1], // Focus Mode
      ];
    } else if (sel.contains('workout') || sel.contains('energy') || sel.contains('party')) {
      return [
        Mix(
          id: 'cardio-$p',
          title: 'Power Cardio',
          subtitle: 'Fast-paced ${label(p)}\ntracks for peak energy',
          queries: ['$p dance songs', '$p workout songs'],
          language: p,
        ),
        Mix(
          id: 'club-$s',
          title: 'Club & Festival',
          subtitle: 'Massive EDM &\nparty drop anthems',
          queries: ['$s party hits', 'dance hits'],
          language: s,
        ),
      ];
    } else if (sel.contains('romance') || sel.contains('love')) {
      return [
        Mix(
          id: 'slow-burn-$p',
          title: 'Slow Burn R&B',
          subtitle: 'Intimate ${label(p)}\nlove songs & R&B',
          queries: ['$p romantic songs', '$p heart touching'],
          language: p,
        ),
        Mix(
          id: 'love-duets-$s',
          title: 'Acoustic Romance',
          subtitle: 'Sweet acoustic duets &\nmelodic love songs',
          queries: ['$s love songs', '$s acoustic romance'],
          language: s,
        ),
      ];
    } else if (sel.contains('new') || sel.contains('release')) {
      return [
        Mix(
          id: 'fresh-singles-$p',
          title: 'New Singles $curYear',
          subtitle: 'Hottest new ${label(p)}\nsingles of the week',
          queries: ['latest $p songs $curYear', 'new $p singles'],
          language: p,
        ),
        Mix(
          id: 'fresh-albums-$s',
          title: 'Fresh Albums',
          subtitle: 'Newest album drops &\nEP releases',
          queries: ['new $s albums $curYear', 'latest $s releases'],
          language: s,
        ),
      ];
    } else if (sel.contains('insta') || sel.contains('reel') || sel.contains('viral')) {
      return [
        Mix(
          id: 'reels-$p',
          title: 'Regional Reel Viral 50',
          subtitle: 'Top trending ${label(p)}\nreels & short video audio',
          queries: ['trending reels songs $p', 'insta reels $p'],
          language: p,
        ),
        Mix(
          id: 'global-reels-$s',
          title: 'Global Reels Hits',
          subtitle: 'Worldwide viral\nInstagram audio hits',
          queries: ['instagram trending songs $curYear', 'viral reels music'],
          language: s,
        ),
      ];
    } else if (sel.contains('chart') || sel.contains('hit')) {
      return [
        Mix(
          id: 'viral-$p',
          title: 'Viral Top 50',
          subtitle: 'Trending ${label(p)}\nviral chart-toppers',
          queries: ['$p viral hits', '$p top 50'],
          language: p,
        ),
        Mix(
          id: 'global-charts-$s',
          title: 'Global Hot 100',
          subtitle: 'World-wide top\ncharting songs',
          queries: ['billboard hot 100 $curYear', 'spotify top 50'],
          language: s,
        ),
      ];
    }

    return [
      Mix(
        id: 'midnight-$p',
        title: 'Midnight',
        subtitle: 'After-dark drives &\nslow ${label(p)} nights',
        queries: ['$p late night songs', '$p sad songs', '$p lofi songs'],
        language: p,
      ),
      Catalog.madeForYou[1], // Focus Mode: language-free lo-fi
      Mix(
        id: 'chill-$s',
        title: 'Chill Mix',
        subtitle: 'Easy ${label(s)} grooves\nfor slow mornings',
        queries: ['$s chill songs', '$s acoustic songs', '$s unplugged songs'],
        language: s,
      ),
      Mix(
        id: 'workout-$p',
        title: 'Workout',
        subtitle: 'High-energy ${label(p)}\nanthems to push harder',
        queries: ['$p party songs', '$p dance songs', '$p workout songs'],
        language: p,
      ),
      Mix(
        id: 'romance-$p',
        title: 'Romance',
        subtitle: '${label(p)} love songs for\nevery heartbeat',
        queries: [
          '$p romantic songs',
          '$p love songs',
          '$p heart touching songs',
        ],
        language: p,
      ),
    ];
  }

  /// Discover filter chips (other than "All"), keyed by the chip label.
  static Map<String, Mix> filters(List<String> languages) {
    final p = _primary(languages);
    final s = _secondary(languages);
    final curYear = DateTime.now().year;
    return {
      'Trending': trending(languages),
      'For You': Mix(
        id: 'for-you-$p',
        title: 'For You',
        queries: p == 'english'
            ? ['taylor swift', 'the weeknd', 'billie eilish', 'drake']
            : ['arijit singh', 'the weeknd', 'taylor swift', 'diljit dosanjh'],
      ),
      'Mood': Mix(
        id: 'mood-$p',
        title: 'Mood',
        queries: ['$p chill songs', '$p romantic songs', '$s acoustic songs'],
      ),
      'New Releases': Mix(
        id: 'new-releases-$p',
        title: 'New Releases',
        queries: [
          'latest $p songs',
          'new $p releases $curYear',
          if (s != p) 'latest $s songs',
          if (s != p) 'new $s releases $curYear',
          'top new releases $curYear',
        ],
      ),
      'Charts': Mix(
        id: 'charts-$p',
        title: 'Charts',
        queries: p == 'english'
            ? ['billboard hot 100', 'top 50 global', 'english hits']
            : ['$p hits', '$p top 50', if (s != p) '$s hits'],
      ),
    };
  }

  static Mix trending(List<String> languages) {
    final p = _primary(languages);
    final curYear = DateTime.now().year;

    if (p == 'english') {
      return Mix(
        id: 'trending-english',
        title: 'Trending Now',
        subtitle: 'Global Billboard & Hollywood Hits',
        queries: [
          'latest english songs $curYear',
          'billboard hot 100 $curYear',
          'hollywood top hits $curYear',
          'global pop hits $curYear',
        ],
        language: 'english',
      );
    } else if (p == 'hindi') {
      return Mix(
        id: 'trending-hindi',
        title: 'Trending Now',
        subtitle: 'Latest Bollywood & Hindi Hits',
        queries: [
          'latest hindi songs $curYear',
          'bollywood hits $curYear',
          'trending hindi reels $curYear',
        ],
        language: 'hindi',
      );
    } else if (p == 'gujarati') {
      return Mix(
        id: 'trending-gujarati',
        title: 'Trending Now',
        subtitle: 'Latest Gujarati Hits & Garba',
        queries: [
          'latest gujarati songs $curYear',
          'gujarati hits $curYear',
          'trending gujarati reels',
        ],
        language: 'gujarati',
      );
    } else if (p == 'punjabi') {
      return Mix(
        id: 'trending-punjabi',
        title: 'Trending Now',
        subtitle: 'Latest Punjabi Anthems & Pop',
        queries: [
          'latest punjabi songs $curYear',
          'punjabi hits $curYear',
          'bhangra pop hits $curYear',
        ],
        language: 'punjabi',
      );
    } else {
      final labelStr = label(p);
      return Mix(
        id: 'trending-$p',
        title: 'Trending Now',
        subtitle: 'Latest $labelStr Top Hits',
        queries: [
          'latest $p songs $curYear',
          '$p hits $curYear',
          'trending $p songs',
        ],
        language: p,
      );
    }
  }

  static List<Mix> genres(List<String> languages) {
    final p = _primary(languages);

    if (p == 'english') {
      return [
        Mix(
          id: 'hollywood_hits',
          title: 'Hollywood & Global Pop',
          subtitle: 'Billboard Hot 100 & Pop Giants',
          queries: ['taylor swift', 'the weeknd', 'billie eilish', 'dua lipa'],
          language: 'english',
        ),
        Mix(
          id: 'english_hiphop',
          title: 'Hip-Hop & Rap',
          subtitle: 'US & Global Rap Anthems',
          queries: ['drake', 'eminem', 'kendrick lamar', 'travis scott'],
          language: 'english',
        ),
        Mix(
          id: 'english_rock',
          title: 'Rock & Alternative',
          subtitle: 'Classics & Modern Stadium Rock',
          queries: ['imagine dragons', 'coldplay', 'linkin park', 'maroon 5'],
          language: 'english',
        ),
        Mix(
          id: 'english_rnb',
          title: 'R&B & Soul',
          subtitle: 'Smooth R&B & Vocal Hits',
          queries: ['bruno mars', 'the weeknd', 'rihanna', 'beyonce'],
          language: 'english',
        ),
        const Mix(id: 'lofi', title: 'Lo-Fi Focus', queries: ['lofi focus', 'lofi study']),
        const Mix(id: 'indie_pop', title: 'Indie & Acoustic', queries: ['prateek kuhad', 'alec benjamin', 'vance joy']),
      ];
    } else if (p == 'hindi') {
      return [
        Mix(
          id: 'bollywood',
          title: 'Bollywood Hits',
          subtitle: 'Latest Blockbuster Songs',
          queries: ['arijit singh', 'pritam', 'shreya ghoshal', 'badshah'],
          language: 'hindi',
        ),
        Mix(
          id: 'hindi_pop',
          title: 'Hindi Pop & Indie',
          subtitle: 'Modern Melodies & Acoustic',
          queries: ['anuv jain', 'darshan raval', 'jubin nautiyal', 'sachin-jigar'],
          language: 'hindi',
        ),
        Mix(
          id: 'punjabi_hits',
          title: 'Punjabi Hits',
          subtitle: 'High Energy Bhangra Pop',
          queries: ['diljit dosanjh', 'ap dhillon', 'karan aujla', 'sidhu moose wala'],
          language: 'punjabi',
        ),
        const Mix(
          id: 'hollywood_pop',
          title: 'Hollywood Pop',
          subtitle: 'English & Global Hits',
          queries: ['taylor swift', 'the weeknd', 'billie eilish', 'drake'],
          language: 'english',
        ),
        const Mix(id: 'lofi', title: 'Lo-Fi Beats', queries: ['lofi focus', 'lofi study']),
        Mix(
          id: 'retro_hindi',
          title: 'Retro Gold',
          subtitle: 'Timeless Classics',
          queries: ['kishore kumar', 'lata mangeshkar', 'rd burman', 'mohd rafi'],
          language: 'hindi',
        ),
      ];
    } else if (p == 'gujarati') {
      return [
        Mix(
          id: 'gujarati_hits',
          title: 'Gujarati Hits & Garba',
          subtitle: 'Folk, Garba & Movie Songs',
          queries: ['sachin-jigar gujarati', 'aditya gadhvi', 'kinjal dave', 'geeta rabari'],
          language: 'gujarati',
        ),
        Mix(
          id: 'bollywood_hits',
          title: 'Bollywood Hits',
          subtitle: 'Latest Blockbuster Songs',
          queries: ['arijit singh', 'pritam', 'shreya ghoshal'],
          language: 'hindi',
        ),
        const Mix(
          id: 'hollywood_pop',
          title: 'Hollywood Pop',
          subtitle: 'English & Global Hits',
          queries: ['taylor swift', 'the weeknd', 'billie eilish'],
          language: 'english',
        ),
        const Mix(id: 'lofi', title: 'Lo-Fi Beats', queries: ['lofi focus', 'lofi study']),
      ];
    } else {
      final labelStr = label(p);
      return [
        Mix(
          id: '${p}_hits',
          title: '$labelStr Hits',
          subtitle: 'Top Regional $labelStr Charters',
          queries: ['latest $p songs', '$p top hits'],
          language: p,
        ),
        const Mix(
          id: 'hollywood_pop',
          title: 'Hollywood Pop',
          subtitle: 'English & Global Hits',
          queries: ['taylor swift', 'the weeknd', 'billie eilish'],
          language: 'english',
        ),
        Mix(
          id: 'bollywood_hits',
          title: 'Bollywood Hits',
          subtitle: 'Latest Hindi Blockbusters',
          queries: ['arijit singh', 'pritam', 'shreya ghoshal'],
          language: 'hindi',
        ),
        const Mix(id: 'lofi', title: 'Lo-Fi Beats', queries: ['lofi focus', 'lofi study']),
      ];
    }
  }

  static List<String> popularArtists(List<String> languages) {
    final artists = MusicLanguages.topArtistsFor(languages);
    return artists.take(8).toList();
  }

  static String _primary(List<String> languages) =>
      languages.isEmpty ? 'english' : languages.first.toLowerCase();

  static String _secondary(List<String> languages) => languages.length > 1
      ? languages[1].toLowerCase()
      : _primary(languages);
}

extension MixLoading on MusicRepository {
  /// Runs each of the mix's queries, then interleaves the results
  /// (a1, b1, c1, a2, b2…) and drops duplicate songs.
  Future<List<Track>> mixTracks(Mix mix, {int total = 24}) async {
    final perQuery = (total / mix.queries.length).ceil() + 4;
    final results = await Future.wait(
      mix.queries.map((q) async {
        try {
          return await searchTracks(q, limit: perQuery);
        } catch (_) {
          return null;
        }
      }),
    );
    if (results.every((r) => r == null)) {
      throw Exception("Couldn't load ${mix.title}");
    }

    final wanted = mix.language?.toLowerCase();
    final lists = [
      for (final list in results.whereType<List<Track>>())
        if (wanted == null) list else _onlyLanguage(list, wanted),
    ];
    final seen = <String>{};
    final mixed = <Track>[];
    final longest = lists.fold(0, (m, l) => l.length > m ? l.length : m);
    for (var i = 0; i < longest && mixed.length < total; i++) {
      for (final list in lists) {
        if (i >= list.length) continue;
        final t = list[i];
        final key = '${t.title.toLowerCase()}|${t.artist.split(',').first}';
        if (seen.add(key)) mixed.add(t);
        if (mixed.length >= total) break;
      }
    }
    return mixed;
  }
}

/// Drops songs tagged with another language. Unknown languages stay, and the
/// original list comes back if filtering would leave almost nothing.
List<Track> _onlyLanguage(List<Track> tracks, String language) {
  final kept = [
    for (final t in tracks)
      if ((t.language ?? '').isEmpty || t.language!.toLowerCase() == language)
        t,
  ];
  return kept.length >= 3 ? kept : tracks;
}
