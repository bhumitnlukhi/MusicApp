import 'dart:async';
import 'package:flutter/foundation.dart';

import 'models.dart';
import 'music_repository.dart';

/// Redundant MusicRepository wrapper that wraps a primary repository and
/// automatically fails over to fallback streams/catalogs if primary network fails.
class FallbackMediaRepository implements MusicRepository {
  FallbackMediaRepository({required this.primary});

  final MusicRepository primary;

  @override
  Future<HomeFeed> homeFeed(List<String> languages) async {
    try {
      return await primary.homeFeed(languages);
    } catch (e) {
      debugPrint('Primary homeFeed failed, using catalog fallback: $e');
      return HomeFeed(
        languages: languages,
        fetchedAt: DateTime.now(),
        tracks: _fallbackCatalogTracks(),
      );
    }
  }

  @override
  Future<List<Track>> searchTracks(String query, {int limit = 20}) async {
    final q = query.trim();
    if (q.isEmpty) return const [];

    List<Track> primaryTracks = const [];
    try {
      primaryTracks = await primary.searchTracks(q, limit: limit);
    } catch (e) {
      debugPrint('Primary searchTracks failed ($q): $e');
    }

    if (primaryTracks.length >= limit) return primaryTracks;

    final seenIds = {for (final t in primaryTracks) t.id};
    final merged = <Track>[...primaryTracks];

    // Tier 1: Try query variations ($query audio, $query song, cleaned query)
    for (final variant in [
      '$q audio',
      '$q song',
      q.replaceAll(RegExp(r'[^\w\s]'), ' ').replaceAll(RegExp(r'\s+'), ' ').trim()
    ]) {
      if (merged.length >= limit) break;
      if (variant.isNotEmpty && variant.toLowerCase() != q.toLowerCase()) {
        try {
          final tracks = await primary.searchTracks(variant, limit: limit);
          for (final t in tracks) {
            if (seenIds.add(t.id)) merged.add(t);
          }
        } catch (_) {}
      }
    }

    // Tier 2: Try autocomplete suggestions for tracks
    if (merged.length < 5) {
      try {
        final suggestions = await primary.searchSuggest(q);
        for (final s in suggestions.songs) {
          if (seenIds.add(s.id)) merged.add(s);
        }
      } catch (_) {}
    }

    // Tier 3: If query might match an artist, fetch artist's top tracks
    if (merged.length < 5) {
      try {
        final artists = await primary.searchArtists(q, limit: 2);
        for (final art in artists) {
          if (merged.length >= limit) break;
          if (art.name.isNotEmpty) {
            final artTracks = await primary.searchTracks('${art.name} hits', limit: 15);
            for (final t in artTracks) {
              if (seenIds.add(t.id)) merged.add(t);
            }
          }
        }
      } catch (_) {}
    }

    // Tier 4: Fallback local catalog tracks matching title or artist keywords
    if (merged.isEmpty) {
      final qLower = q.toLowerCase();
      final words = qLower.split(RegExp(r'\s+')).where((w) => w.length > 2).toList();
      final catalog = _fallbackCatalogTracks();
      for (final t in catalog) {
        final title = t.title.toLowerCase();
        final artist = t.artist.toLowerCase();
        final album = t.album.toLowerCase();
        final matches = title.contains(qLower) ||
            artist.contains(qLower) ||
            album.contains(qLower) ||
            words.any((w) => title.contains(w) || artist.contains(w));
        if (matches && seenIds.add(t.id)) {
          merged.add(t);
        }
      }
      if (merged.isEmpty) {
        merged.addAll(catalog);
      }
    }

    return merged.take(limit).toList();
  }

