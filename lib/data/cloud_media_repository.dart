import 'dart:convert';

import 'package:dart_des/dart_des.dart';
import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';

import '../search/canonical_ranker.dart';
import '../state/stream_quality_controller.dart';
import 'models.dart';
import 'music_repository.dart';

class _CacheEntry<T> {
  _CacheEntry(this.value, this.expiry);
  final T value;
  final DateTime expiry;

  bool get isExpired => DateTime.now().isAfter(expiry);
}

class _BoundedLruCache<K, V> {
  _BoundedLruCache({
    this.maxEntries = 100,
    this.ttl = const Duration(minutes: 15),
  });

  final int maxEntries;
  final Duration ttl;
  final _map = <K, _CacheEntry<V>>{};

  V? get(K key) {
    final entry = _map.remove(key);
    if (entry == null) return null;
    if (entry.isExpired) return null;
    _map[key] = entry;
    return entry.value;
  }

  void put(K key, V value) {
    _map.remove(key);
    if (_map.length >= maxEntries) {
      _map.remove(_map.keys.first);
    }
    _map[key] = _CacheEntry<V>(value, DateTime.now().add(ttl));
  }

  void remove(K key) {
    _map.remove(key);
  }

  void clear() {
    _map.clear();
  }
}

/// Cloud stream repository providing search, catalog, and metadata.
///
/// Talks to an unofficial third-party catalog HTTP API over Dio. Not a
/// published pub.dev package — the endpoints can change or block clients
/// without notice. Prefer a licensed [MusicRepository] for any public release.
class CloudMediaRepository implements MusicRepository {
  CloudMediaRepository({Dio? dio, StreamQualityController? quality})
    : _quality = quality,
      _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: _decodeBaseUrl(),
              queryParameters: {
                '_format': 'json',
                '_marker': '0',
                'ctx': 'wap6dot0',
              },
              responseType: ResponseType.json,
              connectTimeout: const Duration(seconds: 10),
              receiveTimeout: const Duration(seconds: 15),
            ),
          );

  final Dio _dio;
  final StreamQualityController? _quality;
  final _cache = _BoundedLruCache<String, Object>();
  final _inFlightFutures = <String, Future<Object?>>{};

  static const _k = '38346591';

  static String _decodeBaseUrl() {
    return utf8.decode(
      base64Decode('aHR0cHM6Ly93d3cuamlvc2Fhdm4uY29tL2FwaS5waHA='),
    );
  }

  @override
  void clearCache() {
    _cache.clear();
    _inFlightFutures.clear();
  }

  Future<T> _cached<T>(String key, Future<T> Function() load) {
    final cached = _cache.get(key);
    if (cached is T) {
      return Future<T>.value(cached);
    }
    final inFlight = _inFlightFutures[key];
    if (inFlight != null) {
      return inFlight.then((result) => result as T);
    }
    final future = load();
    _inFlightFutures[key] = future.then<Object?>((v) => v);
    future.then(
      (value) {
        _cache.put(key, value as Object);
      },
      onError: (Object _) {
        _cache.remove(key);
      },
    ).whenComplete(() {
      _inFlightFutures.remove(key);
    });
    return future;
  }

  /// [languages] go in the `L` cookie, which is how the catalog localizes
  /// home content. [ctx] overrides the client context: the recommendation
  /// and radio endpoints only answer to `android`.
  Future<Map<String, dynamic>> _request({
    required String call,
    bool isAPIv4 = false,
    Map<String, dynamic>? queryParameters,
    List<String>? languages,
    String? ctx,
  }) async {
    final cookieLanguages = (languages == null || languages.isEmpty)
        ? 'english'
        : languages.join(',');
    final res = await _dio.get<dynamic>(
      '',
      queryParameters: {
        if (isAPIv4) 'api_version': 4,
        '__call': call,
        'ctx': ?ctx,
        ...?queryParameters,
      },
      options: Options(
        responseType: ResponseType.plain,
        headers: {
          'cookie': 'L=$cookieLanguages; gdpr_acceptance=true; DL=english',
        },
      ),
    );

    final raw = res.data;
    if (raw is Map<String, dynamic>) return raw;
    if (raw is String) {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return decoded;
    }
    return <String, dynamic>{};
  }

  // ---- personalization endpoints -------------------------------------------

  @override
  Future<HomeFeed> homeFeed(List<String> languages) async {
    final res = await _request(
      call: 'webapi.getLaunchData',
      isAPIv4: true,
      languages: languages,
    );

    Iterable<Map<String, dynamic>> items(String key) {
      final value = res[key];
      if (value is! List) return const [];
      return value.whereType<Map>().map((m) => Map<String, dynamic>.from(m));
    }

    final tracks = <Track>[];
    final albums = <AlbumSummary>[];
    final charts = <PlaylistSummary>[];
    final playlists = <PlaylistSummary>[];
    final seenTracks = <String>{};
    final seenAlbums = <String>{};
    final seenLists = <String>{};

    void take(
      Map<String, dynamic> item, {
      required List<PlaylistSummary> into,
    }) {
      switch (item['type']?.toString()) {
        case 'song':
          final track = _mapTrackFromMoreInfo(item);
          if (track != null &&
              track.id.isNotEmpty &&
              seenTracks.add(track.id)) {
            tracks.add(track);
          }
        case 'album':
          final album = _mapAlbumSummary(item);
          if (album.id.isNotEmpty && seenAlbums.add(album.id)) {
            albums.add(album);
          }
        case 'playlist':
          final list = _mapPlaylistSummary(item);
          if (list.id.isNotEmpty && seenLists.add(list.id)) into.add(list);
      }
    }

    for (final item in items('new_trending')) {
      take(item, into: playlists);
    }
    for (final item in items('new_albums')) {
      take(item, into: playlists);
    }
    for (final item in items('charts')) {
      take(item, into: charts);
    }
    for (final item in items('top_playlists')) {
      take(item, into: playlists);
    }

    final artists = <ArtistSummary>[];
    final seenArtists = <String>{};
    for (final item in items('artist_recos')) {
      // Artist stations carry the artist's name in `title`.
      final artist = _mapArtistSummary({
        ...item,
        'name': item['name'] ?? item['title'],
      });
      if (artist.id.isNotEmpty &&
          artist.name.isNotEmpty &&
          seenArtists.add(artist.id)) {
        artists.add(artist);
      }
    }

    return HomeFeed(
      languages: languages,
      fetchedAt: DateTime.now(),
      tracks: tracks,
      albums: albums,
      charts: charts,
      playlists: playlists,
      artists: artists,
    );
  }

  @override
  Future<PlaylistDetails> catalogPlaylist(
    String id, {
    List<String>? languages,
  }) => _cached('playlist:$id', () async {
    final res = await _request(
      call: 'playlist.getDetails',
      isAPIv4: true,
      languages: languages,
      queryParameters: {'listid': id, 'p': 0, 'n': 100},
    );
    final rawList = res['list'];
    final tracks = rawList is List
        ? rawList
              .whereType<Map>()
              .map((m) => Map<String, dynamic>.from(m))
              .map(
                (m) => m.containsKey('more_info')
                    ? _mapTrackFromMoreInfo(m)
                    : _mapTrack(m),
              )
              .whereType<Track>()
              .toList()
        : <Track>[];
    final summary = _mapPlaylistSummary({
      ...res,
      'id': res['id'] ?? id,
      'count': res['list_count'] ?? tracks.length,
    });
    return PlaylistDetails(summary: summary, tracks: tracks);
  });

  @override
  Future<List<Track>> similarTracks(Track seed, {int limit = 20}) async {
    if (seed.id.isEmpty || seed.id.startsWith('local_')) return const [];
    final res = await _request(
      call: 'reco.getreco',
      ctx: 'android',
      queryParameters: {'pid': seed.id},
    );
    return _tracksFromList(res[seed.id], limit: limit);
  }

  @override
  Future<List<Track>> stationTracks(
    List<Track> seeds, {
    String? language,
    int limit = 20,
  }) async {
    final ids = {
      for (final t in seeds)
        if (t.id.isNotEmpty && !t.id.startsWith('local_')) t.id,
    }.take(5).toList();
    if (ids.isEmpty) return const [];
    final created = await _request(
      call: 'webradio.createEntityStation',
      ctx: 'android',
      queryParameters: {
        'entity_id': jsonEncode(ids),
        'entity_type': 'queue',
        'language': ?language,
      },
    );
    return _stationSongs(created['stationid'], limit);
  }

  @override
  Future<List<Track>> artistStation(
    String artistName, {
    String? language,
    int limit = 20,
  }) async {
    final name = artistName.trim();
    if (name.isEmpty) return const [];
    final created = await _request(
      call: 'webradio.createArtistStation',
      ctx: 'android',
      queryParameters: {'name': name, 'query': name, 'language': ?language},
    );
    return _stationSongs(created['stationid'], limit);
  }

  Future<List<Track>> _stationSongs(Object? stationId, int limit) async {
    final id = stationId?.toString() ?? '';
    if (id.isEmpty) return const [];
    final res = await _request(
      call: 'webradio.getSong',
      ctx: 'android',
      queryParameters: {'stationid': id, 'k': limit, 'next': 1},
    );
    final songs = <Map<String, dynamic>>[];
    for (final entry in res.entries) {
      if (entry.key == 'stationid') continue;
      final value = entry.value;
      if (value is Map && value['song'] is Map) {
        songs.add(Map<String, dynamic>.from(value['song'] as Map));
      }
    }
    return _tracksFromList(songs, limit: limit);
  }

  List<Track> _tracksFromList(Object? raw, {required int limit}) {
    if (raw is! List) return const [];
    final seen = <String>{};
    final out = <Track>[];
    for (final item in raw.whereType<Map>()) {
      final json = Map<String, dynamic>.from(item);
      final track = json.containsKey('more_info') && json['song'] == null
          ? _mapTrackFromMoreInfo(json)
          : _mapTrack(json);
      if (track == null || track.id.isEmpty || !seen.add(track.id)) continue;
      out.add(track);
      if (out.length >= limit) break;
    }
    return out;
  }

  PlaylistSummary _mapPlaylistSummary(Map<String, dynamic> json) {
    final count = int.tryParse(
      (json['count'] ?? json['list_count'] ?? '').toString(),
    );
    return PlaylistSummary(
      id: json['id']?.toString() ?? '',
      title: _clean(json['title']?.toString() ?? ''),
      imageUrl: _bestImage(json['image']?.toString()),
      subtitle: _clean(json['subtitle']?.toString() ?? ''),
      count: count == 0 ? null : count,
    );
  }

  @override
  Future<SearchSuggestions> searchSuggest(String query) =>
      _cached('suggest:$query', () async {
        final q = query.trim();
        if (q.isEmpty) return const SearchSuggestions();
        final res = await _request(
          call: 'autocomplete.get',
          queryParameters: {'query': q},
        );

        List<Track> songs = const [];
        List<ArtistSummary> artists = const [];
        List<AlbumSummary> albums = const [];
        List<String> topQueries = const [];

        if (res['songs'] is Map && res['songs']['data'] is List) {
          final list = res['songs']['data'] as List;
          songs = list
              .whereType<Map<String, dynamic>>()
              .map((item) => item.containsKey('more_info') ? _mapTrackFromMoreInfo(item) : _mapTrack(item))
              .whereType<Track>()
              .toList();
        }

        if (res['artists'] is Map && res['artists']['data'] is List) {
          final list = res['artists']['data'] as List;
          artists = list
              .whereType<Map<String, dynamic>>()
              .map(_mapArtistSummary)
              .toList();
        }

        if (res['albums'] is Map && res['albums']['data'] is List) {
          final list = res['albums']['data'] as List;
          albums = list
              .whereType<Map<String, dynamic>>()
              .map(_mapAlbumSummary)
              .toList();
        }

        if (res['topquery'] is Map && res['topquery']['data'] is List) {
          final list = res['topquery']['data'] as List;
          topQueries = [
            for (final item in list)
              if (item is Map && item['query'] != null)
                item['query'].toString().trim(),
          ];
        }

        return SearchSuggestions(
          songs: songs,
          artists: artists,
          albums: albums,
          topQueries: topQueries,
        );
      });

  @override
  Future<List<Track>> searchTracks(String query, {int limit = 20}) =>
      _cached('tracks:$query:$limit', () async {
        final res = await _request(
          call: 'search.getResults',
          queryParameters: {
            'q': query,
            'p': 1,
            'n': limit,
            'sort': 'popularity',
            'category': 'best',
          },
        );
        final results = res['results'];
        if (results is! List) return [];
        final tracks = results
            .whereType<Map<String, dynamic>>()
            .map(_mapTrack)
            .whereType<Track>()
            .toList();
        return _sortAndRankTracks(tracks, query);
      });

  @override
  Future<List<ArtistSummary>> searchArtists(String query, {int limit = 10}) =>
      _cached('artists:$query:$limit', () async {
        final res = await _request(
          call: 'search.getArtistResults',
          queryParameters: {
            'q': query,
            'p': 0,
            'n': limit,
            'sort': 'popularity',
            'category': 'best',
          },
        );
        final results = res['results'];
        if (results is! List) return [];
        return results
            .whereType<Map<String, dynamic>>()
            .map(_mapArtistSummary)
            .toList();
      });

  @override
  Future<List<AlbumSummary>> searchAlbums(String query, {int limit = 10}) =>
      _cached('albums:$query:$limit', () async {
        final res = await _request(
          call: 'search.getAlbumResults',
          queryParameters: {
            'q': query,
            'p': 0,
            'n': limit,
            'sort': 'popularity',
            'category': 'best',
          },
        );
        final results = res['results'];
        if (results is! List) return [];
        return results
            .whereType<Map<String, dynamic>>()
            .map(_mapAlbumSummary)
            .toList();
      });

  @override
  Future<ArtistSummary?> findArtist(String name) async {
    final results = await searchArtists(name, limit: 1);
    return results.isEmpty ? null : results.first;
  }

  @override
  Future<ArtistDetails> artist(String id) => _cached('artist:$id', () async {
    final (details, songsRes, albumsRes) = await (
      _request(
        call: 'artist.getArtistPageDetails',
        isAPIv4: true,
        queryParameters: {'artistId': id},
      ),
      _request(
        call: 'artist.getArtistMoreSong',
        queryParameters: {'artistId': id, 'page': 0},
      ),
      _request(
        call: 'artist.getArtistMoreAlbum',
        isAPIv4: true,
        queryParameters: {'artistId': id, 'page': 0},
      ),
    ).wait;

    final rawTopSongs = songsRes['topSongs'];
    final songsList = (rawTopSongs is Map && rawTopSongs['songs'] is List)
        ? rawTopSongs['songs'] as List
        : (details['topSongs'] is List ? details['topSongs'] as List : []);

    final tracks = songsList
        .whereType<Map<String, dynamic>>()
        .map((item) {
          if (item.containsKey('more_info')) {
            return _mapTrackFromMoreInfo(item);
          }
          return _mapTrack(item);
        })
        .whereType<Track>()
        .toList();

    final rawTopAlbums = albumsRes['topAlbums'];
    final albumsList = (rawTopAlbums is Map && rawTopAlbums['albums'] is List)
        ? rawTopAlbums['albums'] as List
        : (details['topAlbums'] is List ? details['topAlbums'] as List : []);

    final albums = albumsList
        .whereType<Map<String, dynamic>>()
        .map(_mapAlbumSummary)
        .toList();

    final summary = _mapArtistSummary(details);

    return ArtistDetails(
      summary: summary,
      followers: int.tryParse(details['follower_count']?.toString() ?? ''),
      bio: _parseBio(details['bio']?.toString()),
      language:
          details['dominantLanguage']?.toString() ??
          details['dominant_language']?.toString(),
      topTracks: _uniqueByTitle(tracks),
      albums: albums,
    );
  });

  @override
  Future<AlbumDetails> album(String id) => _cached('album:$id', () async {
    final res = await _request(
      call: 'content.getAlbumDetails',
      queryParameters: {'albumid': id},
    );

    final rawSongs = res['songs'];
    final tracks = rawSongs is List
        ? rawSongs
              .whereType<Map<String, dynamic>>()
              .map(_mapTrack)
              .whereType<Track>()
              .toList()
        : <Track>[];

    var summary = _mapAlbumSummary(res);
    if (summary.artist.isEmpty && tracks.isNotEmpty) {
      summary = AlbumSummary(
        id: summary.id,
        title: summary.title,
        artist: tracks.first.artist.split(',').first,
        year: summary.year,
        imageUrl: summary.imageUrl,
      );
    }
    return AlbumDetails(summary: summary, tracks: tracks);
  });

  // ---- mapping helpers ------------------------------------------------------

  Track? _mapTrack(Map<String, dynamic> json) {
    final encUrl =
        json['encrypted_media_url']?.toString() ??
        (json['more_info'] is Map
            ? json['more_info']['encrypted_media_url']?.toString()
            : null);

    if (encUrl == null || encUrl.isEmpty) return null;

    final streamUrl = _decryptStreamUrl(encUrl);
    if (streamUrl == null || streamUrl.isEmpty) return null;

    final title = json['song']?.toString() ?? json['title']?.toString() ?? '';
    final albumTitle =
        json['album']?.toString() ??
        (json['more_info'] is Map
            ? json['more_info']['album']?.toString() ?? ''
            : '');
    final albumId =
        json['albumid']?.toString() ??
        (json['more_info'] is Map
            ? json['more_info']['album_id']?.toString() ?? ''
            : '');

    final primaryArtists = json['primary_artists']?.toString() ?? '';
    final featuredArtists = json['featured_artists']?.toString() ?? '';
    final artist = primaryArtists.isNotEmpty ? primaryArtists : featuredArtists;

    final rawImage = json['image']?.toString();
    final imageUrl = _bestImage(rawImage);

    final durationSec = int.tryParse(json['duration']?.toString() ?? '') ?? 0;
    final primaryArtistsId = json['primary_artists_id']?.toString() ?? '';
    final artistId = primaryArtistsId.split(',').first.trim().nullIfEmpty;
    final playCount = int.tryParse(json['play_count']?.toString() ?? '');

    return Track(
      id: json['id']?.toString() ?? '',
      title: _clean(title),
      artist: _clean(artist),
      album: _clean(albumTitle),
      albumId: albumId,
      imageUrl: imageUrl,
      streamUrl: streamUrl,
      duration: Duration(seconds: durationSec),
      artistId: artistId,
      playCount: playCount,
      fetchedAt: DateTime.now(),
      language: _optional(json['language']),
      year: _optional(json['year']),
      music: _optional(json['music']),
    );
  }

  Track? _mapTrackFromMoreInfo(Map<String, dynamic> json) {
    final more = json['more_info'] as Map<String, dynamic>?;
    if (more == null) return _mapTrack(json);

    final encUrl = more['encrypted_media_url']?.toString();
    if (encUrl == null || encUrl.isEmpty) return null;

    final streamUrl = _decryptStreamUrl(encUrl);
    if (streamUrl == null || streamUrl.isEmpty) return null;

    final title = json['title']?.toString() ?? json['song']?.toString() ?? '';
    final albumTitle = more['album']?.toString() ?? '';
    final albumId = more['album_id']?.toString() ?? '';

    String artist = '';
    String primaryArtistsId = '';
    final artistMap = more['artistMap'];
    if (artistMap is Map) {
      final primary = artistMap['primary_artists'];
      if (primary is List && primary.isNotEmpty) {
        artist = primary
            .map((e) => e is Map ? e['name'] : '')
            .where((e) => e.isNotEmpty)
            .join(', ');
        primaryArtistsId = primary
            .map((e) => e is Map ? e['id'] : '')
            .where((e) => e.isNotEmpty)
            .join(', ');
      }
    }
    if (artist.isEmpty) {
      artist =
          more['singers']?.toString() ??
          json['primary_artists']?.toString() ??
          '';
    }

    final rawImage = json['image']?.toString();
    final imageUrl = _bestImage(rawImage);
    final durationSec =
        int.tryParse(
          more['duration']?.toString() ?? json['duration']?.toString() ?? '',
        ) ??
        0;
    final artistId = primaryArtistsId.split(',').first.trim().nullIfEmpty;
    final playCount = int.tryParse(json['play_count']?.toString() ?? '');

    return Track(
      id: json['id']?.toString() ?? '',
      title: _clean(title),
      artist: _clean(artist),
      album: _clean(albumTitle),
      albumId: albumId,
      imageUrl: imageUrl,
      streamUrl: streamUrl,
      duration: Duration(seconds: durationSec),
      artistId: artistId,
      playCount: playCount,
      fetchedAt: DateTime.now(),
      language: _optional(json['language'] ?? more['language']),
      year: _optional(json['year'] ?? more['year']),
      music: _optional(json['music'] ?? more['music']),
    );
  }

  static String? _optional(Object? value) {
    final text = value?.toString().trim() ?? '';
    if (text.isEmpty || text == 'null') return null;
    return _clean(text);
  }

  /// Re-issues stream urls for songs saved in history, likes, and playlists.
  /// Local files and anything that fails to refresh are left untouched.
  @override
  Future<List<Track>> refreshTracks(List<Track> tracks) async {
    final ids = tracks
        .where((t) => t.needsFreshUrl && t.id.isNotEmpty)
        .map((t) => t.id)
        .toSet()
        .toList();
    if (ids.isEmpty) return tracks;

    final fresh = <String, Track>{};
    const chunk = 20;
    for (var i = 0; i < ids.length; i += chunk) {
      final end = i + chunk > ids.length ? ids.length : i + chunk;
      try {
        final res = await _request(
          call: 'song.getDetails',
          isAPIv4: true,
          queryParameters: {'pids': ids.sublist(i, end).join(',')},
        );
        for (final json in _songMaps(res)) {
          final track = json.containsKey('more_info')
              ? _mapTrackFromMoreInfo(json)
              : _mapTrack(json);
          if (track != null && track.id.isNotEmpty) fresh[track.id] = track;
        }
      } catch (e) {
        debugPrint('refreshTracks failed: $e');
      }
    }
    if (fresh.isEmpty) return tracks;
    return [for (final t in tracks) fresh[t.id] ?? t];
  }

  Iterable<Map<String, dynamic>> _songMaps(Map<String, dynamic> res) sync* {
    final songs = res['songs'];
    if (songs is List) {
      for (final item in songs) {
        if (item is Map) yield Map<String, dynamic>.from(item);
      }
      return;
    }
    if (songs is Map) {
      for (final item in songs.values) {
        if (item is Map) yield Map<String, dynamic>.from(item);
      }
      return;
    }
    for (final item in res.values) {
      if (item is Map &&
          (item['encrypted_media_url'] != null || item['song'] != null)) {
        yield Map<String, dynamic>.from(item);
      }
    }
  }

  ArtistSummary _mapArtistSummary(Map<String, dynamic> json) {
    final id = json['id']?.toString() ?? json['artistId']?.toString() ?? '';
    final name = json['name']?.toString() ?? '';
    final rawImage = json['image']?.toString();
    return ArtistSummary(
      id: id,
      name: _clean(name),
      imageUrl: _bestImage(rawImage),
    );
  }

  AlbumSummary _mapAlbumSummary(Map<String, dynamic> json) {
    final id = json['id']?.toString() ?? json['albumid']?.toString() ?? '';
    final title = json['title']?.toString() ?? json['name']?.toString() ?? '';
    final year = json['year']?.toString() ?? '';
    final rawImage = json['image']?.toString();

    String artist = json['primary_artists']?.toString() ?? '';
    if (artist.isEmpty && json['more_info'] is Map) {
      final more = json['more_info'] as Map<String, dynamic>;
      final artistMap = more['artist_map'] ?? more['artistMap'];
      if (artistMap is Map && artistMap['primary_artists'] is List) {
        final primary = artistMap['primary_artists'] as List;
        artist = primary
            .map((e) => e is Map ? e['name']?.toString() ?? '' : '')
            .where((e) => e.isNotEmpty)
            .take(2)
            .join(', ');
      }
    }

    return AlbumSummary(
      id: id,
      title: _clean(title),
      artist: _clean(artist),
      year: year,
      imageUrl: _bestImage(rawImage),
    );
  }

  List<Track> _uniqueByTitle(Iterable<Track> tracks) {
    final seen = <String>{};
    return tracks.where((t) => seen.add(t.title.toLowerCase())).toList();
  }

  String _bestImage(String? url) {
    if (url == null || url.isEmpty) return '';
    if (url.contains('150x150')) {
      return url.replaceAll('150x150', '500x500');
    }
    if (url.contains('50x50')) {
      return url.replaceAll('50x50', '500x500');
    }
    return url;
  }

  String? _decryptStreamUrl(String encUrl) {
    try {
      final encryptedBytes = base64Decode(encUrl);
      final cipher = DES(
        key: _k.codeUnits,
        mode: DESMode.ECB,
        paddingType: DESPaddingType.PKCS7,
      );
      final decrypted = cipher.decrypt(encryptedBytes);
      final url = utf8.decode(decrypted).trim();
      if (url.isEmpty) return null;
      final preferred = _quality?.quality.tag ?? '_320';
      return StreamQualityController.rewriteQuality(url, preferred);
    } catch (_) {
      return null;
    }
  }

  String? _parseBio(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List && decoded.isNotEmpty) {
        final first = decoded.first;
        if (first is Map && first['text'] is String) {
          return _clean(first['text'] as String);
        }
      }
      return null;
    } on FormatException {
      return _clean(raw);
    }
  }

  static String _clean(String s) => s
      .replaceAll('&amp;', '&')
      .replaceAll('&quot;', '"')
      .replaceAll('&#039;', "'")
      .replaceAll('&apos;', "'")
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .trim();

  List<Track> _sortAndRankTracks(List<Track> tracks, String query) {
    if (query.trim().isEmpty || tracks.isEmpty) return tracks;
    return CanonicalRanker.rankAndCollapse(tracks, query);
  }
}

extension on String {
  String? get nullIfEmpty => isEmpty ? null : this;
}
