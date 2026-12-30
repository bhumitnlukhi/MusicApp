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
    this.bpm,
    this.energy,
    this.valence,
    this.acousticness,
    this.danceability,
    this.moodTag,
    this.otherVersions = const [],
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

  /// Audio characteristics for mood & recommendation engines.
  final int? bpm;
  final double? energy;
  final double? valence;
  final double? acousticness;
  final double? danceability;
  final String? moodTag;

  /// Alternative recordings/editions of the same work (e.g. covers, remixes, lofi).
  final List<Track> otherVersions;

  /// Year the song came out, or null when the catalog's year cannot be it.
  ///
  /// Songs repackaged in a compilation carry the compilation's year, which
  /// turned decade-old hits into "2026 releases". A song this widely played is
  /// not one or two years old.
  int? get releaseYear => looksReissued ? null : int.tryParse(year ?? '');

  bool get looksReissued {
    final stated = int.tryParse(year ?? '');
    return stated != null &&
        stated >= DateTime.now().year - 1 &&
        (playCount ?? 0) > 80000000;
  }

  /// [knownMood], or 'happy' when nothing says what the mood is.
  String get inferredMood => knownMood ?? 'happy';

  /// Mood from the tag or the title. Null when neither one says.
  String? get knownMood {
    final tag = moodTag;
    if (tag != null && tag.isNotEmpty) return tag.toLowerCase();
    final titleLower = title.toLowerCase();
    if (titleLower.contains('workout') ||
        titleLower.contains('gym') ||
        titleLower.contains('dance') ||
        titleLower.contains('party')) {
      return 'workout';
    }
    if (titleLower.contains('chill') ||
        titleLower.contains('lofi') ||
        titleLower.contains('relax') ||
        titleLower.contains('acoustic')) {
      return 'chill';
    }
    if (titleLower.contains('love') ||
        titleLower.contains('romantic') ||
        titleLower.contains('dil') ||
        titleLower.contains('pyaar')) {
      return 'romantic';
    }
    if (titleLower.contains('study') ||
        titleLower.contains('focus') ||
        titleLower.contains('instrumental')) {
      return 'focus';
    }
    if (titleLower.contains('sleep') ||
        titleLower.contains('night') ||
        titleLower.contains('lullaby')) {
      return 'sleep';
    }
    return null;
  }

  Track copyWith({
    String? id,
    String? title,
    String? artist,
    String? album,
    String? albumId,
    String? imageUrl,
    String? streamUrl,
    Duration? duration,
    String? artistId,
    int? playCount,
    DateTime? fetchedAt,
    String? language,
    String? year,
    String? music,
    int? bpm,
    double? energy,
    double? valence,
    double? acousticness,
    double? danceability,
    String? moodTag,
    List<Track>? otherVersions,
  }) => Track(
    id: id ?? this.id,
    title: title ?? this.title,
    artist: artist ?? this.artist,
    album: album ?? this.album,
    albumId: albumId ?? this.albumId,
    imageUrl: imageUrl ?? this.imageUrl,
    streamUrl: streamUrl ?? this.streamUrl,
    duration: duration ?? this.duration,
    artistId: artistId ?? this.artistId,
    playCount: playCount ?? this.playCount,
    fetchedAt: fetchedAt ?? this.fetchedAt,
    language: language ?? this.language,
    year: year ?? this.year,
    music: music ?? this.music,
    bpm: bpm ?? this.bpm,
    energy: energy ?? this.energy,
    valence: valence ?? this.valence,
    acousticness: acousticness ?? this.acousticness,
    danceability: danceability ?? this.danceability,
    moodTag: moodTag ?? this.moodTag,
    otherVersions: otherVersions ?? this.otherVersions,
  );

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
    'bpm': bpm,
    'energy': energy,
    'valence': valence,
    'acousticness': acousticness,
    'danceability': danceability,
    'moodTag': moodTag,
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
    bpm: json['bpm'] as int?,
    energy: (json['energy'] as num?)?.toDouble(),
    valence: (json['valence'] as num?)?.toDouble(),
    acousticness: (json['acousticness'] as num?)?.toDouble(),
    danceability: (json['danceability'] as num?)?.toDouble(),
    moodTag: json['moodTag'] as String?,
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

class SearchSuggestions {
  const SearchSuggestions({
    this.songs = const [],
    this.artists = const [],
    this.albums = const [],
    this.topQueries = const [],
  });

  final List<Track> songs;
  final List<ArtistSummary> artists;
  final List<AlbumSummary> albums;
  final List<String> topQueries;

  bool get isEmpty =>
      songs.isEmpty && artists.isEmpty && albums.isEmpty && topQueries.isEmpty;
  bool get isNotEmpty => !isEmpty;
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

/// A single word (or syllable group) inside an enhanced-LRC line.
class LyricWord {
  const LyricWord({required this.time, required this.text});

  final Duration time;
  final String text;
}

class LyricLine {
  const LyricLine(
    this.time,
    this.text, {
    this.words = const [],
    this.translation,
  });

  /// Null for unsynced (plain) lyrics.
  final Duration? time;
  final String text;

  /// Word-level timestamps when the source uses enhanced LRC (`<mm:ss.xx>word`).
  final List<LyricWord> words;

  /// Optional romanization / translation shown under [text].
  final String? translation;

  bool get hasWords => words.isNotEmpty;
}

/// Parsed lyric document ready for the UI.
class Lyrics {
  const Lyrics(
    this.lines, {
    this.source = LyricsSource.unknown,
    this.hasTranslation = false,
    this.instrumental = false,
  });

  final List<LyricLine> lines;
  final LyricsSource source;
  final bool hasTranslation;
  final bool instrumental;

  bool get isSynced =>
      lines.isNotEmpty && lines.any((l) => l.time != null);

  bool get hasWordSync => lines.any((l) => l.hasWords);

  Lyrics withOffset(Duration offset) {
    if (offset == Duration.zero) return this;
    return Lyrics(
      [
        for (final line in lines)
          LyricLine(
            line.time == null ? null : line.time! + offset,
            line.text,
            words: [
              for (final w in line.words)
                LyricWord(time: w.time + offset, text: w.text),
            ],
            translation: line.translation,
          ),
      ],
      source: source,
      hasTranslation: hasTranslation,
      instrumental: instrumental,
    );
  }
}

enum LyricsSource { cache, lrclib, lyricsOvh, embedded, unknown }

/// One hit from full-text / snippet lyric search.
class LyricSearchHit {
  const LyricSearchHit({
    required this.id,
    required this.title,
    required this.artist,
    required this.album,
    required this.duration,
    required this.snippet,
    required this.matchLine,
    this.hasSynced = false,
    this.plainLyrics,
    this.syncedLyrics,
  });

  final String id;
  final String title;
  final String artist;
  final String album;
  final Duration duration;
  final String snippet;
  final String matchLine;
  final bool hasSynced;
  final String? plainLyrics;
  final String? syncedLyrics;
}