  @override
  Future<List<ArtistSummary>> searchArtists(String query, {int limit = 10}) async {
    final q = query.trim();
    if (q.isEmpty) return const [];

    List<ArtistSummary> artists = const [];
    try {
      artists = await primary.searchArtists(q, limit: limit);
    } catch (e) {
      debugPrint('Primary searchArtists failed ($q): $e');
    }

    if (artists.length >= limit) return artists;

    final seenKeys = {
      for (final a in artists)
        a.id.isNotEmpty ? a.id : a.name.toLowerCase()
    };
    final merged = <ArtistSummary>[...artists];

    // Tier 1: Try autocomplete suggestions for artists
    try {
      final suggestions = await primary.searchSuggest(q);
      for (final a in suggestions.artists) {
        final key = a.id.isNotEmpty ? a.id : a.name.toLowerCase();
        if (a.name.isNotEmpty && seenKeys.add(key)) {
          merged.add(a);
        }
      }
    } catch (_) {}

    // Tier 2: Extract artists from searchTracks(q) if primary artist search was sparse
    if (merged.length < 3) {
      try {
        final tracks = await primary.searchTracks(q, limit: 15);
        for (final t in tracks) {
          if (t.artist.isNotEmpty) {
            final artistNames = t.artist.split(RegExp(r'[,&/]'));
            for (final rawName in artistNames) {
              final name = rawName.trim();
              if (name.isEmpty) continue;
              final key = name.toLowerCase();
              if (seenKeys.add(key)) {
                merged.add(
                  ArtistSummary(
                    id: t.artistId ?? 'art_${name.hashCode}',
                    name: name,
                    imageUrl: t.imageUrl,
                  ),
                );
              }
            }
          }
        }
      } catch (_) {}
    }

    // Tier 3: Fallback catalog matching
    if (merged.isEmpty) {
      final qLower = q.toLowerCase();
      final catalog = _fallbackCatalogTracks();
      for (final t in catalog) {
        if (t.artist.toLowerCase().contains(qLower)) {
          final key = t.artist.toLowerCase();
          if (seenKeys.add(key)) {
            merged.add(
              ArtistSummary(
                id: 'fallback_art_${t.artist.hashCode}',
                name: t.artist,
                imageUrl: t.imageUrl,
              ),
            );
          }
        }
      }
    }

    return merged.take(limit).toList();
  }

  @override
  Future<List<AlbumSummary>> searchAlbums(String query, {int limit = 10}) async {
    final q = query.trim();
    if (q.isEmpty) return const [];

    List<AlbumSummary> albums = const [];
    try {
      albums = await primary.searchAlbums(q, limit: limit);
    } catch (e) {
      debugPrint('Primary searchAlbums failed ($q): $e');
    }

    if (albums.length >= limit) return albums;

    final seenKeys = {
      for (final a in albums)
        a.id.isNotEmpty ? a.id : a.title.toLowerCase()
    };
    final merged = <AlbumSummary>[...albums];

    // Tier 1: Try autocomplete suggestions for albums
    try {
      final suggestions = await primary.searchSuggest(q);
      for (final alb in suggestions.albums) {
        final key = alb.id.isNotEmpty ? alb.id : alb.title.toLowerCase();
        if (alb.title.isNotEmpty && seenKeys.add(key)) {
          merged.add(alb);
        }
      }
    } catch (_) {}

    // Tier 2: Extract albums from searchTracks(q)
    if (merged.length < 3) {
      try {
        final tracks = await primary.searchTracks(q, limit: 15);
        for (final t in tracks) {
          if (t.album.isNotEmpty) {
            final key = t.albumId.isNotEmpty ? t.albumId : t.album.toLowerCase();
            if (seenKeys.add(key)) {
              merged.add(
                AlbumSummary(
                  id: t.albumId.isNotEmpty ? t.albumId : 'alb_${t.album.hashCode}',
                  title: t.album,
                  artist: t.artist,
                  year: t.year ?? '2026',
                  imageUrl: t.imageUrl,
                ),
              );
            }
          }
        }
      } catch (_) {}
    }

    // Tier 3: Fallback catalog matching
    if (merged.isEmpty) {
      final qLower = q.toLowerCase();
      final catalog = _fallbackCatalogTracks();
      for (final t in catalog) {
        if (t.album.toLowerCase().contains(qLower)) {
          final key = t.album.toLowerCase();
          if (seenKeys.add(key)) {
            merged.add(
              AlbumSummary(
                id: 'fallback_alb_${t.album.hashCode}',
                title: t.album,
                artist: t.artist,
                year: '2026',
                imageUrl: t.imageUrl,
              ),
            );
          }
        }
      }
    }

    return merged.take(limit).toList();
  }

  @override
  Future<SearchSuggestions> searchSuggest(String query) async {
    final q = query.trim();
    if (q.isEmpty) return const SearchSuggestions();

    try {
      final res = await primary.searchSuggest(q);
      if (res.songs.isNotEmpty || res.artists.isNotEmpty || res.albums.isNotEmpty) {
        return res;
      }
    } catch (e) {
      debugPrint('Primary searchSuggest failed ($q): $e');
    }

    try {
      final (songs, artists, albums) = await (
        searchTracks(q, limit: 5),
        searchArtists(q, limit: 5),
        searchAlbums(q, limit: 5),
      ).wait;

      return SearchSuggestions(
        songs: songs,
        artists: artists,
        albums: albums,
        topQueries: [q],
      );
    } catch (_) {
      return const SearchSuggestions();
    }
  }

