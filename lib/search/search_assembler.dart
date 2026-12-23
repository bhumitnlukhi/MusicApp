import '../data/models.dart';
import 'query_intent.dart';

enum TopResultType { track, artist, album }

class TopResult {
  const TopResult.track(this.track)
      : type = TopResultType.track,
        artist = null,
        album = null;

  const TopResult.artist(this.artist)
      : type = TopResultType.artist,
        track = null,
        album = null;

  const TopResult.album(this.album)
      : type = TopResultType.album,
        track = null,
        artist = null;

  final TopResultType type;
  final Track? track;
  final ArtistSummary? artist;
  final AlbumSummary? album;

  String get title => switch (type) {
        TopResultType.track => track?.title ?? '',
        TopResultType.artist => artist?.name ?? '',
        TopResultType.album => album?.title ?? '',
      };

  String get subtitle => switch (type) {
        TopResultType.track => '${track?.artist ?? ''} · Song',
        TopResultType.artist => 'Artist',
        TopResultType.album => '${album?.artist ?? ''} · Album',
      };

  String get imageUrl => switch (type) {
        TopResultType.track => track?.imageUrl ?? '',
        TopResultType.artist => artist?.imageUrl ?? '',
        TopResultType.album => album?.imageUrl ?? '',
      };
}

class SearchAssemblerResult {
  const SearchAssemblerResult({
    this.topResult,
    this.tracks = const [],
    this.artists = const [],
    this.albums = const [],
  });

  final TopResult? topResult;
  final List<Track> tracks;
  final List<ArtistSummary> artists;
  final List<AlbumSummary> albums;
}

class SearchAssembler {
  SearchAssembler._();

  static SearchAssemblerResult assemble({
    required String query,
    required List<Track> tracks,
    required List<ArtistSummary> artists,
    required List<AlbumSummary> albums,
    List<String>? listenerLanguages,
    List<String>? knownArtists,
  }) {
    final intent = QueryIntent.classify(
      query,
      listenerLanguages: listenerLanguages,
      knownArtists: knownArtists,
    );

    TopResult? topResult;

    // Pick top result based on intent
    if (intent.type == QueryIntentType.artist && artists.isNotEmpty) {
      topResult = TopResult.artist(artists.first);
    } else if (tracks.isNotEmpty) {
      topResult = TopResult.track(tracks.first);
    } else if (artists.isNotEmpty) {
      topResult = TopResult.artist(artists.first);
    } else if (albums.isNotEmpty) {
      topResult = TopResult.album(albums.first);
    }

    // Filter out top result from remaining lists so it's not duplicated
    final remainingTracks = <Track>[];
    for (final t in tracks) {
      if (topResult?.type == TopResultType.track && topResult?.track?.id == t.id) {
        continue;
      }
      remainingTracks.add(t);
    }

    final remainingArtists = <ArtistSummary>[];
    for (final a in artists) {
      if (topResult?.type == TopResultType.artist && topResult?.artist?.id == a.id) {
        continue;
      }
      remainingArtists.add(a);
    }

    final remainingAlbums = <AlbumSummary>[];
    for (final alb in albums) {
      if (topResult?.type == TopResultType.album && topResult?.album?.id == alb.id) {
        continue;
      }
      remainingAlbums.add(alb);
    }

    return SearchAssemblerResult(
      topResult: topResult,
      tracks: remainingTracks,
      artists: remainingArtists,
      albums: remainingAlbums,
    );
  }
}
