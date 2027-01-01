import 'dart:async';

import '../search/canonical_ranker.dart';
import '../search/text_match.dart';
import 'models.dart';
import 'music_repository.dart';

/// Wraps the primary repository and widens a search that found too little.
///
/// Failures are passed on, not covered up. Screens then offer Retry and Home
/// keeps its saved feed; made-up songs that cannot play helped neither.
class FallbackMediaRepository implements MusicRepository {
  FallbackMediaRepository({required this.primary});

  final MusicRepository primary;

  /// Fewer results than this and a search is worth widening.
  static const _sparse = 5;

  @override
  Future<HomeFeed> homeFeed(List<String> languages) =>
      primary.homeFeed(languages);

  @override
  Future<List<PlaylistSummary>> searchPlaylists(
    String query, {
    List<String>? languages,
    int limit = 20,
  }) => primary.searchPlaylists(query, languages: languages, limit: limit);

  @override
  Future<List<Track>> searchTracks(String query, {int limit = 20}) async {
    final q = query.trim();
    if (q.isEmpty) return const [];

    final found = await primary.searchTracks(q, limit: limit);
    if (found.length >= _sparse || found.length >= limit) return found;

    final merged = <Track>[...found];
    final seen = {for (final t in found) t.id};
    void addAll(Iterable<Track> tracks) {
      for (final t in tracks) {
        // Other versions of a song are already folded into the one shown.
        if (seen.add(t.id) && !merged.any((m) => CanonicalRanker.isVersionOf(m, t))) merged.add(t);
      }
    }

    final (more, suggested) = await (
      _orEmpty(() => primary.searchTracks('$q song', limit: limit)),
      _orEmpty(() async => (await primary.searchSuggest(q)).songs),
    ).wait;
    addAll(suggested);
    addAll(more);

    // The query may be an artist's name rather than a song's.
    if (merged.length < _sparse) {
      final artists = await _orEmpty(() => primary.searchArtists(q, limit: 3));
      final artist = artistNamed(q, artists);
      if (artist != null) {
        addAll(
          await _orEmpty(
            () => primary.searchTracks('${artist.name} hits', limit: 15),
          ),
        );
      }
    }
    return merged.take(limit).toList();
  }

  @override
  Future<List<ArtistSummary>> searchArtists(String query, {int limit = 10}) async {
    final q = query.trim();
    if (q.isEmpty) return const [];

    final artists = await primary.searchArtists(q, limit: limit);
    if (artists.isNotEmpty) return artists;

    // Only the first credit has an id in the catalog. The others cannot be
    // opened, so they are not offered.
    final tracks = await _orEmpty(() => primary.searchTracks(q, limit: 15));
    final words = foldWords(q);
    final seen = <String>{};
    return [
      for (final t in tracks)
        if ((t.artistId ?? '').isNotEmpty)
          if (creditedNames(t).firstOrNull case final String name)
            if (wordCoverage(words, foldWords(name)) > 0 &&
                seen.add(t.artistId!))
              ArtistSummary(id: t.artistId!, name: name, imageUrl: t.imageUrl),
    ].take(limit).toList();
  }

  @override
  Future<List<AlbumSummary>> searchAlbums(String query, {int limit = 10}) async {
    final q = query.trim();
    if (q.isEmpty) return const [];

    final albums = await primary.searchAlbums(q, limit: limit);
    if (albums.isNotEmpty) return albums;

    final tracks = await _orEmpty(() => primary.searchTracks(q, limit: 15));
    final seen = <String>{};
    return [
      for (final t in tracks)
        if (t.album.isNotEmpty && t.albumId.isNotEmpty && seen.add(t.albumId))
          AlbumSummary(
            id: t.albumId,
            title: t.album,
            artist: t.artist,
            year: t.year ?? '',
            imageUrl: t.imageUrl,
          ),
    ].take(limit).toList();
  }

  static Future<List<T>> _orEmpty<T>(Future<List<T>> Function() load) async {
    try {
      return await load();
    } catch (_) {
      // A widened search is a bonus on top of a search that worked.
      return const [];
    }
  }

  @override
  Future<SearchSuggestions> searchSuggest(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const SearchSuggestions();
    return primary.searchSuggest(q);
  }

  @override
  Future<ArtistSummary?> findArtist(String name) async {
    final n = name.trim();
    return n.isEmpty ? null : primary.findArtist(n);
  }

  @override
  Future<ArtistDetails> artist(String id) async {
    final details = await primary.artist(id);
    final name = details.summary.name;
    if (details.topTracks.length >= 15 || name.isEmpty) return details;

    final extra = await _orEmpty(
      () => primary.searchTracks('$name hits', limit: 25),
    );
    final seen = {for (final t in details.topTracks) t.id};
    return ArtistDetails(
      summary: details.summary,
      followers: details.followers,
      bio: details.bio,
      language: details.language,
      topTracks: [
        ...details.topTracks,
        for (final t in extra)
          if (isCredited(t, id: id, name: name) && seen.add(t.id)) t,
      ],
      albums: details.albums,
    );
  }

  @override
  Future<AlbumDetails> album(String id) => primary.album(id);

  @override
  Future<PlaylistDetails> catalogPlaylist(String id, {List<String>? languages}) =>
      primary.catalogPlaylist(id, languages: languages);

  @override
  Future<List<Track>> similarTracks(Track seed, {int limit = 20}) =>
      primary.similarTracks(seed, limit: limit);

  @override
  Future<List<Track>> stationTracks(
    List<Track> seeds, {
    String? language,
    int limit = 20,
  }) => primary.stationTracks(seeds, language: language, limit: limit);

  @override
  Future<List<Track>> artistStation(
    String artistName, {
    String? language,
    int limit = 20,
  }) => primary.artistStation(artistName, language: language, limit: limit);

  @override
  Future<List<Track>> moodTracks(
    String mood, {
    List<String>? languages,
    int limit = 20,
  }) => primary.moodTracks(mood, languages: languages, limit: limit);

  /// Playback asks for this right before a song. Old links may still work, so
  /// a failure here keeps them.
  @override
  Future<List<Track>> refreshTracks(List<Track> tracks) async {
    try {
      return await primary.refreshTracks(tracks);
    } catch (_) {
      return tracks;
    }
  }

  @override
  void clearCache() => primary.clearCache();
}
