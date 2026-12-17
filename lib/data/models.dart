/// Plain app models. The UI only ever sees these — never the raw API types —
/// so the data source can be swapped (Cloud, Local, Stream) without
/// touching any screen.
library;

class Track {
  const Track({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.albumId,
    required this.imageUrl,
    required this.streamUrl,
    required this.duration,
    this.artistId,
    this.playCount,
    this.fetchedAt,
    this.language,
    this.year,
    this.music,
  });

  final String id;
  final String title;
  final String artist;
  final String album;
  final String albumId;
  final String imageUrl;
  final String streamUrl;
  final Duration duration;

  /// First primary artist's id, used for "Go to artist".
  final String? artistId;
  final int? playCount;

  /// When this track's [streamUrl] was last issued. Saved songs and history
  /// keep the url, which expires, so playback refreshes anything older than
  /// [_freshFor].
  final DateTime? fetchedAt;

  /// Language reported by the catalog, when the source provides one.
  /// Null means unknown — recommenders must not invent a language.
  final String? language;

  /// Release year from the catalog, when present.
  final String? year;

  /// Composer / music credit from the catalog, when present.
  final String? music;

  static const _freshFor = Duration(minutes: 30);

  /// Cloud urls go stale. Local files and freshly loaded songs do not.
  bool get needsFreshUrl {
    if (id.startsWith('local_')) return false;
    final scheme = Uri.tryParse(streamUrl)?.scheme;
    if (scheme != 'http' && scheme != 'https') return false;
    final at = fetchedAt;
    if (at == null) return true;
    return DateTime.now().difference(at) > _freshFor;
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'album': album,
    'albumId': albumId,
    'imageUrl': imageUrl,
    'streamUrl': streamUrl,
    'duration': duration.inSeconds,
    'artistId': artistId,
    'playCount': playCount,
    'fetchedAt': fetchedAt?.millisecondsSinceEpoch,
    'language': language,
    'year': year,
    'music': music,
  };

  factory Track.fromJson(Map<String, dynamic> json) => Track(
    id: json['id'] as String,
    title: json['title'] as String,
    artist: json['artist'] as String,
    album: json['album'] as String,
    albumId: json['albumId'] as String,
    imageUrl: json['imageUrl'] as String,
    streamUrl: json['streamUrl'] as String,
    duration: Duration(seconds: json['duration'] as int),
    artistId: json['artistId'] as String?,
    playCount: json['playCount'] as int?,
    fetchedAt: json['fetchedAt'] is int
        ? DateTime.fromMillisecondsSinceEpoch(json['fetchedAt'] as int)
        : null,
    language: json['language'] as String?,
    year: json['year'] as String?,
    music: json['music'] as String?,
  );
}

class ArtistSummary {
  const ArtistSummary({
    required this.id,
    required this.name,
    required this.imageUrl,
  });

  final String id;
  final String name;
  final String imageUrl;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'imageUrl': imageUrl,
  };

  factory ArtistSummary.fromJson(Map<String, dynamic> json) => ArtistSummary(
    id: json['id'] as String,
    name: json['name'] as String,
    imageUrl: json['imageUrl'] as String,
  );
}

class ArtistDetails {
  const ArtistDetails({
    required this.summary,
    required this.topTracks,
    required this.albums,
    this.followers,
    this.bio,
    this.language,
  });

  final ArtistSummary summary;
  final List<Track> topTracks;
  final List<AlbumSummary> albums;
  final int? followers;
  final String? bio;
  final String? language;
}

class AlbumSummary {
  const AlbumSummary({
    required this.id,
    required this.title,
    required this.artist,
    required this.year,
    required this.imageUrl,
  });

  final String id;
  final String title;
  final String artist;
  final String year;
  final String imageUrl;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'artist': artist,
    'year': year,
    'imageUrl': imageUrl,
  };

  factory AlbumSummary.fromJson(Map<String, dynamic> json) => AlbumSummary(
    id: json['id'] as String,
    title: json['title'] as String,
    artist: json['artist'] as String,
    year: json['year'] as String,
    imageUrl: json['imageUrl'] as String,
  );
}

class AlbumDetails {
  const AlbumDetails({required this.summary, required this.tracks});

  final AlbumSummary summary;
  final List<Track> tracks;
}

/// An editorial playlist from the catalog (charts, editor picks). Not the
/// same thing as a [UserPlaylist].
class PlaylistSummary {
  const PlaylistSummary({
    required this.id,
    required this.title,
    required this.imageUrl,
    this.subtitle = '',
    this.count,
  });

