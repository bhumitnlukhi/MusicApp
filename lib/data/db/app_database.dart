import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';

import '../../recommendation/models.dart';

/// On-device taste, events, blocks, and co-occurrence graph.
///
/// Separate from [melofy_lyrics.db] so Phase 2 lyrics schema stays untouched.
class TasteStore {
  TasteStore({Database? database})
      : _dbOverride = database,
        _memory = false;

  /// Pure Dart store for tests — no sqflite or path_provider.
  TasteStore.memory()
      : _dbOverride = null,
        _memory = true;

  final Database? _dbOverride;
  final bool _memory;
  Database? _db;

  final List<RecEvent> _memEvents = [];
  final Set<String> _memBlockedTracks = {};
  final Set<String> _memBlockedArtists = {};
  TasteProfile _memProfile = TasteProfile.empty;
  Map<String, Map<String, double>> _memCoOccur = {};

  static const _dbName = 'melofy_taste.db';
  static const _version = 2;
  static const softEventCap = 50000;

  static const _kLegacyEvents = 'rec_events';
  static const _kLegacyBlockedTracks = 'rec_blocked_tracks';
  static const _kLegacyBlockedArtists = 'rec_blocked_artists';
  static const _kMigrated = 'taste_store_migrated_v1';

  Future<Database> get _database async {
    final override = _dbOverride;
    if (override != null) return override;
    if (_db != null) return _db!;
    final dir = await getApplicationDocumentsDirectory();
    final path = p.join(dir.path, _dbName);
    _db = await openDatabase(
      path,
      version: _version,
      onConfigure: (db) async {
        try {
          await db.rawQuery('PRAGMA journal_mode = WAL');
          await db.rawQuery('PRAGMA synchronous = NORMAL');
        } catch (_) {}
      },
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE listening_events (
            id TEXT PRIMARY KEY NOT NULL,
            type TEXT NOT NULL,
            at INTEGER NOT NULL,
            session_id TEXT NOT NULL,
            track_id TEXT,
            artist_id TEXT,
            artist TEXT,
            query TEXT,
            position_ms INTEGER,
            duration_ms INTEGER,
            source TEXT,
            language TEXT
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_events_at ON listening_events(at)',
        );
        await db.execute(
          'CREATE INDEX idx_events_track ON listening_events(track_id)',
        );
        await db.execute(
          'CREATE INDEX idx_events_artist ON listening_events(artist)',
        );
        await db.execute(
          'CREATE INDEX idx_events_session ON listening_events(session_id)',
        );
        await db.execute(
          'CREATE INDEX idx_events_type ON listening_events(type)',
        );
        await db.execute('''
          CREATE TABLE blocked_tracks (
            track_id TEXT PRIMARY KEY NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE blocked_artists (
            artist TEXT PRIMARY KEY NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE taste_profile (
            id INTEGER PRIMARY KEY NOT NULL CHECK (id = 1),
            languages_json TEXT NOT NULL,
            artist_ids_json TEXT NOT NULL,
            artist_names_json TEXT NOT NULL,
            genres_json TEXT NOT NULL,
            completed_at INTEGER
          )
        ''');
        await db.execute('''
          CREATE TABLE track_co_occurrences (
            track_a TEXT NOT NULL,
            track_b TEXT NOT NULL,
            weight REAL NOT NULL,
            PRIMARY KEY (track_a, track_b)
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_co_a ON track_co_occurrences(track_a)',
        );
        await _createImpressions(db);
      },
      onUpgrade: (db, oldVersion, newVersion) async {
        // The table was added in 1.5.0 without a version bump, so a version 1
        // file may or may not have it already.
        if (oldVersion < 2) await _createImpressions(db);
      },
      onOpen: (db) async {
        try {
          await _pruneImpressions(db);
        } catch (e) {
          debugPrint('Could not prune impressions: $e');
        }
      },
    );
    return _db!;
  }

  static const impressionMaxAge = Duration(days: 90);

  static Future<void> _pruneImpressions(Database db) => db.delete(
        'recommendation_impressions',
        where: 'at < ?',
        whereArgs: [
          DateTime.now().subtract(impressionMaxAge).millisecondsSinceEpoch,
        ],
      );

  static Future<void> _createImpressions(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS recommendation_impressions (
        id TEXT PRIMARY KEY NOT NULL,
        item_id TEXT NOT NULL,
        section_id TEXT NOT NULL,
        at INTEGER NOT NULL,
        was_played INTEGER NOT NULL DEFAULT 0
      )
    ''');
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_impressions_item '
      'ON recommendation_impressions(item_id)',
    );
  }

