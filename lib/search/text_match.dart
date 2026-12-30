import 'dart:math' as math;

import '../data/models.dart';

/// Forgiving text comparison for search: case, punctuation, accents and small
/// typing mistakes do not matter.

final _notText = RegExp(r'[^\p{L}\p{N}\p{M}]+', unicode: true);

const _accents = {
  'á': 'a', 'à': 'a', 'â': 'a', 'ä': 'a', 'ã': 'a', 'å': 'a', //
  'é': 'e', 'è': 'e', 'ê': 'e', 'ë': 'e', //
  'í': 'i', 'ì': 'i', 'î': 'i', 'ï': 'i', //
  'ó': 'o', 'ò': 'o', 'ô': 'o', 'ö': 'o', 'õ': 'o', //
  'ú': 'u', 'ù': 'u', 'û': 'u', 'ü': 'u', //
  'ñ': 'n', 'ç': 'c', //
};

final _accented = RegExp('[${_accents.keys.join()}]');

/// Lowercase words separated by single spaces. Keeps every script, so a
/// Hindi or Gujarati query still has words to match.
String foldText(String text) => text
    .toLowerCase()
    .replaceAllMapped(_accented, (m) => _accents[m[0]]!)
    .replaceAll(_notText, ' ')
    .trim();

List<String> foldWords(String text) => [
  for (final w in foldText(text).split(' '))
    if (w.isNotEmpty) w,
];

/// Typing mistakes allowed for a word this long: none under four letters,
/// one up to seven, two after that. The usual search engine defaults.
int allowedTypos(int length) => length < 4
    ? 0
    : length < 8
    ? 1
    : 2;

/// Same text give or take [allowedTypos]. Spaces are ignored, so "arijitsingh"
/// matches "Arijit Singh".
bool closeMatch(String a, String b) {
  final x = foldText(a).replaceAll(' ', '');
  final y = foldText(b).replaceAll(' ', '');
  if (x.isEmpty || y.isEmpty) return false;
  if (x == y) return true;
  final allowed = allowedTypos(math.min(x.length, y.length));
  if (allowed == 0 || (x.length - y.length).abs() > allowed) return false;
  return _editDistance(x, y) <= allowed;
}

/// Share of [query] words found in [text], each allowing for typos. 0..1.
double wordCoverage(Iterable<String> query, Iterable<String> text) {
  var total = 0;
  var found = 0;
  for (final q in query) {
    total++;
    if (text.any((t) => t == q || closeMatch(t, q))) found++;
  }
  return total == 0 ? 0 : found / total;
}

/// Edits between two words, counting two swapped letters as one.
int _editDistance(String a, String b) {
  var beforePrevious = List<int>.filled(b.length + 1, 0);
  var previous = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final row = List<int>.filled(b.length + 1, i);
    for (var j = 1; j <= b.length; j++) {
      final same = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1);
      var best = math.min(
        math.min(previous[j] + 1, row[j - 1] + 1),
        previous[j - 1] + (same ? 0 : 1),
      );
      if (i > 1 &&
          j > 1 &&
          a.codeUnitAt(i - 1) == b.codeUnitAt(j - 2) &&
          a.codeUnitAt(i - 2) == b.codeUnitAt(j - 1)) {
        best = math.min(best, beforePrevious[j - 2] + 1);
      }
      row[j] = best;
    }
    beforePrevious = previous;
    previous = row;
  }
  return previous[b.length];
}

final _credits = RegExp(r'[,&/]');

/// Names credited on a song, as written.
List<String> creditedNames(Track track) => [
  for (final name in track.artist.split(_credits))
    if (name.trim().isNotEmpty) name.trim(),
];

/// Whether [track] credits this artist, by id or by exact name.
bool isCredited(Track track, {String id = '', required String name}) {
  if (id.isNotEmpty && track.artistId == id) return true;
  final wanted = foldText(name);
  if (wanted.isEmpty) return false;
  return foldText(track.artist) == wanted ||
      creditedNames(track).any((n) => foldText(n) == wanted);
}

/// The artist called [name], or null. A search for one artist also returns
/// joint credits ("Hariharan, Swarnalatha"), which are not a person to open.
ArtistSummary? artistNamed(String name, Iterable<ArtistSummary> hits) {
  final wanted = foldText(name);
  if (wanted.isEmpty) return null;
  for (final hit in hits) {
    if (foldText(hit.name) == wanted) return hit;
  }
  for (final hit in hits) {
    if (!hit.name.contains(',') && closeMatch(hit.name, name)) return hit;
  }
  return null;
}
