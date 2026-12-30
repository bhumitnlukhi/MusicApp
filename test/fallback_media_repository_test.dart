import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/fallback_media_repository.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/data/music_repository.dart';

class _FailingRepo implements MusicRepository {
  @override
  Future<HomeFeed> homeFeed(List<String> languages) async {
    throw Exception('Network 503 Service Unavailable');
  }

  @override
  Future<List<Track>> searchTracks(String query, {int limit = 20}) async {
    throw Exception('404 Stream Not Found');
  }

  @override
  Future<ArtistDetails> artist(String id) async {
    throw Exception('Error');
  }

  @override
  Future<AlbumDetails> album(String id) async {
    throw Exception('Error');
  }

  @override
  Future<List<AlbumSummary>> searchAlbums(String query, {int limit = 10}) async {
    throw Exception('Error');
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);

  @override
  Future<List<ArtistSummary>> searchArtists(String query, {int limit = 10}) async {
    throw Exception('Error');
  }

  @override
  Future<ArtistSummary?> findArtist(String name) async {
    throw Exception('Error');
  }

  @override
  Future<PlaylistDetails> catalogPlaylist(String id, {List<String>? languages}) async {
    throw Exception('Error');
  }

  @override
  Future<List<Track>> similarTracks(Track seed, {int limit = 20}) async {
    throw Exception('Error');
  }

  @override
  Future<List<Track>> stationTracks(List<Track> seeds, {String? language, int limit = 20}) async {
    throw Exception('Error');
  }

  @override
  Future<List<Track>> artistStation(String artistName, {String? language, int limit = 20}) async {
    throw Exception('Error');
  }

  @override
  Future<List<Track>> refreshTracks(List<Track> tracks) async {
    throw Exception('Error');
  }

  @override
  void clearCache() {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('FallbackMediaRepository handles homeFeed primary failure with fallback', () async {
    final fallbackRepo = FallbackMediaRepository(primary: _FailingRepo());

    final feed = await fallbackRepo.homeFeed(['hindi', 'english']);
    expect(feed.tracks, isNotEmpty);
  });

  test('FallbackMediaRepository handles searchTracks failure with fallback tracks', () async {
    final fallbackRepo = FallbackMediaRepository(primary: _FailingRepo());

    final tracks = await fallbackRepo.searchTracks('Melofy');
    expect(tracks, isNotEmpty);
    expect(tracks.first.id.startsWith('fallback_'), isTrue);
  });

  test('FallbackMediaRepository handles searchArtists failure with fallback artists', () async {
    final fallbackRepo = FallbackMediaRepository(primary: _FailingRepo());

    final artists = await fallbackRepo.searchArtists('Melofy');
    expect(artists, isNotEmpty);
  });

  test('FallbackMediaRepository handles searchAlbums failure with fallback albums', () async {
    final fallbackRepo = FallbackMediaRepository(primary: _FailingRepo());

    final albums = await fallbackRepo.searchAlbums('Acoustic');
    expect(albums, isNotEmpty);
  });
}
