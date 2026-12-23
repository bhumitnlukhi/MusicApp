import 'dart:async';

import '../data/models.dart';
import '../data/music_repository.dart';
import 'ranker.dart';
import 'similarity.dart';

enum DiscoverySetting { familiar, balanced, discover }

class RadioPoolResult {
  const RadioPoolResult({
    required this.tracks,
    this.stationId,
    this.nextPage = 2,
  });

  final List<Track> tracks;
  final String? stationId;
  final int nextPage;
}

/// Candidate generation and radio pool management for Melofy Radio.
class RadioPool {
  RadioPool({
    required this.repository,
    Ranker? ranker,
  }) : ranker = ranker ?? const Ranker();

  final MusicRepository repository;
  final Ranker ranker;

  static const _editionKeywords = {
    'remix',
    'lofi',
    'slowed',
    'reverb',
    'karaoke',
    'instrumental',
    'cover',
    '8d',
    'female version',
    'male version',
    'unplugged',
    'reprise',
    'tribute',
    'acoustic',
    'speed',
    'slowed reverb',
    'bass boosted',
    'flip',
  };

  /// Generates a clean, original, language-true candidate pool for radio.
  Future<RadioPoolResult> fetchCandidates({
    required Track seed,
    List<String>? listenerLanguages,
    String? existingStationId,
    int page = 1,
    DiscoverySetting discoverySetting = DiscoverySetting.balanced,
    Set<String>? excludedIds,
  }) async {
    final pool = <Track>[];
    final seenIds = <String>{seed.id, ...?excludedIds};
    final seedLang = seed.language?.toLowerCase();
    String? activeStationId = existingStationId;

    bool isSeedEdition = _hasEditionKeyword(seed.title);

    bool acceptCandidate(Track track) {
      if (track.id.isEmpty || track.streamUrl.isEmpty) return false;
      if (!seenIds.add(track.id)) return false;
      if (sameWork(seed, track) || nearDuplicateTitle(seed, track)) return false;
      if (songKindsConflict(seed, track)) return false;

      // Originality filter: unless seed itself is an edition/lofi, drop edition candidates
      if (!isSeedEdition && _hasEditionKeyword(track.title)) {
        return false;
      }

      // Language filter: stay in seed language or listener languages
      final trackLang = track.language?.toLowerCase();
      if (seedLang != null && seedLang.isNotEmpty && trackLang != null && trackLang.isNotEmpty) {
        final allowedLangs = {
          seedLang,
          if (listenerLanguages != null) ...listenerLanguages.map((l) => l.toLowerCase()),
        };
        if (!allowedLangs.contains(trackLang)) {
          return false;
        }
      }

      return true;
    }

    // Step 1: Entity station fetch (Page 1 or existing station page)
    if (activeStationId == null || activeStationId.isEmpty) {
      final stationTracks = await _safe(
        () => repository.stationTracks(
          [seed],
          language: seedLang,
          limit: 20,
        ),
      );
      for (final t in stationTracks) {
        if (acceptCandidate(t)) pool.add(t);
      }
    }

    // Step 2: Artist Station (if pool < 20)
    if (pool.length < 20 && seed.artist.isNotEmpty) {
      final primaryArtist = seed.artist.split(',').first.trim();
      if (primaryArtist.isNotEmpty) {
        final artistTracks = await _safe(
          () => repository.artistStation(
            primaryArtist,
            language: seedLang,
            limit: 15,
          ),
        );
        for (final t in artistTracks) {
          if (acceptCandidate(t)) pool.add(t);
        }
      }
    }

    // Step 3: reco.getreco (if pool < 14)
    if (pool.length < 14) {
      final recos = await _safe(() => repository.similarTracks(seed, limit: 16));
      for (final t in recos) {
        if (acceptCandidate(t)) pool.add(t);
      }
    }

    // Step 4: Sibling / mood fallback queries (if pool < 14)
    // NEVER search raw seed title alone (would return covers/remixes)
    if (pool.length < 14) {
      final primaryArtist = seed.artist.split(',').first.trim();
      final queries = <String>[
        if (primaryArtist.isNotEmpty) primaryArtist,
        ...siblingQueries(seed),
        if (seedLang != null && seedLang.isNotEmpty) '$seedLang hits',
      ];

      for (final q in queries) {
        if (pool.length >= 24) break;
        final searchHits = await _safe(() => repository.searchTracks(q, limit: 10));
        for (final t in searchHits) {
          if (acceptCandidate(t)) pool.add(t);
        }
      }
    }

    return RadioPoolResult(
      tracks: pool,
      stationId: activeStationId,
      nextPage: page + 1,
    );
  }

  static bool _hasEditionKeyword(String title) {
    final lower = title.toLowerCase();
    for (final kw in _editionKeywords) {
      if (lower.contains(kw)) return true;
    }
    return false;
  }

  Future<List<Track>> _safe(Future<List<Track>> Function() load) async {
    try {
      return await load().timeout(const Duration(seconds: 7));
    } catch (_) {
      return const [];
    }
  }
}