  Future<void> insertEvent(RecEvent event) async {
    if (_memory) {
      _memEvents.removeWhere((e) => e.id == event.id);
      _memEvents.add(event);
      return;
    }
    final db = await _database;
    await db.insert(
      'listening_events',
      _eventToRow(event),
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> insertEvents(List<RecEvent> events) async {
    if (events.isEmpty) return;
    if (_memory) {
      for (final event in events) {
        _memEvents.removeWhere((e) => e.id == event.id);
        _memEvents.add(event);
      }
      return;
    }
    final db = await _database;
    final batch = db.batch();
    for (final event in events) {
      batch.insert(
        'listening_events',
        _eventToRow(event),
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    }
    await batch.commit(noResult: true);
  }

  Future<void> deleteEvents(List<String> ids) async {
    if (ids.isEmpty) return;
    if (_memory) {
      _memEvents.removeWhere((e) => ids.contains(e.id));
      return;
    }
    final db = await _database;
    await db.delete(
      'listening_events',
      where: 'id IN (${List.filled(ids.length, '?').join(',')})',
      whereArgs: ids,
    );
  }

  Future<List<RecEvent>> loadAllEvents() async {
    if (_memory) {
      final copy = List<RecEvent>.from(_memEvents)
        ..sort((a, b) => a.at.compareTo(b.at));
      return copy;
    }
    final db = await _database;
    final rows = await db.query('listening_events', orderBy: 'at ASC');
    return [for (final row in rows) _eventFromRow(row)];
  }

  Future<List<RecEvent>> loadRecentEvents({int limit = 5000}) async {
    if (_memory) {
      final copy = List<RecEvent>.from(_memEvents)
        ..sort((a, b) => b.at.compareTo(a.at));
      return copy.take(limit).toList().reversed.toList();
    }
    final db = await _database;
    final rows = await db.query(
      'listening_events',
      orderBy: 'at DESC',
      limit: limit,
    );
    return [for (final row in rows.reversed) _eventFromRow(row)];
  }

  Future<List<RecEvent>> loadEventsSince(DateTime since) async {
    if (_memory) {
      return [
        for (final e in _memEvents)
          if (!e.at.isBefore(since)) e,
      ]..sort((a, b) => a.at.compareTo(b.at));
    }
    final db = await _database;
    final rows = await db.query(
      'listening_events',
      where: 'at >= ?',
      whereArgs: [since.millisecondsSinceEpoch],
      orderBy: 'at ASC',
    );
    return [for (final row in rows) _eventFromRow(row)];
  }

  Future<int> eventCount() async {
    if (_memory) return _memEvents.length;
    final db = await _database;
    final result = await db.rawQuery(
      'SELECT COUNT(*) AS c FROM listening_events',
    );
    return (result.first['c'] as int?) ?? 0;
  }

  /// Drop oldest rows when over [softEventCap].
  Future<int> pruneEvents({int max = softEventCap}) async {
    final count = await eventCount();
    if (count <= max) return 0;
    final drop = count - max;
    if (_memory) {
      _memEvents.sort((a, b) => a.at.compareTo(b.at));
      _memEvents.removeRange(0, drop);
      return drop;
    }
    final db = await _database;
    await db.rawDelete(
      '''
      DELETE FROM listening_events WHERE id IN (
        SELECT id FROM listening_events ORDER BY at ASC LIMIT ?
      )
      ''',
      [drop],
    );
    return drop;
  }

  Future<({Set<String> tracks, Set<String> artists})> loadBlocks() async {
    if (_memory) {
      return (
        tracks: Set<String>.from(_memBlockedTracks),
        artists: Set<String>.from(_memBlockedArtists),
      );
    }
    final db = await _database;
    final trackRows = await db.query('blocked_tracks');
    final artistRows = await db.query('blocked_artists');
    return (
      tracks: {for (final r in trackRows) r['track_id'] as String},
      artists: {for (final r in artistRows) r['artist'] as String},
    );
  }

  Future<void> replaceBlocks({
    required Set<String> tracks,
    required Set<String> artists,
  }) async {
    if (_memory) {
      _memBlockedTracks
        ..clear()
        ..addAll(tracks);
      _memBlockedArtists
        ..clear()
        ..addAll(artists);
      return;
    }
    final db = await _database;
    final batch = db.batch();
    batch.delete('blocked_tracks');
    batch.delete('blocked_artists');
    for (final id in tracks) {
      batch.insert('blocked_tracks', {'track_id': id});
    }
    for (final artist in artists) {
      batch.insert('blocked_artists', {'artist': artist});
    }
    await batch.commit(noResult: true);
  }

  Future<TasteProfile> loadTasteProfile() async {
    if (_memory) return _memProfile;
    final db = await _database;
    final rows = await db.query('taste_profile', where: 'id = 1', limit: 1);
    if (rows.isEmpty) return TasteProfile.empty;
    final row = rows.first;
    return TasteProfile(
      languages: _decodeStringList(row['languages_json'] as String?),
      artistIds: _decodeStringList(row['artist_ids_json'] as String?),
      artistNames: _decodeStringList(row['artist_names_json'] as String?),
      genres: _decodeStringList(row['genres_json'] as String?),
      completedAt: row['completed_at'] == null
          ? null
          : DateTime.fromMillisecondsSinceEpoch(row['completed_at'] as int),
    );
  }

  Future<void> saveTasteProfile(TasteProfile profile) async {
    if (_memory) {
      _memProfile = profile;
      return;
    }
    final db = await _database;
    await db.insert(
      'taste_profile',
      {
        'id': 1,
        'languages_json': jsonEncode(profile.languages),
        'artist_ids_json': jsonEncode(profile.artistIds),
        'artist_names_json': jsonEncode(profile.artistNames),
        'genres_json': jsonEncode(profile.genres),
        'completed_at': profile.completedAt?.millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<void> clearTasteProfile() async {
    if (_memory) {
      _memProfile = TasteProfile.empty;
      return;
    }
    final db = await _database;
    await db.delete('taste_profile');
  }

  Future<void> upsertCoOccurrence(String a, String b, double weight) async {
    if (a.isEmpty || b.isEmpty || a == b) return;
    if (_memory) {
      _memCoOccur.putIfAbsent(a, () => {})[b] =
          (_memCoOccur[a]?[b] ?? 0) + weight;
      _memCoOccur.putIfAbsent(b, () => {})[a] =
          (_memCoOccur[b]?[a] ?? 0) + weight;
      return;
    }
    final left = a.compareTo(b) <= 0 ? a : b;
    final right = a.compareTo(b) <= 0 ? b : a;
    final db = await _database;
    await db.rawInsert(
      '''
      INSERT INTO track_co_occurrences (track_a, track_b, weight)
      VALUES (?, ?, ?)
      ON CONFLICT(track_a, track_b) DO UPDATE SET weight = weight + excluded.weight
      ''',
      [left, right, weight],
    );
  }

  Future<void> replaceCoOccurrences(
    Map<String, Map<String, double>> graph,
  ) async {
    if (_memory) {
      _memCoOccur = {
        for (final e in graph.entries) e.key: Map<String, double>.from(e.value),
      };
      return;
    }
    final db = await _database;
    final batch = db.batch();
    batch.delete('track_co_occurrences');
    final seen = <String>{};
    for (final entry in graph.entries) {
      for (final neighbor in entry.value.entries) {
        final a = entry.key;
        final b = neighbor.key;
        if (a.isEmpty || b.isEmpty || a == b) continue;
        final left = a.compareTo(b) <= 0 ? a : b;
        final right = a.compareTo(b) <= 0 ? b : a;
        final key = '$left|$right';
        if (!seen.add(key)) continue;
        batch.insert('track_co_occurrences', {
          'track_a': left,
          'track_b': right,
          'weight': neighbor.value,
        });
      }
    }
    await batch.commit(noResult: true);
  }

  Future<Map<String, Map<String, double>>> loadCoOccurrences() async {
    if (_memory) {
      return {
        for (final e in _memCoOccur.entries)
          e.key: Map<String, double>.from(e.value),
      };
    }
    final db = await _database;
    final rows = await db.query('track_co_occurrences');
    final out = <String, Map<String, double>>{};
    for (final row in rows) {
      final a = row['track_a'] as String;
      final b = row['track_b'] as String;
      final w = (row['weight'] as num).toDouble();
      out.putIfAbsent(a, () => {})[b] = w;
      out.putIfAbsent(b, () => {})[a] = w;
    }
    return out;
  }

  Future<void> recordImpression(
    String itemId,
    String sectionId, {
    bool wasPlayed = false,
  }) async {
    if (itemId.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    final id = '$itemId:$sectionId:$now';
    if (_memory) return;
    try {
      final db = await _database;
      await db.insert(
        'recommendation_impressions',
        {
          'id': id,
          'item_id': itemId,
          'section_id': sectionId,
          'at': now,
          'was_played': wasPlayed ? 1 : 0,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
    } catch (_) {}
  }

  Future<Set<String>> loadRecentImpressionIds({int limit = 200}) async {
    if (_memory) return const {};
    try {
      final db = await _database;
      final rows = await db.query(
        'recommendation_impressions',
        columns: ['item_id'],
        orderBy: 'at DESC',
        limit: limit,
      );
      return {for (final row in rows) row['item_id'] as String};
    } catch (_) {
      return const {};
    }
  }

  Future<void> clearAll() async {
    if (_memory) {
      _memEvents.clear();
      _memBlockedTracks.clear();
      _memBlockedArtists.clear();
      _memProfile = TasteProfile.empty;
      _memCoOccur.clear();
      return;
    }
    final db = await _database;
    final batch = db.batch();
    batch.delete('listening_events');
    batch.delete('blocked_tracks');
    batch.delete('blocked_artists');
    batch.delete('taste_profile');
    batch.delete('track_co_occurrences');
    batch.delete('recommendation_impressions');
    await batch.commit(noResult: true);
  }

  /// One-shot SharedPreferences → SQLite migration for Phase 1/2 events.
  Future<bool> importLegacyPrefs([SharedPreferences? prefs]) async {
    final p = prefs ?? await SharedPreferences.getInstance();
    if (p.getBool(_kMigrated) ?? false) return false;

    final raw = p.getString(_kLegacyEvents);
    final events = <RecEvent>[];
    if (raw != null) {
      try {
        for (final item in jsonDecode(raw) as List) {
          events.add(RecEvent.fromJson(item as Map<String, dynamic>));
        }
      } catch (e) {
        debugPrint('Discarding corrupt legacy recommendation events: $e');
      }
    }
    if (events.isNotEmpty) {
      await insertEvents(events);
    }

    final tracks = p.getStringList(_kLegacyBlockedTracks) ?? const [];
    final artists = p.getStringList(_kLegacyBlockedArtists) ?? const [];
    if (tracks.isNotEmpty || artists.isNotEmpty) {
      await replaceBlocks(tracks: tracks.toSet(), artists: artists.toSet());
    }

    await p.remove(_kLegacyEvents);
    await p.remove(_kLegacyBlockedTracks);
    await p.remove(_kLegacyBlockedArtists);
    await p.setBool(_kMigrated, true);
    return events.isNotEmpty || tracks.isNotEmpty || artists.isNotEmpty;
  }

  Future<void> close() async {
    if (_memory) return;
    final override = _dbOverride;
    if (override != null) {
      await override.close();
      return;
    }
    await _db?.close();
    _db = null;
  }

  static Map<String, Object?> _eventToRow(RecEvent event) => {
        'id': event.id,
        'type': event.type.name,
        'at': event.at.millisecondsSinceEpoch,
        'session_id': event.sessionId,
        'track_id': event.trackId,
        'artist_id': event.artistId,
        'artist': event.artist,
        'query': event.query,
        'position_ms': event.positionMs,
        'duration_ms': event.durationMs,
        'source': event.source,
        'language': event.language,
      };

  static RecEvent _eventFromRow(Map<String, Object?> row) => RecEvent(
        id: row['id'] as String? ?? '',
        type: RecEventType.values.firstWhere(
          (t) => t.name == (row['type'] as String?),
          orElse: () => RecEventType.trackStarted,
        ),
        at: DateTime.fromMillisecondsSinceEpoch(row['at'] as int? ?? 0),
        sessionId: row['session_id'] as String? ?? '',
        trackId: row['track_id'] as String?,
        artistId: row['artist_id'] as String?,
        artist: row['artist'] as String?,
        query: row['query'] as String?,
        positionMs: row['position_ms'] as int?,
        durationMs: row['duration_ms'] as int?,
        source: row['source'] as String?,
        language: row['language'] as String?,
      );

  static List<String> _decodeStringList(String? raw) {
    if (raw == null || raw.isEmpty) return const [];
    try {
      return [for (final e in jsonDecode(raw) as List) '$e'];
    } catch (_) {
      return const [];
    }
  }
}
