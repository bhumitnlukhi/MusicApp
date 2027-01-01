import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'lyrics/lrc_parser.dart';
import 'lyrics/lyrics_cache.dart';
import 'models.dart';

/// Multi-provider lyrics stack with SQLite offline cache.
///
/// Lookup order for a track:
/// 1. In-memory future cache (dedupe concurrent fetches)
/// 2. SQLite [LyricsCache]
/// 3. LRCLIB (`/get` then `/search`)
/// 4. lyrics.ovh plain-text fallback
///
/// Timing offsets are stored per track in SQLite and applied at read time.
/// Optional reader for embedded LRC / USLT tags on local files (Phase 5).
typedef EmbeddedLyricsReader = Future<String?> Function(Track track);

class LyricsRepository {
  LyricsRepository({
    Dio? dio,
    Dio? fallbackDio,
    LyricsCache? cache,
    EmbeddedLyricsReader? embeddedReader,
  })  : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: 'https://lrclib.net/api',
                headers: {
                  'User-Agent': 'MelofyMusicApp/1.2 (learning project)',
                },
                connectTimeout: const Duration(seconds: 10),
                receiveTimeout: const Duration(seconds: 10),
              ),
            ),
        _fallbackDio = fallbackDio ??
            Dio(
              BaseOptions(
                baseUrl: 'https://api.lyrics.ovh',
                connectTimeout: const Duration(seconds: 8),
                receiveTimeout: const Duration(seconds: 8),
              ),
            ),
        _cache = cache ?? LyricsCache(),
        _embeddedReader = embeddedReader;

  final Dio _dio;
  final Dio _fallbackDio;
  final LyricsCache _cache;
  final EmbeddedLyricsReader? _embeddedReader;

  /// In-flight / completed fetches keyed by track id.
  final _memory = <String, Future<Lyrics?>>{};

  /// Tracks currently being prefetched (avoid stampede).
  final _prefetching = <String>{};

  bool _legacyMigrated = false;

  LyricsCache get cache => _cache;

  Future<void> _ensureLegacyMigrated() async {
    if (_legacyMigrated) return;
    _legacyMigrated = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      final keys = prefs
          .getKeys()
          .where((k) => k.startsWith('lyric_lrc_') || k.startsWith('lyric_plain_'))
          .toList();
      if (keys.isEmpty) return;
      final map = <String, String>{
        for (final k in keys)
          if (prefs.getString(k) != null) k: prefs.getString(k)!,
      };
      await _cache.importLegacyPrefs(
        map,
        removeKey: prefs.remove,
      );
    } catch (_) {}
  }

  /// Full-text / snippet search against LRCLIB.
  ///
  /// Network and server errors are thrown, so that callers can tell them
  /// apart from a search with no matches.
  Future<List<LyricSearchHit>> search(String query, {int limit = 20}) async {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final res = await _dio.get<List<dynamic>>(
      '/search',
      queryParameters: {'q': q},
    );
    final hits = <LyricSearchHit>[];
    for (final item in res.data ?? const []) {
      if (item is! Map<String, dynamic>) continue;
      if (item['instrumental'] == true) continue;
      final plain = (item['plainLyrics'] as String?)?.trim();
      final synced = (item['syncedLyrics'] as String?)?.trim();
      final body = (synced?.isNotEmpty == true ? synced : plain) ?? '';
      if (body.isEmpty) continue;
      final snip = LrcParser.snippetFor(body, q);
      hits.add(
        LyricSearchHit(
          id: '${item['id']}',
          title: (item['trackName'] as String?)?.trim() ?? 'Unknown',
          artist: (item['artistName'] as String?)?.trim() ?? 'Unknown',
          album: (item['albumName'] as String?)?.trim() ?? '',
          duration: Duration(seconds: (item['duration'] as num?)?.round() ?? 0),
          snippet: snip.snippet,
          matchLine: snip.matchLine,
          hasSynced: synced != null && synced.isNotEmpty,
          plainLyrics: plain,
          syncedLyrics: synced,
        ),
      );
      if (hits.length >= limit) break;
    }
    return hits;
  }

  /// Returns null when no lyrics exist for the track.
  Future<Lyrics?> fetch(Track track) {
    return _memory.putIfAbsent(track.id, () async {
      try {
        await _ensureLegacyMigrated();
        final offsetMs = await _cache.offsetMs(track.id);
        final offset = Duration(milliseconds: offsetMs);

        final cached = await _cache.get(track.id);
        final fromCache = _lyricsFromCache(cached);
        if (fromCache != null) {
          return fromCache.withOffset(offset);
        }

        final embedded = await _fetchEmbedded(track);
        if (embedded != null) return embedded.withOffset(offset);

        final remote = await _fetchRemote(track);
        if (remote == null) return null;
        return remote.withOffset(offset);
      } catch (_) {
        _memory.remove(track.id);
        rethrow;
      }
    });
  }

  /// Warm cache for the next [count] tracks after [currentIndex].
  Future<void> prefetchQueue(
    List<Track> queue,
    int? currentIndex, {
    int count = 2,
  }) async {
    if (queue.isEmpty || currentIndex == null) return;
    final targets = <Track>[];
    for (var i = 1; i <= count; i++) {
      final idx = currentIndex + i;
      if (idx >= queue.length) break;
      targets.add(queue[idx]);
    }
    for (final track in targets) {
      if (_memory.containsKey(track.id) || _prefetching.contains(track.id)) {
        continue;
      }
      _prefetching.add(track.id);
      // Fire-and-forget; errors stay local.
      fetch(track).whenComplete(() => _prefetching.remove(track.id));
    }
  }

  Future<int> offsetMsFor(String trackId) => _cache.offsetMs(trackId);

  Future<void> setOffsetMs(String trackId, int offsetMs) async {
    await _cache.setOffsetMs(trackId, offsetMs);
    // Invalidate memory so next fetch reapplies the new offset.
    _memory.remove(trackId);
  }

  /// Drops the in-memory future for one track so the next [fetch] reloads.
  void invalidate(String trackId) => _memory.remove(trackId);

  Future<void> clearCache() async {
    _memory.clear();
    await _cache.clear();
  }

  Lyrics? _lyricsFromCache(CachedLyrics? cached) {
    if (cached == null) return null;
    final synced = cached.syncedLrc?.trim();
    if (synced != null && synced.isNotEmpty) {
      var lines = LrcParser.parse(synced);
      var hasTranslation = false;
      final translation = cached.translationText?.trim();
      if (translation != null && translation.isNotEmpty) {
        if (!_sameBody(lines, LrcParser.parsePlain(translation))) {
          lines = LrcParser.attachTranslation(lines, translation);
          hasTranslation = lines.any((l) => l.translation != null);
        }
      } else {
        final plain = cached.plainText?.trim();
        if (plain != null && plain.isNotEmpty) {
          final plainLines = LrcParser.parsePlain(plain);
          if (plainLines.length == lines.length &&
              !_sameBody(lines, plainLines)) {
            lines = LrcParser.attachTranslation(lines, plain);
            hasTranslation = true;
          }
        }
      }
      if (lines.isNotEmpty) {
        return Lyrics(
          lines,
          source: LyricsSource.cache,
          hasTranslation: hasTranslation,
        );
      }
    }
    final plain = cached.plainText?.trim();
    if (plain != null && plain.isNotEmpty) {
      final lines = LrcParser.parsePlain(plain);
      if (lines.isNotEmpty) {
        return Lyrics(lines, source: LyricsSource.cache);
      }
    }
    return null;
  }

  Future<Lyrics?> _fetchEmbedded(Track track) async {
    final reader = _embeddedReader;
    if (reader == null) return null;
    try {
      final raw = await reader(track);
      if (raw == null || raw.trim().isEmpty) return null;
      final trimmed = raw.trim();
      final looksSynced = trimmed.contains(RegExp(r'\[\d+:\d+'));
      if (looksSynced) {
        final lines = LrcParser.parse(trimmed);
        if (lines.isEmpty) return null;
        await _cache.put(
          trackId: track.id,
          syncedLrc: trimmed,
          source: LyricsSource.embedded,
        );
        return Lyrics(lines, source: LyricsSource.embedded);
      }
      final lines = LrcParser.parsePlain(trimmed);
      if (lines.isEmpty) return null;
      await _cache.put(
        trackId: track.id,
        plainText: trimmed,
        source: LyricsSource.embedded,
      );
      return Lyrics(lines, source: LyricsSource.embedded);
    } catch (_) {
      return null;
    }
  }

  Future<Lyrics?> _fetchRemote(Track track) async {
    final fromLrclib = await _fetchLrclib(track);
    if (fromLrclib != null) return fromLrclib;
    return _fetchLyricsOvh(track);
  }

  Future<Lyrics?> _fetchLrclib(Track track) async {
    final artist = track.artist.split(',').first.trim();
    try {
      final res = await _dio.get<Map<String, dynamic>>(
        '/get',
        queryParameters: {
          'track_name': track.title,
          'artist_name': artist,
          if (track.duration > Duration.zero)
            'duration': track.duration.inSeconds,
        },
      );
      final lyrics = await _persistAndParse(track.id, res.data, LyricsSource.lrclib);
      if (lyrics != null) return lyrics;
    } on DioException catch (e) {
      if (e.response?.statusCode != 404) {
        // Fall through to search / ovh on network-ish failures too.
      }
    } catch (_) {}

    try {
      final res = await _dio.get<List<dynamic>>(
        '/search',
        queryParameters: {
          'track_name': track.title,
          'artist_name': artist,
        },
      );
      for (final item in res.data ?? const []) {
        if (item is! Map<String, dynamic>) continue;
        final lyrics =
            await _persistAndParse(track.id, item, LyricsSource.lrclib);
        if (lyrics != null) return lyrics;
      }
    } catch (_) {}
    return null;
  }

  Future<Lyrics?> _fetchLyricsOvh(Track track) async {
    final artist = track.artist.split(',').first.trim();
    if (artist.isEmpty || track.title.trim().isEmpty) return null;
    try {
      final path =
          '/v1/${Uri.encodeComponent(artist)}/${Uri.encodeComponent(track.title)}';
      final res = await _fallbackDio.get<Map<String, dynamic>>(path);
      final lyricsText = (res.data?['lyrics'] as String?)?.trim();
      if (lyricsText == null || lyricsText.isEmpty) return null;
      // Normalize CRLF and common "\\n" payloads.
      final plain = lyricsText.replaceAll('\\n', '\n').replaceAll('\r\n', '\n');
      await _cache.put(
        trackId: track.id,
        plainText: plain,
        source: LyricsSource.lyricsOvh,
      );
      final lines = LrcParser.parsePlain(plain);
      if (lines.isEmpty) return null;
      return Lyrics(lines, source: LyricsSource.lyricsOvh);
    } catch (_) {
      return null;
    }
  }

  Future<Lyrics?> _persistAndParse(
    String trackId,
    Map<String, dynamic>? json,
    LyricsSource source,
  ) async {
    if (json == null || json['instrumental'] == true) return null;
    final synced = (json['syncedLyrics'] as String?)?.trim();
    final plain = (json['plainLyrics'] as String?)?.trim();

    if (synced != null && synced.isNotEmpty) {
      var lines = LrcParser.parse(synced);
      var hasTranslation = false;
      if (plain != null && plain.isNotEmpty) {
        final plainLines = LrcParser.parsePlain(plain);
        // Use plain as romanization/translation when line counts match.
        if (plainLines.length == lines.length &&
            !_sameBody(lines, plainLines)) {
          lines = LrcParser.attachTranslation(lines, plain);
          hasTranslation = true;
        }
      }
      if (lines.isEmpty) return null;
      await _cache.put(
        trackId: trackId,
        syncedLrc: synced,
        plainText: plain,
        translationText: hasTranslation ? plain : null,
        source: source,
      );
      return Lyrics(
        lines,
        source: source,
        hasTranslation: hasTranslation,
      );
    }

    if (plain != null && plain.isNotEmpty) {
      final lines = LrcParser.parsePlain(plain);
      if (lines.isEmpty) return null;
      await _cache.put(
        trackId: trackId,
        plainText: plain,
        source: source,
      );
      return Lyrics(lines, source: source);
    }
    return null;
  }

  bool _sameBody(List<LyricLine> a, List<LyricLine> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i].text.trim().toLowerCase() != b[i].text.trim().toLowerCase()) {
        return false;
      }
    }
    return true;
  }
}
