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
    try {
      return await primary.searchTracks(query, limit: limit);
    } catch (e) {
      debugPrint('Primary searchTracks failed ($query): $e');
      final q = query.toLowerCase();
      return _fallbackCatalogTracks()
          .where((t) =>
              t.title.toLowerCase().contains(q) ||
              t.artist.toLowerCase().contains(q))
          .take(limit)
          .toList();
    }
  }

  @override
  Future<List<ArtistSummary>> searchArtists(String query, {int limit = 10}) async {
    try {
      return await primary.searchArtists(query, limit: limit);
    } catch (e) {
      debugPrint('Primary searchArtists failed: $e');
      return [];
    }
  }

  @override
  Future<List<AlbumSummary>> searchAlbums(String query, {int limit = 10}) async {
    try {
      return await primary.searchAlbums(query, limit: limit);
    } catch (e) {
      debugPrint('Primary searchAlbums failed: $e');
      return [];
    }
  }

  @override
  Future<SearchSuggestions> searchSuggest(String query) async {
    try {
      return await primary.searchSuggest(query);
    } catch (e) {
      debugPrint('Primary searchSuggest failed: $e');
      return const SearchSuggestions();
    }
  }

  @override
  Future<ArtistSummary?> findArtist(String name) async {
    try {
      return await primary.findArtist(name);
    } catch (e) {
      debugPrint('Primary findArtist failed: $e');
      return null;
    }
  }

  @override
  Future<ArtistDetails> artist(String id) async {
    try {
      return await primary.artist(id);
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
