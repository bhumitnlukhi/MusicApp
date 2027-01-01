import 'dart:math' as math;

import '../data/models.dart';

/// Metadata similarity from fields the catalog actually returns.
/// There is no BPM, energy, or audio embedding in this app, so none is scored.
class ContentSimilarity {
  ContentSimilarity._();

  static final _token = RegExp(r"[a-z0-9]+");

  static Set<String> tokens(String text) =>
      _token.allMatches(text.toLowerCase()).map((m) => m.group(0)!).toSet();

  static String primaryArtist(Track track) =>
      track.artist.split(',').first.trim().toLowerCase();

  /// Every credited name, lowercase, in credit order.
  static List<String> creditedArtists(Track track) => [
    for (final name in track.artist.split(','))
      if (name.trim().isNotEmpty) name.trim().toLowerCase(),
  ];

  /// 0..1 similarity. Missing fields simply contribute nothing.
  static double between(Track a, Track b) {
    if (a.id.isNotEmpty && a.id == b.id) return 1;
    var score = 0.0;
    var weight = 0.0;

    void add(double w, double? value) {
      if (value == null) return;
      weight += w;
      score += w * value;
    }

    final artistA = primaryArtist(a);
    final artistB = primaryArtist(b);
    if (artistA.isNotEmpty && artistB.isNotEmpty) {
      add(
        0.34,
        artistA == artistB ? 1.0 : _jaccard(tokens(a.artist), tokens(b.artist)),
      );
    }
    if (a.artistId != null && b.artistId != null) {
      add(0.16, a.artistId == b.artistId ? 1.0 : 0.0);
    }
    if (a.albumId.isNotEmpty && b.albumId.isNotEmpty) {
      add(0.12, a.albumId == b.albumId ? 1.0 : 0.0);
    }
    // Prefer work tokens over raw titles so "Song (Lofi)" does not look like a
    // different song from "Song" when scoring radio candidates.
    add(0.14, _jaccard(_work(a).tokenSet, _work(b).tokenSet));
    if ((a.language ?? '').isNotEmpty && (b.language ?? '').isNotEmpty) {
      add(
        0.14,
        a.language!.toLowerCase() == b.language!.toLowerCase() ? 1.0 : 0.0,
      );
    }
    if (a.duration > Duration.zero && b.duration > Duration.zero) {
      final da = a.duration.inSeconds;
      final db = b.duration.inSeconds;
      final gap = (da - db).abs() / math.max(da, db);
      add(0.06, (1 - gap).clamp(0.0, 1.0));
    }
    if ((a.music ?? '').isNotEmpty && (b.music ?? '').isNotEmpty) {
      add(0.04, _jaccard(tokens(a.music!), tokens(b.music!)));
    }
    if (a.bpm != null && b.bpm != null && a.bpm! > 0 && b.bpm! > 0) {
      final gap = (a.bpm! - b.bpm!).abs() / math.max(a.bpm!, b.bpm!);
      add(0.04, (1 - gap).clamp(0.0, 1.0));
    }
    if (a.energy != null && b.energy != null) {
      final gap = (a.energy! - b.energy!).abs();
      add(0.04, (1 - gap).clamp(0.0, 1.0));
    }
    if (a.valence != null && b.valence != null) {
      final gap = (a.valence! - b.valence!).abs();
      add(0.04, (1 - gap).clamp(0.0, 1.0));
    }
    if ((a.moodTag ?? '').isNotEmpty || (b.moodTag ?? '').isNotEmpty) {
      add(0.06, a.inferredMood == b.inferredMood ? 1.0 : 0.0);
    }
    if (weight == 0) return 0;
    return (score / weight).clamp(0.0, 1.0);
  }

  /// Best similarity against a set of seed tracks. Empty seeds score 0.
  static double against(Track track, Iterable<Track> seeds) {
    var best = 0.0;
    for (final seed in seeds) {
      final s = between(track, seed);
      if (s > best) best = s;
    }
    return best;
  }

  static double _jaccard(Set<String> a, Set<String> b) {
    if (a.isEmpty || b.isEmpty) return 0;
    final inter = a.intersection(b).length;
    final union = a.union(b).length;
    return union == 0 ? 0 : inter / union;
  }
}