  @override
  Future<ArtistSummary?> findArtist(String name) async {
    final n = name.trim();
    if (n.isEmpty) return null;

    try {
      final res = await primary.findArtist(n);
      if (res != null && res.name.isNotEmpty) return res;
    } catch (e) {
      debugPrint('Primary findArtist failed ($n): $e');
    }

    final artists = await searchArtists(n, limit: 1);
    return artists.isEmpty ? null : artists.first;
  }

  @override
  Future<ArtistDetails> artist(String id) async {
    try {
      final details = await primary.artist(id);
      if (details.topTracks.length < 15 && details.summary.name.isNotEmpty) {
        try {
          final extra = await primary.searchTracks('${details.summary.name} hits', limit: 25);
          final merged = <Track>[...details.topTracks];
          final seen = {for (final t in details.topTracks) t.id};
          for (final e in extra) {
            if (seen.add(e.id)) merged.add(e);
          }
          return ArtistDetails(
            summary: details.summary,
            followers: details.followers,
            bio: details.bio,
            language: details.language,
            topTracks: merged,
            albums: details.albums,
          );
        } catch (_) {}
      }
      return details;
    } catch (e) {
      debugPrint('Primary artist failed: $e');
      return ArtistDetails(
        summary: ArtistSummary(id: id, name: 'Artist', imageUrl: ''),
        topTracks: _fallbackCatalogTracks(),
        albums: [],
      );
    }
  }

  @override
  Future<AlbumDetails> album(String id) async {
    try {
      return await primary.album(id);
    } catch (e) {
      debugPrint('Primary album failed: $e');
      return AlbumDetails(
        summary: AlbumSummary(
          id: id,
          title: 'Album',
          artist: 'Artist',
          imageUrl: '',
          year: '2026',
        ),
        tracks: _fallbackCatalogTracks(),
      );
    }
  }

  @override
  Future<PlaylistDetails> catalogPlaylist(String id, {List<String>? languages}) async {
    try {
      return await primary.catalogPlaylist(id, languages: languages);
    } catch (e) {
      debugPrint('Primary catalogPlaylist failed: $e');
      return PlaylistDetails(
        summary: PlaylistSummary(
          id: id,
          title: 'Featured Playlist',
          subtitle: 'Melofy Fallback',
          imageUrl: '',
        ),
        tracks: _fallbackCatalogTracks(),
      );
    }
  }

  @override
  Future<List<Track>> similarTracks(Track seed, {int limit = 20}) async {
    try {
      return await primary.similarTracks(seed, limit: limit);
    } catch (e) {
      debugPrint('Primary similarTracks failed: $e');
      return _fallbackCatalogTracks();
    }
  }

  @override
  Future<List<Track>> stationTracks(
    List<Track> seeds, {
    String? language,
    int limit = 20,
  }) async {
    try {
      return await primary.stationTracks(seeds, language: language, limit: limit);
    } catch (e) {
      debugPrint('Primary stationTracks failed: $e');
      return _fallbackCatalogTracks();
    }
  }

  @override
  Future<List<Track>> artistStation(
    String artistName, {
    String? language,
    int limit = 20,
  }) async {
    try {
      return await primary.artistStation(artistName, language: language, limit: limit);
    } catch (e) {
      debugPrint('Primary artistStation failed: $e');
      return _fallbackCatalogTracks();
    }
  }

  @override
  Future<List<Track>> moodTracks(
    String mood, {
    List<String>? languages,
    int limit = 20,
  }) async {
    try {
      return await primary.moodTracks(mood, languages: languages, limit: limit);
    } catch (e) {
      debugPrint('Primary moodTracks failed: $e');
      return _fallbackCatalogTracks();
    }
  }

  @override
  Future<List<Track>> refreshTracks(List<Track> tracks) async {
    try {
      return await primary.refreshTracks(tracks);
    } catch (e) {
      debugPrint('Primary refreshTracks failed: $e');
      return tracks;
    }
  }

  @override
  void clearCache() {
    primary.clearCache();
  }

  List<Track> _fallbackCatalogTracks() {
    return [
      const Track(
        id: 'fallback_1',
        title: 'Melofy Chill Horizon',
        artist: 'Melofy Essentials',
        album: 'Acoustic Sessions',
        albumId: 'fallback_alb_1',
        imageUrl: '',
        streamUrl: 'https://cdn.example.com/fallback/chill.mp3',
        duration: Duration(minutes: 3, seconds: 15),
      ),
      const Track(
        id: 'fallback_2',
        title: 'Neon Pulse Beat',
        artist: 'Melofy Electronic',
        album: 'Midnight Drives',
        albumId: 'fallback_alb_2',
        imageUrl: '',
        streamUrl: 'https://cdn.example.com/fallback/pulse.mp3',
        duration: Duration(minutes: 2, seconds: 48),
      ),
    ];
  }
}
