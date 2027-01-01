import 'dart:convert';
import 'dart:math' as math;

import 'package:dart_des/dart_des.dart';
import 'package:flutter/foundation.dart';
import 'package:dio/dio.dart';

import '../search/canonical_ranker.dart';
import '../search/query_intent.dart';
import '../search/text_match.dart';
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
    _inFlightFutures[key] = future;
    // Only the newest request for a key may touch the caches, so one that
    // started before clearCache() cannot bring old data back.
    void settle({T? value}) {
      if (!identical(_inFlightFutures[key], future)) return;
      _inFlightFutures.remove(key);
      if (value != null) _cache.put(key, value as Object);
    }

    future.then((value) => settle(value: value), onError: (Object _) => settle());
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
  Future<List<PlaylistSummary>> searchPlaylists(
    String query, {
    List<String>? languages,
    int limit = 20,
  }) async {
    final res = await _request(
      call: 'search.getPlaylistResults',
      isAPIv4: true,
      languages: languages,
      queryParameters: {'q': query, 'p': 1, 'n': limit},
    );
    final results = res['results'];
    if (results is! List) return const [];
    return [
      for (final m in results.whereType<Map>())
        _mapPlaylistSummary({
          ...Map<String, dynamic>.from(m),
          'count': (m['more_info'] is Map)
              ? m['more_info']['song_count']
              : null,
        }),
    ].where((p) => p.id.isNotEmpty).toList();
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

  static const _moodMultiQueries = <String, List<String>>{
    'focus': [
      'lofi hip hop study beats',
      'ambient instrumental focus',
      'peaceful piano study',
      'deep focus lofi',
    ],
    'chill': [
      'chill acoustic unplugged',
      'lofi chill beats',
      'soft acoustic pop',
      'peaceful unplugged songs',
    ],
    'workout': [
      'high energy gym workout',
      'edm workout motivation',
      'bhangra gym workout',
      'fast cardio dance hits',
    ],
    'romantic': [
      'romantic love acoustic',
      'soft love ballads',
      'heart touching romantic songs',
      'romantic unplugged',
    ],
    'party': [
      'dance party club hits',
      'bhangra party anthems',
      'edm festival party hits',
    ],
    'happy': [
      'upbeat feel good happy songs',
      'positive vibe hits',
      'cheerful morning songs',
    ],
    'sleep': [
      'deep sleep ambient rain',
      'peaceful bedtime piano',
      'soft lullaby instrumental',
    ],
    'travel': [
      'highway roadtrip hits',
      'driving acoustic songs',
      'breeze travel songs',
    ],
    'relaxed': [
      'soft relaxing acoustic',
      'meditation calm music',
      'peaceful piano melodies',
    ],
    'energetic': [
      'upbeat motivational gym hits',
      'high energy pop anthems',
      'dance party motivation',
    ],
  };

  @override
  Future<List<Track>> moodTracks(
    String mood, {
    List<String>? languages,
    int limit = 20,
  }) async {
    final m = mood.trim().toLowerCase();
    if (m.isEmpty) return const [];
    final langs = languages ?? const <String>[];

    final queryList = _moodMultiQueries[m] ?? ['$m songs', '$m music'];
    // The listener's languages take turns, most important first.
    final targetedQueries = [
      for (final (i, q) in queryList.indexed)
        (langs.isNotEmpty && !q.contains('lofi') && !q.contains('ambient'))
            ? '${langs[i % langs.length]} $q'
            : q,
    ];

    Object? failure;
    final pages = await Future.wait(
      targetedQueries.map((q) async {
        try {
          return await searchTracks(q, limit: 12);
        } catch (e) {
          failure = e;
          return const <Track>[];
        }
      }),
    );
    if (failure != null && pages.every((page) => page.isEmpty)) throw failure!;

    final (energy, valence, bpm) = switch (m) {
      'workout' || 'party' || 'energetic' => (0.85, 0.80, 130),
      'chill' || 'relaxed' || 'sleep' => (0.30, 0.40, 75),
      'romantic' => (0.50, 0.70, 90),
      'focus' => (0.25, 0.50, 80),
      'happy' => (0.75, 0.85, 115),
      _ => (0.50, 0.50, 100),
    };

    final seen = <String>{};
    final filtered = <Track>[];

    final longest = pages.fold(0, (n, page) => math.max(n, page.length));
    for (var row = 0; row < longest; row++) {
      for (final page in pages) {
        if (row >= page.length) continue;
        final t = page[row];
        if (t.id.isEmpty) continue;
        final key = '${t.title.toLowerCase()}|${t.artist.split(',').first.toLowerCase()}';
        if (!seen.add(key)) continue;

        if (m == 'focus') {
          final titleLower = t.title.toLowerCase();
          // Filter out pop songs whose title is just "Focus" or loud pop dance tracks
          if (titleLower == 'focus' || titleLower == 'in focus' || (t.energy != null && t.energy! > 0.70)) {
            continue;
          }
        } else if (m == 'sleep' || m == 'relaxed') {
          if (t.energy != null && t.energy! > 0.50) continue;
        }

        filtered.add(
          t.copyWith(
            moodTag: m,
            energy: t.energy ?? energy,
            valence: t.valence ?? valence,
            bpm: t.bpm ?? bpm,
          ),
        );

        if (filtered.length >= limit) break;
      }
      if (filtered.length >= limit) break;
    }

    return filtered;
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

  Future<List<Track>> _fetchSongsByIds(List<String> ids) async {
    if (ids.isEmpty) return const [];
    final res = await _request(
      call: 'song.getDetails',
      isAPIv4: true,
      queryParameters: {'pids': ids.join(',')},
    );
    final tracks = <Track>[];
    for (final json in _songMaps(res)) {
      final track = json.containsKey('more_info')
          ? _mapTrackFromMoreInfo(json)
          : _mapTrack(json);
      if (track != null && track.id.isNotEmpty) tracks.add(track);
    }
    return tracks;
  }

  static final _punctuation = RegExp(
    r'[\(\)\[\]\{\}\-_+=!@#$%^&*~`|\\:;"<>,.?/\s]+',
  );

  /// Whole words only: "songs" must not turn into "s".
  static final _noiseWords = RegExp(
    r'\b(official|lyric(al)?|full|hd|video|audio|songs?|mp3)\b',
  );

  /// [query] without punctuation and words that describe a file, not a song.
  static String _cleanSearchQuery(String query) => query
      .toLowerCase()
      .replaceAll(_punctuation, ' ')
      .replaceAll(_noiseWords, ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();

  /// One page of a search endpoint. A failed request throws, so it can never
  /// be cached as "no results".
  Future<List<T>> _searchPage<T extends Object>(
    String call,
    String query, {
    required int page,
    required int limit,
    required T? Function(Map<String, dynamic> json) map,
  }) async {
    final res = await _request(
      call: call,
      queryParameters: {
        'q': query,
        'p': page,
        'n': limit,
        'sort': 'popularity',
        'category': 'best',
      },
    );
    final results = res['results'];
    // Typed: a const [] here is a List<Never>, and merging into it throws.
    if (results is! List) return <T>[];
    return [
      for (final item in results.whereType<Map<String, dynamic>>())
        ?map(item),
    ];
  }

  /// Searches for [query]. With fewer than [enough] results it adds the
  /// catalog's own suggestions and the query without its noise words.
  Future<List<T>> _searchWide<T>(
    String query, {
    required int enough,
    required Future<List<T>> Function(String query) search,
    required Iterable<T> Function(SearchSuggestions found) suggested,
    required String Function(T item) keyOf,
  }) async {
    final found = await search(query);
    if (found.length >= enough) return found;

    Object? failure;
    Future<Iterable<T>> extra(Future<Iterable<T>> Function() load) async {
      try {
        return await load();
      } catch (e) {
        failure = e;
        return const [];
      }
    }

    final cleaned = _cleanSearchQuery(query);
    final (suggestions, more) = await (
      extra(() async => suggested(await searchSuggest(query))),
      cleaned.isEmpty || cleaned == query.toLowerCase()
          ? Future<Iterable<T>>.value(const [])
          : extra(() => search(cleaned)),
    ).wait;

    final seen = <String>{};
    final merged = [
      for (final item in found.followedBy(suggestions).followedBy(more))
        if (seen.add(keyOf(item))) item,
    ];
    // Nothing found and part of the search failed: not a real "no results".
    if (merged.isEmpty && failure != null) throw failure!;
    return merged;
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

        final songIdsToHydrate = <String>[];
        if (res['songs'] is Map && res['songs']['data'] is List) {
          final list = res['songs']['data'] as List;
          final mappedSongs = <Track>[];
          for (final item in list.whereType<Map<String, dynamic>>()) {
            final track = item.containsKey('more_info')
                ? _mapTrackFromMoreInfo(item)
                : _mapTrack(item);
            if (track != null) {
              mappedSongs.add(track);
            } else if (item['id'] != null) {
              final idStr = item['id'].toString();
              if (idStr.isNotEmpty) songIdsToHydrate.add(idStr);
            }
          }
          songs = mappedSongs;
        }

        if (songIdsToHydrate.isNotEmpty) {
          final hydrated = await _fetchSongsByIds(songIdsToHydrate.take(10).toList());
          final seenIds = {for (final s in songs) s.id};
          songs = [...songs, for (final h in hydrated) if (seenIds.add(h.id)) h];
        }

        if (res['artists'] is Map && res['artists']['data'] is List) {
          final list = res['artists']['data'] as List;
          artists = list
              .whereType<Map<String, dynamic>>()
              .map(_mapArtistSummary)
              .where((a) => a.name.isNotEmpty)
              .toList();
        }

        if (res['albums'] is Map && res['albums']['data'] is List) {
          final list = res['albums']['data'] as List;
          albums = list
              .whereType<Map<String, dynamic>>()
              .map(_mapAlbumSummary)
              .where((alb) => alb.title.isNotEmpty)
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
        final q = query.trim();
        if (q.isEmpty) return const [];
        final intent = QueryIntent.classify(q);
        if (intent.era != null) {
          final songs = await _eraSongs(intent, limit);
          if (songs.length >= 5) {
            return _sortAndRankTracks(songs, q).take(limit).toList();
          }
        }
        // Versions of one song fold into a single result, so ask for more
        // than the screen needs.
        final size = math.max(limit, 40);
        Future<List<Track>> page(String text, int number) => _searchPage(
          'search.getResults',
          text,
          page: number,
          limit: size,
          map: _mapTrack,
        );
        final found = await _searchWide<Track>(
          q,
          enough: 5,
          search: (text) => page(text, 1),
          suggested: (found) => found.songs,
          keyOf: (t) => t.id,
        );
        final tracks = await _betterMatches(q, found, (text) => page(text, 1));
        var ranked = _sortAndRankTracks(tracks, q);

        // A big hit can fill the whole first page with its own versions.
        if (ranked.length * 2 < limit && tracks.length >= size * 0.8) {
          try {
            final ids = {for (final t in tracks) t.id};
            final next = await page(q, 2);
            ranked = _sortAndRankTracks([
              ...tracks,
              ...next.where((t) => ids.add(t.id)),
            ], q);
          } catch (_) {
            // The first page is a complete answer on its own.
          }
        }
        return ranked.take(limit).toList();
      });

  /// What a playlist title says when it is for one mood.
  static const _playlistMoods = <String, Set<String>>{
    'romantic': {'romantic', 'romance', 'love'},
    'love': {'romantic', 'romance', 'love'},
    'sad': {'sad', 'emotional', 'heartbreak'},
    'party': {'party', 'dance'},
    'dance': {'party', 'dance'},
    'devotional': {'devotional', 'bhakti', 'bhajan'},
    'bhajan': {'devotional', 'bhakti', 'bhajan'},
    'lofi': {'lofi', 'lo'},
    'chill': {'chill', 'lofi', 'lo'},
  };

  static const _playlistLanguages = {
    'hindi', 'english', 'punjabi', 'tamil', 'telugu', 'gujarati', //
    'marathi', 'bengali', 'kannada', 'malayalam',
  };

  /// Songs of the era in "90s hindi songs", from the catalog's own playlists.
  /// The year on a song is often the year of a reissue, so a text search
  /// cannot tell when it came out. Empty when no playlist fits.
  Future<List<Track>> _eraSongs(QueryIntent intent, int limit) async {
    final era = intent.era!;
    final language = intent.targetLanguage ?? 'hindi';
    final mood = intent.moodKeyword;
    // "1990s" is also written "90s".
    final names = era == 'old'
        ? const {'old', 'retro'}
        : {era, if (era.startsWith('19')) era.substring(2)};
    final moodNames = _playlistMoods[mood] ?? {?mood};
    final anyMood = {for (final m in _playlistMoods.values) ...m};

    try {
      final wanted = [
        if (era == 'old' || mood == null) era else names.last,
        // Decade playlists say "Romance" for both words.
        if (mood != null) mood == 'romantic' || mood == 'love' ? 'romance' : mood,
        language,
      ].join(' ');
      final res = await _request(
        call: 'search.getPlaylistResults',
        isAPIv4: true,
        languages: [language],
        queryParameters: {'q': wanted, 'p': 1, 'n': 20},
      );
      final results = res['results'];
      if (results is! List) return const [];
      bool fits(PlaylistSummary list) {
        final words = foldWords(list.title.replaceAll(RegExp("['\u2019]"), ''));
        if (!words.any(names.contains)) return false;
        if (words.any((w) => w == 'remix' || w == 'reimagined')) return false;
        final other = words.where(_playlistLanguages.contains);
        if (other.isNotEmpty && !other.contains(language)) return false;
        return mood == null
            ? !words.any(anyMood.contains)
            : words.any(moodNames.contains);
      }

      bool named(PlaylistSummary list) =>
          foldWords(list.title).contains(language);
      final lists = [
        for (final m in results.whereType<Map>())
          _mapPlaylistSummary({
            ...Map<String, dynamic>.from(m),
            'count': (m['more_info'] is Map)
                ? m['more_info']['song_count']
                : null,
          }),
      ].where(fits).toList()
        ..sort((a, b) {
          final own = (named(b) ? 1 : 0) - (named(a) ? 1 : 0);
          return own != 0 ? own : (b.count ?? 0) - (a.count ?? 0);
        });

      final seen = <String>{};
      final songs = <Track>[];
      // A short playlist is topped up from the next one.
      for (final list in lists.take(2)) {
        final details = await catalogPlaylist(list.id, languages: [language]);
        songs.addAll(
          details.tracks.where(
            (t) =>
                (t.language ?? language).toLowerCase() == language &&
                seen.add(t.id),
          ),
        );
        if (songs.length >= limit) break;
      }
      return songs;
    } catch (e) {
      // The ordinary search still answers.
      debugPrint('Era playlists failed: $e');
      return const [];
    }
  }

  static const _wellPlayed = 1000000;

  static const _trailingParticles = {
    'ka', 'ke', 'ki', 'ko', 'se', 'hai', 'ho', 'na', 're', 'me', 'mein', //
  };

  /// [found] plus what a better wording of [query] turns up: the singer in
  /// "arijit ke sad songs", and, when nothing found is much played, a
  /// corrected spelling or a lyric line without its last joining word.
  Future<List<Track>> _betterMatches(
    String query,
    List<Track> found,
    Future<List<Track>> Function(String text) search,
  ) async {
    final intent = QueryIntent.classify(query);
    final also = <String>[];
    // Searched without its last joining word, a line turns into loose words,
    // so only songs whose title still holds most of the line count from it.
    String? shortened;
    if (intent.subject != null) {
      also.add('${intent.subject} ${intent.moodKeyword}');
    } else if (!intent.isDescriptive &&
        intent.isLatin &&
        found.isNotEmpty &&
        found.every((t) => (t.playCount ?? 0) < _wellPlayed)) {
      final words = foldWords(query);
      if (words.length >= 4 && _trailingParticles.contains(words.last)) {
        shortened = words.sublist(0, words.length - 1).join(' ');
        also.add(shortened);
      }
      // "kaise hua kaise hua" is the song "Kaise Hua".
      final half = words.length ~/ 2;
      if (words.length.isEven &&
          half >= 2 &&
          words.take(half).join(' ') == words.skip(half).join(' ')) {
        also.add(words.take(half).join(' '));
      }
      final spelled = await _respelled(intent.cleanedQuery);
      if (spelled != null) also.add(spelled);
    }
    if (also.isEmpty) return found;

    final ids = {for (final t in found) t.id};
    final merged = [...found];
    for (final text in also) {
      try {
        merged.addAll(
          (await search(text)).where(
            (t) =>
                (text != shortened ||
                    wordCoverage(
                          foldWords(query),
                          foldWords(CanonicalRanker.cleanTrackTitle(t.title)),
                        ) >=
                        0.75) &&
                ids.add(t.id),
          ),
        );
      } catch (_) {
        // The first results are a complete answer on their own.
      }
    }
    return merged;
  }

  /// A catalog title that is [query] spelled a little differently, or null.
  Future<String?> _respelled(String query) async {
    try {
      final albums = await searchAlbums(query, limit: 10);
      final suggestions = await searchSuggest(query);
      for (final title in [
        for (final a in albums) a.title,
        for (final a in suggestions.albums) a.title,
        for (final t in suggestions.songs) t.title,
      ]) {
        final clean = foldText(CanonicalRanker.cleanTrackTitle(title));
        if (clean != query && closeMatch(clean, query)) return clean;
      }
    } catch (_) {
      // Only a hint.
    }
    return null;
  }

  @override
  Future<List<ArtistSummary>> searchArtists(String query, {int limit = 10}) =>
      _cached('artists:$query:$limit', () async {
        final q = query.trim();
        if (q.isEmpty) return const [];
        final artists = await _searchWide<ArtistSummary>(
          q,
          enough: 3,
          search: (text) => _searchPage(
            'search.getArtistResults',
            text,
            page: 0,
            limit: limit,
            map: (json) {
              final artist = _mapArtistSummary(json);
              return artist.name.isEmpty ? null : artist;
            },
          ),
          suggested: (found) => found.artists,
          keyOf: (a) => a.id.isNotEmpty ? a.id : a.name.toLowerCase(),
        );
        return artists.take(limit).toList();
      });

  @override
  Future<List<AlbumSummary>> searchAlbums(String query, {int limit = 10}) =>
      _cached('albums:$query:$limit', () async {
        final q = query.trim();
        if (q.isEmpty) return const [];
        final albums = await _searchWide<AlbumSummary>(
          q,
          enough: 3,
          search: (text) => _searchPage(
            'search.getAlbumResults',
            text,
            page: 0,
            limit: limit,
            map: (json) {
              final album = _mapAlbumSummary(json);
              return album.title.isEmpty ? null : album;
            },
          ),
          suggested: (found) => found.albums,
          keyOf: (a) => a.id.isNotEmpty ? a.id : a.title.toLowerCase(),
        );
        return albums.take(limit).toList();
      });

  @override
  Future<ArtistSummary?> findArtist(String name) async =>
      artistNamed(name, await searchArtists(name, limit: 5));

  @override
  Future<ArtistDetails> artist(String id) => _cached('artist:$id', () async {
    final (details, songsPage0, songsPage1, songsPage2, albumsRes) = await (
      _request(
        call: 'artist.getArtistPageDetails',
        isAPIv4: true,
        queryParameters: {'artistId': id},
      ),
      _request(
        call: 'artist.getArtistMoreSong',
        queryParameters: {'artistId': id, 'page': 0},
      ).then((v) => v, onError: (_) => <String, dynamic>{}),
      _request(
        call: 'artist.getArtistMoreSong',
        queryParameters: {'artistId': id, 'page': 1},
      ).then((v) => v, onError: (_) => <String, dynamic>{}),
      _request(
        call: 'artist.getArtistMoreSong',
        queryParameters: {'artistId': id, 'page': 2},
      ).then((v) => v, onError: (_) => <String, dynamic>{}),
      _request(
        call: 'artist.getArtistMoreAlbum',
        isAPIv4: true,
        queryParameters: {'artistId': id, 'page': 0},
      ).then((v) => v, onError: (_) => <String, dynamic>{}),
    ).wait;

    final summary = _mapArtistSummary(details);

    final rawPage0 = songsPage0['topSongs'] ?? details['topSongs'];
    final songsList0 = (rawPage0 is Map && rawPage0['songs'] is List)
        ? rawPage0['songs'] as List
        : (rawPage0 is List ? rawPage0 : []);

    final rawPage1 = songsPage1['topSongs'] ?? songsPage1['songs'];
    final songsList1 = (rawPage1 is Map && rawPage1['songs'] is List)
        ? rawPage1['songs'] as List
        : (rawPage1 is List ? rawPage1 : []);

    final rawPage2 = songsPage2['topSongs'] ?? songsPage2['songs'];
    final songsList2 = (rawPage2 is Map && rawPage2['songs'] is List)
        ? rawPage2['songs'] as List
        : (rawPage2 is List ? rawPage2 : []);

    final allRawSongs = [...songsList0, ...songsList1, ...songsList2];

    final tracks = allRawSongs
        .whereType<Map<String, dynamic>>()
        .map((item) {
          if (item.containsKey('more_info')) {
            return _mapTrackFromMoreInfo(item);
          }
          return _mapTrack(item);
        })
        .whereType<Track>()
        .toList();

    if (summary.name.isNotEmpty && tracks.length < 25) {
      try {
        final searchHits = await searchTracks('${summary.name} songs', limit: 30);
        // Search also finds covers and songs that only mention the name.
        tracks.addAll(
          searchHits.where((t) => isCredited(t, id: id, name: summary.name)),
        );
      } catch (_) {}
    }

    final rawTopAlbums = albumsRes['topAlbums'];
    final albumsList = (rawTopAlbums is Map && rawTopAlbums['albums'] is List)
        ? rawTopAlbums['albums'] as List
        : (details['topAlbums'] is List ? details['topAlbums'] as List : []);

    final albums = albumsList
        .whereType<Map<String, dynamic>>()
        .map(_mapAlbumSummary)
        .toList();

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