/// Duplicate versions: a title that matches after stripping common edition
/// suffixes, by an artist they share. Credits are listed in different orders
/// ("Mithoon, Arijit Singh" vs "Arijit Singh"), so any shared name counts.
bool sameRecording(Track a, Track b) {
  if (a.id.isNotEmpty && a.id == b.id) return true;
  if (workKey(a) != workKey(b)) return false;
  final artistsB = ContentSimilarity.creditedArtists(b);
  return ContentSimilarity.creditedArtists(a).any(artistsB.contains);
}

/// The same song even when another singer recorded it.
///
/// Catches packaging and credit noise the catalog adds to titles:
/// "Hanuman Chalisa", "Hanuman Chalisa (Lofi)", "Hanumanchalisa",
/// "Shri Hanuman Chalisa by Anup Jalota", "Hanuman Chalisa - Anup Jalota".
/// "Hanuman Ashtak" is a different work.
bool sameWork(Track a, Track b) {
  if (a.id.isNotEmpty && a.id == b.id) return true;
  final wa = _work(a);
  final wb = _work(b);
  if (wa.compact.isEmpty || wb.compact.isEmpty) return false;
  if (wa.compact == wb.compact) return true;
  if (_sameFormAndSubject(wa, wb)) return true;
  return _editionVariant(wa.compact, wb.compact);
}

/// True when titles are almost the same work even if [sameWork] is unsure.
/// Used to keep near-copies out of radio ranking as a soft penalty.
bool nearDuplicateTitle(Track a, Track b) {
  if (sameWork(a, b)) return true;
  final ka = spellingKey(a);
  if (ka.length >= 5 && ka == spellingKey(b)) return true;
  final ta = _work(a).tokenSet;
  final tb = _work(b).tokenSet;
  if (ta.isEmpty || tb.isEmpty) return false;
  // Sets this different in size can never reach the threshold.
  final small = ta.length < tb.length ? ta : tb;
  final large = ta.length < tb.length ? tb : ta;
  if (small.length / large.length < 0.85) return false;
  var inter = 0;
  for (final token in small) {
    if (large.contains(token)) inter++;
  }
  return inter / (ta.length + tb.length - inter) >= 0.85;
}

/// Everything duplicate detection needs from one title, worked out once.
///
/// Dedupe compares every candidate with every other one, so parsing the title
/// inside the comparison made a few hundred songs take seconds on the UI
/// thread. Entries live only as long as their [Track].
class _Work {
  _Work(Track track) : tokens = _parseWorkTokens(track) {
    tokenSet = tokens.toSet();
    joined = tokens.join(' ');
    compact = tokens.join();
    forms = tokens.where(_forms.contains).toSet();
    subject = forms.isEmpty
        ? compact
        : tokens.where((t) => !_forms.contains(t)).join();
  }

  final List<String> tokens;
  late final Set<String> tokenSet;
  late final String joined;
  late final String compact;
  late final Set<String> forms;
  late final String subject;
}

final _works = Expando<_Work>('track work');

_Work _work(Track track) => _works[track] ??= _Work(track);

/// A devotional form ("chalisa", "aarti"): many singers record the one work.
bool isTraditionalWork(Track track) => _work(track).forms.isNotEmpty;

final _repeated = RegExp(r'(.)\1+');

/// Work title with doubled letters folded, so "Jaa" and "Ja" compare equal.
String spellingKey(Track track) =>
    _work(track).compact.replaceAllMapped(_repeated, (m) => m[1]!);

/// Title tokens with packaging and credited artist names removed.
List<String> workTokens(Track track) => List.of(_work(track).tokens);

final _brackets = RegExp(r'\(.*?\)|\[.*?\]');
final _afterBar = RegExp(r'\s+[|\u2022]\s*.+$');
final _creditClause = RegExp(r'\s+\b(by|from|feat\.?|ft\.?|with)\b\s+.+$');
final _trailingPart = RegExp(r'^(.+?)\s+[-–—]\s+(.+)$');

