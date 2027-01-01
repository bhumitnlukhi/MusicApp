import 'models.dart';

/// Everything the UI needs from a music catalog. Implement this again for
/// another provider and swap it in `main.dart`.
abstract class MusicRepository {
  Future<List<Track>> searchTracks(String query, {int limit = 20});
  Future<List<ArtistSummary>> searchArtists(String query, {int limit = 10});
  Future<List<AlbumSummary>> searchAlbums(String query, {int limit = 10});

  /// Search suggestions (songs, artists, albums, top queries) while typing.
  Future<SearchSuggestions> searchSuggest(String query) async =>
      const SearchSuggestions();

  /// Best match for an artist name, or null if nothing was found.
  Future<ArtistSummary?> findArtist(String name);

  Future<ArtistDetails> artist(String id);
  Future<AlbumDetails> album(String id);

  /// Fresh copies of [tracks]. Sources with expiring stream urls override
  /// this; everyone else plays [tracks] as they are.
  Future<List<Track>> refreshTracks(List<Track> tracks) async => tracks;

  /// Catalog home content for [languages] (most important first). Sources
  /// without a home feed return an empty one.
  Future<HomeFeed> homeFeed(List<String> languages);

  /// Catalog playlists found by name. Sources without playlists have none.
  Future<List<PlaylistSummary>> searchPlaylists(
    String query, {
    List<String>? languages,
    int limit = 20,
  }) async => const [];

  /// Editorial playlist (chart, editor pick) with its songs.
  Future<PlaylistDetails> catalogPlaylist(String id, {List<String>? languages});

  /// Songs the catalog itself considers similar to [seed].
  Future<List<Track>> similarTracks(Track seed, {int limit = 20});

  /// A radio queue grown from [seeds]. Sources without radio return nothing
  /// and callers fall back to search.
  Future<List<Track>> stationTracks(
    List<Track> seeds, {
    String? language,
    int limit = 20,
  });

  /// Songs in the style of [artistName], in [language] when the source can.
  Future<List<Track>> artistStation(
    String artistName, {
    String? language,
    int limit = 20,
  });

  /// Songs matching a specific mood or activity (e.g. 'happy', 'chill', 'romantic', 'workout', 'focus', 'party', 'sleep').
  Future<List<Track>> moodTracks(
    String mood, {
    List<String>? languages,
    int limit = 20,
  }) async => const [];

  /// Drop in-memory request caches. Safe no-op for sources without a cache.
  void clearCache() {}
}
