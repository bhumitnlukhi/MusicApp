/// Finds a song by how its name sounds, because Hinglish has no one spelling.
library;

import 'dart:math' as math;
import 'dart:typed_data';

import '../data/models.dart';
import '../search/canonical_ranker.dart';
import '../search/text_match.dart';
import 'devanagari.dart';

/// At or above this, and clearly ahead, a song plays at once.
const clearScore = 0.84;

/// How far the best song must be ahead of the next one.
const clearLead = 0.08;

/// Below this a song is not even offered.
const offerScore = 0.62;

const maxChoices = 3;

String _fold(String text) =>
    foldWords(text).map(latinWord).join(' ');

final _softC = RegExp('c(?=[eiy])');
final _doubled = RegExp(r'(.)\1+');
final _vowel = RegExp('[aeiou]');

String _wordKey(String word) {
  var w = word
      .replaceAll('ph', 'f')
      .replaceAll('ck', 'k')
      .replaceAll('chh', 'C')
      .replaceAll('ch', 'C')
      .replaceAll('sh', 's')
      .replaceAll('q', 'k')
      .replaceAll('w', 'v')
      .replaceAll('z', 'j')
      .replaceAll('x', 'ks')
      .replaceAll(_softC, 's')
      .replaceAll('c', 'k');
  if (w.length > 1) w = w[0] + w.substring(1).replaceAll('h', '');
  String single(String s) => s.replaceAllMapped(_doubled, (m) => m[1]!);
  w = single(w.replaceAll('ee', 'i').replaceAll('oo', 'u'));
  w = single(
    w
        .replaceAll('iy', 'i')
        .replaceAll('ey', 'e')
        .replaceAll('ay', 'e')
        .replaceAll('ai', 'e')
        .replaceAll('au', 'o'),
  );
  // A final "a" after a consonant is often not said: "pyara", "pyar".
  if (w.length > 3 && w.endsWith('a') && !_vowel.hasMatch(w[w.length - 2])) {
    w = w.substring(0, w.length - 1);
  }
  return w;
}

/// [text] spelled by sound, word by word.
String soundKey(String text) =>
    [for (final w in _fold(text).split(' ')) if (w.isNotEmpty) _wordKey(w)]
        .join(' ');

bool _isVowel(int c) =>
    c == 0x61 || c == 0x65 || c == 0x69 || c == 0x6F || c == 0x75;

const _r = 0x72, _d = 0x64;

// Reused for every comparison: a scan makes thousands of them.
var _previous = Int32List(64);
var _row = Int32List(64);

/// Edit distance where the mix ups of Indian names cost half: one vowel for
/// another, a vowel more or less, and "r" heard for "d". Counted in halves.
/// Gives up, with more than [most], once the answer cannot be that low.
double _distance(String a, String b, [double most = double.infinity]) {
  if (b.length >= _row.length) {
    _previous = Int32List(b.length + 1);
    _row = Int32List(b.length + 1);
  }
  var previous = _previous;
  var row = _row;
  previous[0] = 0;
  for (var j = 0; j < b.length; j++) {
    previous[j + 1] = previous[j] + (_isVowel(b.codeUnitAt(j)) ? 1 : 2);
  }
  final limit = most == double.infinity ? 1 << 30 : (most * 2).floor();
  for (var i = 0; i < a.length; i++) {
    final x = a.codeUnitAt(i);
    final vowel = _isVowel(x);
    final gap = vowel ? 1 : 2;
    var left = previous[0] + gap;
    row[0] = left;
    var lowest = left;
    for (var j = 0; j < b.length; j++) {
      final y = b.codeUnitAt(j);
      final yVowel = _isVowel(y);
      var swap = 2;
      if (x == y) {
        swap = 0;
      } else if (vowel && yVowel || (x == _r && y == _d) ||
          (x == _d && y == _r)) {
        swap = 1;
      }
      var cost = previous[j] + swap;
      final up = previous[j + 1] + gap;
      if (up < cost) cost = up;
      final across = left + (yVowel ? 1 : 2);
      if (across < cost) cost = across;
      row[j + 1] = left = cost;
      if (cost < lowest) lowest = cost;
    }
    if (lowest > limit) return lowest / 2;
    final swapped = previous;
    previous = row;
    row = swapped;
  }
  return previous[b.length] / 2;
}

/// A name, ready to be compared by sound many times.
class Sound {
  factory Sound(String text) {
    final fold = _fold(text);
    final key = soundKey(fold);
    return Sound._(
      fold,
      fold.replaceAll(' ', ''),
      key,
      key.replaceAll(' ', ''),
    );
  }

  Sound._(this.fold, this.joined, this.key, this.compact) : padded = ' $key ';

  final String fold;
  final String joined;
  final String key;

  /// [key] between spaces, to find whole words in it.
  final String padded;

  /// The sound key without word breaks.
  final String compact;
}

double _similarity(String x, String y, [double atLeast = 0]) {
  final longest = math.max(x.length, y.length);
  return 1 - _distance(x, y, (1 - atLeast) * longest + 0.5) / longest;
}