List<String> _parseWorkTokens(Track track) {
  var t = track.title.toLowerCase();
  t = t.replaceAll(_brackets, ' ');
  t = t.replaceAll(_afterBar, ' ');
  t = _stripCreditClause(t);
  t = _stripTrailingArtist(t, track);
  t = t.replaceAll(_editionWords, ' ');
  final artists = ContentSimilarity.tokens(track.artist);
  return [
    for (final token in ContentSimilarity.tokens(t))
      if (!_honorifics.contains(token) && !artists.contains(token)) token,
  ];
}

/// Space-joined [workTokens], for maps and logs.
String workKey(Track track) => _work(track).joined;

/// Mood of a song, read from its title and album. Unknown means the title
/// does not say — most film songs — and those can follow anything except a
/// bhajan, which only belongs with other bhajans.
enum SongKind { devotional, romantic, party, sad, calm, unknown }

SongKind songKind(Track track) => textKind('${track.title} ${track.album}');

SongKind textKind(String text) {
  final tokens = ContentSimilarity.tokens(text);
  // "Om Jai Jagdish Hare" and "Hare Krishna Hare Rama" name no form, but two
  // words of a chant do not meet in an ordinary title.
  if (tokens.any(_devotional.contains) ||
      tokens.where(_chantWords.contains).length >= 2) {
    return SongKind.devotional;
  }
  if (tokens.any(_romantic.contains)) return SongKind.romantic;
  if (tokens.any(_party.contains)) return SongKind.party;
  if (tokens.any(_sad.contains)) return SongKind.sad;
  if (tokens.any(_calm.contains)) return SongKind.calm;
  return SongKind.unknown;
}

/// Whether anything in [track]'s title, album or credits points to devotion.
/// Looser than [songKind]: enough to let a song into a devotional queue, not
/// enough to call a queue devotional.
bool looksDevotional(Track track) =>
    songKind(track) == SongKind.devotional ||
    ContentSimilarity.tokens(
      '${track.title} ${track.album}',
    ).any(_chantWords.contains);

/// True when [other] would feel like the wrong kind of song after [seed].
///
/// A bhajan never follows a romantic, party, or ordinary film song. Two
/// named moods (romantic and party) do not mix. A title with no mood word
/// can still follow a bhajan — "Ram Siya Ram" does not say "bhajan".
bool songKindsConflict(Track seed, Track other) =>
    kindsConflict(songKind(seed), songKind(other));

bool kindsConflict(SongKind seed, SongKind other) {
  if (other == SongKind.devotional && seed != SongKind.devotional) return true;
  if (seed == SongKind.devotional &&
      other != SongKind.devotional &&
      other != SongKind.unknown) {
    return true;
  }
  if (seed != SongKind.unknown &&
      other != SongKind.unknown &&
      seed != other) {
    return true;
  }
  return false;
}

/// When a title is a form of a subject ("Hanuman Chalisa"), searches that
/// find sibling songs of the same kind. A bhajan search is only used when
/// the seed itself is a bhajan — never to fill a romantic or film queue.
List<String> siblingQueries(Track seed) {
  final list = workTokens(seed);
  if (list.isEmpty) return const [];
  final kind = songKind(seed);
  final subject = list
      .where((t) => !_forms.contains(t) && !_moodWords.contains(t))
      .join(' ');
  if (kind == SongKind.devotional) {
    if (subject.length < 3) return const [];
    final out = <String>[
      '$subject bhajan',
      subject,
      '$subject aarti',
      '$subject mantra',
    ];
    final artist = ContentSimilarity.primaryArtist(seed);
    if (artist.isNotEmpty) out.add('$artist bhajan');
    return out;
  }
  if (subject.length < 3) return const [];
  final out = <String>[subject];
  switch (kind) {
    case SongKind.romantic:
      out.add('$subject romantic songs');
    case SongKind.party:
      out.add('$subject party songs');
    case SongKind.sad:
      out.add('$subject sad songs');
    case SongKind.calm:
      out.add('$subject lofi songs');
    case SongKind.devotional:
    case SongKind.unknown:
      break;
  }
  return out;
}

String _stripCreditClause(String title) {
  var t = title;
  if (_creditClause.hasMatch(t)) {
    final left = t.replaceFirst(_creditClause, '').trim();
    if (ContentSimilarity.tokens(left).length >= 2) t = left;
  }
  return t;
}

