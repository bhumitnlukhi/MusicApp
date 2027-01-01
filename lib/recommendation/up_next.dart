import '../data/models.dart';
import 'ranker.dart';
import 'similarity.dart';

/// Orders a "play this next" list the way YouTube Music / Spotify radio does.
///
/// The seed stays out. Other releases of that same song stay out, whoever
/// sings them. What remains is woven so the seed's singer and related songs
/// lead, other artists fill gaps, and no single artist floods the queue.
class UpNext {
  UpNext._();

  static List<Track> pick({
    required Track seed,
    required List<Track> pool,
    int limit = 10,
    /// Already-heard songs (listening history). They stay out of Next.
    List<Track> avoid = const [],
    /// The song the session started from. Next must suit it too.
    Track? anchor,
  }) {
    if (limit <= 0 || pool.isEmpty) return const [];
    // Barely played songs only fill the places better ones leave.
    final low = [for (final t in pool) if (_barelyPlayed(t)) t];
    if (low.isNotEmpty && low.length < pool.length) {
      final best = pick(
        seed: seed,
        pool: [for (final t in pool) if (!_barelyPlayed(t)) t],
        limit: limit,
        avoid: avoid,
        anchor: anchor,
      );
      if (best.length >= limit) return best;
      return [
        ...best,
        ...pick(
          seed: seed,
          pool: low,
          limit: limit - best.length,
          avoid: [...avoid, ...best],
          anchor: anchor,
        ),
      ];
    }
    final seedArtist = ContentSimilarity.primaryArtist(seed);
    final artistBucket = <Track>[];
    final relatedBucket = <Track>[];
    final otherBucket = <Track>[];
    final seenIds = <String>{
      if (seed.id.isNotEmpty) seed.id,
      for (final t in avoid)
        if (t.id.isNotEmpty) t.id,
    };
    final seenWorks = <String>{
      spellingKey(seed),
      for (final t in avoid) spellingKey(t),
    };

    for (final track in pool) {
      if (track.id.isEmpty || track.streamUrl.isEmpty) continue;
      if (!seenIds.add(track.id)) continue;
      if (sameWork(seed, track) || nearDuplicateTitle(seed, track)) continue;
      // A bhajan does not belong after a romantic song, or the other way around.
      if (songKindsConflict(seed, track)) continue;
      if (_extendsTitle(seed, track)) continue;
      if (anchor != null &&
          (songKindsConflict(anchor, track) ||
              nearDuplicateTitle(anchor, track) ||
              _extendsTitle(anchor, track))) {
        continue;
      }
      if (avoid.any(
        (past) => sameWork(past, track) || nearDuplicateTitle(past, track),
      )) {
        continue;
      }
      final compact = spellingKey(track);
      if (compact.isNotEmpty && !seenWorks.add(compact)) continue;
      if (otherBucket.any((q) => sameWork(q, track)) ||
          relatedBucket.any((q) => sameWork(q, track)) ||
          artistBucket.any((q) => sameWork(q, track))) {
        continue;
      }
      final artist = ContentSimilarity.primaryArtist(track);
      if (artist.isNotEmpty && artist == seedArtist) {
        artistBucket.add(track);
      } else if (_relatedPattern(seed, track)) {
        relatedBucket.add(track);
      } else {
        otherBucket.add(track);
      }
    }

    final order = {for (var i = 0; i < pool.length; i++) pool[i].id: i};
    int byPool(Track a, Track b) =>
        (order[a.id] ?? 0).compareTo(order[b.id] ?? 0);
    artistBucket.sort(byPool);
    relatedBucket.sort((a, b) {
      final byOverlap = _titleOverlap(
        seed,
        b,
      ).compareTo(_titleOverlap(seed, a));
      if (byOverlap != 0) return byOverlap;
      return byPool(a, b);
    });
    otherBucket.sort(byPool);

    // Seed artist can lead a bit; every other artist stays rare so the
    // queue feels like radio discovery, not one discography dump.
    final onlyArtist = relatedBucket.isEmpty && otherBucket.isEmpty;
    final seedArtistCap = onlyArtist ? limit : 3;
    const otherArtistCap = 2;
    final counts = <String, int>{};
    // A singer is often credited after the composer. Counted anywhere, they
    // hold less than half of the queue while there are other songs.
    final credited = <String, int>{};
    final creditCap = limit ~/ 2 - 1;
    var capCredits = creditCap >= 3;
    final out = <Track>[];
    var a = 0, r = 0, o = 0;

    bool underCap(Track track) {
      if (capCredits &&
          ContentSimilarity.creditedArtists(
            track,
          ).any((name) => (credited[name] ?? 0) >= creditCap)) {
        return false;
      }
      final artist = ContentSimilarity.primaryArtist(track);
      if (artist.isEmpty) return true;
      final used = counts[artist] ?? 0;
      final cap = artist == seedArtist ? seedArtistCap : otherArtistCap;
      return used < cap;
    }

    bool pull(List<Track> bucket, void Function(int) setIndex, int index) {
      while (index < bucket.length) {
        final track = bucket[index++];
        setIndex(index);
        if (out.contains(track) || !underCap(track)) continue;
        out.add(track);
        for (final name in ContentSimilarity.creditedArtists(track)) {
          credited[name] = (credited[name] ?? 0) + 1;
        }
        final artist = ContentSimilarity.primaryArtist(track);
        if (artist.isNotEmpty) {
          counts[artist] = (counts[artist] ?? 0) + 1;
        }
        return true;
      }
      setIndex(index);
      return false;
    }

    // Weave: seed-artist → related → other → repeat (YouTube-style diversity).
    while (out.length < limit) {
      final before = out.length;
      pull(artistBucket, (i) => a = i, a);
      if (out.length >= limit) break;
      pull(relatedBucket, (i) => r = i, r);
      if (out.length >= limit) break;
      pull(otherBucket, (i) => o = i, o);
      if (out.length == before) {
        if (!capCredits) break;
        // Rather the same singer again than a short queue.
        capCredits = false;
        a = r = o = 0;
      }
    }
    return out;
  }

  /// Sibling pattern: shares a subject token (Hanuman) but is not the same work.
  static bool _relatedPattern(Track seed, Track track) {
    final a = workTokens(seed).toSet();
    final b = workTokens(track).toSet();
    if (a.isEmpty || b.isEmpty) return false;
    final shared = a.intersection(b);
    if (shared.isEmpty) return false;
    // Sharing only a form word ("bhajan") is not related.
    if (shared.every(_isForm)) return false;
    return true;
  }

  static double _titleOverlap(Track seed, Track track) {
    final a = workTokens(seed).toSet();
    final b = workTokens(track).toSet();
    if (a.isEmpty || b.isEmpty) return 0;
    final inter = a.intersection(b).length;
    final union = a.union(b).length;
    return union == 0 ? 0 : inter / union;
  }

  /// "Lag Ja Gale Se Phir" after "Lag Jaa Gale": the same tune again.
  static bool _extendsTitle(Track seed, Track track) {
    final words = workTokens(seed).length;
    final extra = workTokens(track).length - words;
    return words >= 3 &&
        extra > 0 &&
        extra <= 2 &&
        spellingKey(track).startsWith(spellingKey(seed));
  }

  static bool _barelyPlayed(Track track) =>
      (track.playCount ?? Ranker.fewPlays) < Ranker.fewPlays;

  static bool _isForm(String token) => const {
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
  }.contains(token);
}