  final String id;
  final String title;
  final String imageUrl;
  final String subtitle;
  final int? count;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'imageUrl': imageUrl,
    'subtitle': subtitle,
    'count': count,
  };

  factory PlaylistSummary.fromJson(Map<String, dynamic> json) =>
      PlaylistSummary(
        id: json['id'] as String,
        title: json['title'] as String,
        imageUrl: json['imageUrl'] as String? ?? '',
        subtitle: json['subtitle'] as String? ?? '',
        count: json['count'] as int?,
      );
}

class PlaylistDetails {
  const PlaylistDetails({required this.summary, required this.tracks});

  final PlaylistSummary summary;
  final List<Track> tracks;
}

/// Catalog home content for a set of languages. Every list can be empty.
class HomeFeed {
  const HomeFeed({
    required this.languages,
    required this.fetchedAt,
    this.tracks = const [],
    this.albums = const [],
    this.charts = const [],
    this.playlists = const [],
    this.artists = const [],
  });

  /// Languages the feed was requested for, most important first.
  final List<String> languages;
  final DateTime fetchedAt;

  /// Trending and new songs.
  final List<Track> tracks;
  final List<AlbumSummary> albums;
  final List<PlaylistSummary> charts;
  final List<PlaylistSummary> playlists;
  final List<ArtistSummary> artists;

  bool get isEmpty =>
      tracks.isEmpty &&
      albums.isEmpty &&
      charts.isEmpty &&
      playlists.isEmpty &&
      artists.isEmpty;

  Map<String, dynamic> toJson() => {
    'languages': languages,
    'fetchedAt': fetchedAt.millisecondsSinceEpoch,
    'tracks': tracks.map((t) => t.toJson()).toList(),
    'albums': albums.map((a) => a.toJson()).toList(),
    'charts': charts.map((p) => p.toJson()).toList(),
    'playlists': playlists.map((p) => p.toJson()).toList(),
    'artists': artists.map((a) => a.toJson()).toList(),
  };

  factory HomeFeed.fromJson(Map<String, dynamic> json) {
    List<T> list<T>(String key, T Function(Map<String, dynamic>) f) => [
      for (final item in (json[key] as List? ?? const []))
        f(item as Map<String, dynamic>),
    ];
    return HomeFeed(
      languages: [
        for (final l in (json['languages'] as List? ?? const [])) l as String,
      ],
      fetchedAt: DateTime.fromMillisecondsSinceEpoch(
        json['fetchedAt'] as int? ?? 0,
      ),
      tracks: list('tracks', Track.fromJson),
      albums: list('albums', AlbumSummary.fromJson),
      charts: list('charts', PlaylistSummary.fromJson),
      playlists: list('playlists', PlaylistSummary.fromJson),
      artists: list('artists', ArtistSummary.fromJson),
    );
  }
}

/// A curated playlist built from a few search queries whose results are
/// interleaved. Mix search mostly matches song titles and artist names.
class Mix {
  const Mix({
    required this.id,
    required this.title,
    required this.queries,
    this.subtitle = '',
    this.language,
  });

  final String id;
  final String title;
  final List<String> queries;
  final String subtitle;

  /// When set, songs the catalog tags with a different language are dropped.
  final String? language;
}

class UserPlaylist {
  const UserPlaylist({
    required this.id,
    required this.name,
    required this.tracks,
  });

  final String id;
  final String name;
  final List<Track> tracks;

  UserPlaylist copyWith({String? name, List<Track>? tracks}) => UserPlaylist(
    id: id,
    name: name ?? this.name,
    tracks: tracks ?? this.tracks,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'tracks': tracks.map((t) => t.toJson()).toList(),
  };

  factory UserPlaylist.fromJson(Map<String, dynamic> json) => UserPlaylist(
    id: json['id'] as String,
    name: json['name'] as String,
    tracks: (json['tracks'] as List)
        .map((t) => Track.fromJson(t as Map<String, dynamic>))
        .toList(),
  );
}

class LyricLine {
  const LyricLine(this.time, this.text);

  /// Null for unsynced (plain) lyrics.
  final Duration? time;
  final String text;
}

class Lyrics {
  const Lyrics(this.lines);

  final List<LyricLine> lines;

  bool get isSynced => lines.isNotEmpty && lines.first.time != null;
}