/// "Title - Artist" / "Title – Artist" when the right side is the credited artist.
String _stripTrailingArtist(String title, Track track) {
  final match = _trailingPart.firstMatch(title);
  if (match == null) return title;
  final left = match.group(1)!.trim();
  final right = match.group(2)!.trim();
  if (ContentSimilarity.tokens(left).length < 2) return title;
  final rightTokens = ContentSimilarity.tokens(right);
  final artists = ContentSimilarity.tokens(track.artist);
  if (rightTokens.isEmpty || artists.isEmpty) return title;
  final overlap = rightTokens.intersection(artists);
  // Only strip when the right side is clearly the credited artist, not an album.
  if (overlap.length >= (rightTokens.length + 1) ~/ 2) return left;
  return title;
}

bool _sameFormAndSubject(_Work a, _Work b) =>
    a.subject.length >= 3 &&
    a.subject == b.subject &&
    a.forms.any(b.forms.contains);

const _honorifics = {'shri', 'sri', 'shree', 'the'};

const _forms = {
  'chalisa',
  'aarti',
  'aarati',
  'arti',
  'bhajan',
  'bhajans',
  'mantra',
  'mantras',
  'stotram',
  'stotra',
  'stuti',
  'ashtak',
  'ashtakam',
  'kavach',
  'paath',
  'path',
  'jaap',
  'jap',
  'naam',
  'kirtan',
  'vandana',
};

/// Form words that reliably mean a bhajan. Short ambiguous ones ("path",
/// "naam") stay in [_forms] for duplicate detection but do not set the mood.
const _devotional = {
  'chalisa',
  'aarti',
  'aarati',
  'arti',
  'bhajan',
  'bhajans',
  'mantra',
  'mantras',
  'stotram',
  'stotra',
  'stuti',
  'ashtak',
  'ashtakam',
  'kavach',
  'paath',
  'jaap',
  'kirtan',
  'vandana',
  'bhakti',
  'devotional',
  'shabad',
  'gurbani',
};

/// Names and calls heard in chants. One alone can be any film song.
const _chantWords = {
  'om', 'jai', 'hare', 'namah', 'namo', 'ram', 'rama', 'siya', 'krishna', //
  'govind', 'gopal', 'radhe', 'shyam', 'narayan', 'jagdish', 'shiv', 'shiva',
  'shambhu', 'mahadev', 'ganesh', 'ganesha', 'ganpati', 'hanuman', 'durga',
  'ambe', 'mata', 'lakshmi', 'sai', 'waheguru', 'satnam', 'bajrang',
  'bholenath', 'mahakal', 'achyutam', 'keshavam',
};

const _romantic = {
  'romantic',
  'romance',
  'love',
  'pyar',
  'pyaar',
  'ishq',
  'mohabbat',
  'valentine',
};

const _party = {'party', 'dance', 'bhangra', 'club', 'workout', 'edm'};

const _sad = {'sad', 'heartbreak', 'breakup', 'dard', 'judai', 'bewafa'};

const _calm = {'lofi', 'chill', 'acoustic', 'unplugged', 'ambient'};

const _moodWords = {..._romantic, ..._party, ..._sad, ..._calm};

final _editionWords = RegExp(
  r'\b(remix|remaster(ed)?|live|acoustic|version|edit|deluxe|lo-?fi|slowed|reverb|original|official|audio|video|lyrical|lyrics|lyric|full|hd|8d|unplugged|karaoke|instrumental|cover|female|male|reprise|theme|dhun|tune)\b',
);

/// "hanumanchalisa" inside "hanumanchalisadhun" after the extra word is an
/// edition the normalizer did not already remove.
bool _editionVariant(String a, String b) {
  if (a.length < 10 || b.length < 10) return false;
  final longer = a.length >= b.length ? a : b;
  final shorter = a.length >= b.length ? b : a;
  if (!longer.contains(shorter)) return false;
  final extra = longer.replaceFirst(shorter, '');
  return extra.isEmpty || _tailWords.contains(extra);
}

const _tailWords = {
  'dhun',
  'tune',
  'theme',
  'mix',
  'reprise',
  'cover',
  'lofi',
  'female',
  'male',
};
