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
    add(0.14, _jaccard(tokens(a.title), tokens(b.title)));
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
  if (_bareTitle(a.title) != _bareTitle(b.title)) return false;
  final artistsA = _artistNames(a);
  final artistsB = _artistNames(b);
  if (artistsA.isEmpty || artistsB.isEmpty) return false;
  return artistsA.intersection(artistsB).isNotEmpty;
}

Set<String> _artistNames(Track track) => {
  for (final name in track.artist.split(','))
    if (name.trim().isNotEmpty) name.trim().toLowerCase(),
};

String _bareTitle(String title) {
  var t = title.toLowerCase();
  t = t.replaceAll(RegExp(r'\(.*?\)|\[.*?\]'), ' ');
  t = t.replaceAll(
    RegExp(r'\b(remix|remaster(ed)?|live|acoustic|version|edit|deluxe)\b'),
    ' ',
  );
  return ContentSimilarity.tokens(t).join(' ');
}