/// 0..1: how alike two whole phrases sound, wherever their words break.
double soundSimilarity(String a, String b) {
  final x = Sound(a).compact;
  final y = Sound(b).compact;
  if (x.isEmpty || y.isEmpty) return 0;
  return _similarity(x, y);
}

/// 0..1: how sure it is that [heard] means [name]. With [atLeast], a score
/// that cannot reach it may come back lower, which saves most of the work.
double soundScore(Sound heard, Sound name, {double atLeast = 0}) {
  if (heard.fold.isEmpty || name.fold.isEmpty) return 0;
  if (heard.fold == name.fold) return 1;
  // Run together or split up: "tumhiho".
  if (heard.joined == name.joined) return 0.98;
  final x = heard.compact;
  final y = name.compact;
  if (x == y) return 0.97;
  // A short word one letter off is another word.
  if (math.min(x.length, y.length) <= 4 &&
      !name.key.startsWith('${heard.key} ')) {
    return 0;
  }
  // Only part of a long title was said.
  final part = x.length >= 4 && name.padded.contains(heard.padded)
      ? 0.7 + 0.15 * x.length / y.length
      : 0.0;
  // Each letter too many costs at least half.
  final longest = math.max(x.length, y.length);
  if (1 - (x.length - y.length).abs() / 2 / longest < atLeast) return part;
  return math.max(_similarity(x, y, atLeast), part).clamp(0.0, 0.95);
}

/// [soundScore] of two names written out.
double nameScore(String heard, String name) =>
    soundScore(Sound(heard), Sound(name));

final _brackets = RegExp(r'\(.*?\)|\[.*?\]');

double _titleScore(Sound heard, Track track) {
  final clean = CanonicalRanker.cleanTrackTitle(track.title);
  final score = soundScore(heard, Sound(clean));
  final bare = clean.replaceAll(_brackets, ' ');
  return bare == clean
      ? score
      : math.max(score, soundScore(heard, Sound(bare)));
}

/// What was heard, built once for a whole search.
typedef _Heard = ({Sound whole, Sound? title, Sound? singer});

_Heard _hear(String heard) {
  // "kesariya by arijit singh", unless "by" is part of the title itself.
  final by = heard.lastIndexOf(' by ');
  return (
    whole: Sound(heard),
    title: by > 0 ? Sound(heard.substring(0, by)) : null,
    singer: by > 0 ? Sound(heard.substring(by + 4)) : null,
  );
}

double _songScore(_Heard heard, Track track) {
  var score = _titleScore(heard.whole, track);
  if (heard.title != null) {
    final title = _titleScore(heard.title!, track);
    final sung = creditedNames(
      track,
    ).any((n) => soundScore(heard.singer!, Sound(n)) >= 0.8);
    score = math.max(score, sung ? title : title * 0.7);
  }
  return score;
}

/// What a name led to: one song to play, some to choose from, or nothing.
class SongMatch {
  const SongMatch({
    this.best,
    this.choices = const [],
    this.others = const [],
    this.confidence = 0,
  });

  final Track? best;

  /// Best first, filled when no song is clearly right.
  final List<Track> choices;

  /// The next closest songs after [best], for "Not this one".
  final List<Track> others;
  final double confidence;

  @override
  String toString() =>
      'SongMatch(best: ${best?.title}, confidence: $confidence, '
      'choices: ${[for (final t in choices) t.title]})';
}

/// Matches [heard] against [tracks]. Earlier tracks win ties, so pass the
/// listener's own songs first.
SongMatch matchSongs(String heard, Iterable<Track> tracks) {
  final scored = <({Track track, double score, int order})>[];
  var order = 0;
  final said = _hear(heard);
  for (final track in tracks) {
    final score = _songScore(said, track);
    if (score >= 0.5) {
      scored.add((track: track, score: score, order: order++));
    }
  }
  int edition(Track t) => CanonicalRanker.isEdition(t) ? 1 : 0;
  scored.sort((a, b) {
    var by = b.score.compareTo(a.score);
    if (by == 0) by = edition(a.track) - edition(b.track);
    if (by == 0) {
      by = (b.track.playCount ?? 0).compareTo(a.track.playCount ?? 0);
    }
    return by != 0 ? by : a.order - b.order;
  });

  final songs = <({Track track, double score, int order})>[];
  for (final s in scored) {
    if (songs.any((k) => CanonicalRanker.isVersionOf(k.track, s.track))) {
      continue;
    }
    songs.add(s);
  }
  if (songs.isEmpty || songs.first.score < offerScore) return const SongMatch();

  final top = songs.first;
  final second = songs.length > 1 ? songs[1] : null;
  final popular = second != null &&
      (second.track.playCount ?? 0) > 0 &&
      (top.track.playCount ?? 0) >= 5 * second.track.playCount!;
  final clear = top.score >= clearScore &&
      (second == null || top.score - second.score >= clearLead || popular);

  if (clear) {
    return SongMatch(
      best: top.track,
      others: [for (final s in songs.skip(1).take(maxChoices)) s.track],
      confidence: top.score,
    );
  }
  final floor = math.max(offerScore, top.score - 0.2);
  return SongMatch(
    choices: [
      for (final s in songs.where((s) => s.score >= floor).take(maxChoices))
        s.track,
    ],
    confidence: top.score,
  );
}
