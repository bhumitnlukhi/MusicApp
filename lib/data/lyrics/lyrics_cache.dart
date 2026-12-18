import 'dart:convert';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';

import '../models.dart';

/// Persistent lyrics store. One row per track id.
///
/// Schema is intentionally narrow so Phase 3 can migrate into a shared
/// Drift database without rewriting callers.
class LyricsCache {
  LyricsCache({Database? database}) : _dbOverride = database;

  final Database? _dbOverride;
  Database? _db;

  static const _dbName = 'melofy_lyrics.db';
  static const _version = 1;
  static const _table = 'lyrics_cache';

  Future<Database> get _database async {
    final override = _dbOverride;
    if (override != null) return override;
    if (_db != null) return _db!;
    final dir = await getApplicationDocumentsDirectory();
    final path = p.join(dir.path, _dbName);
    _db = await openDatabase(
      path,
      version: _version,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE $_table (
            track_id TEXT PRIMARY KEY NOT NULL,
            synced_lrc TEXT,
            plain_text TEXT,
            translation_text TEXT,
            source TEXT NOT NULL,
            offset_ms INTEGER NOT NULL DEFAULT 0,
            updated_at INTEGER NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_lyrics_updated ON $_table(updated_at)',
        );
      },
    );
    return _db!;
  }

  Future<CachedLyrics?> get(String trackId) async {
    final db = await _database;
    final rows = await db.query(
      _table,
      where: 'track_id = ?',
      whereArgs: [trackId],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    return CachedLyrics.fromRow(rows.first);
  }

  Future<void> put({
    required String trackId,
    String? syncedLrc,
    String? plainText,
    String? translationText,
    required LyricsSource source,
    int? offsetMs,
  }) async {
    final db = await _database;
    final existing = await get(trackId);
    await db.insert(
      _table,
      {
        'track_id': trackId,
        'synced_lrc': syncedLrc ?? existing?.syncedLrc,
        'plain_text': plainText ?? existing?.plainText,
        'translation_text': translationText ?? existing?.translationText,
        'source': source.name,
        'offset_ms': offsetMs ?? existing?.offsetMs ?? 0,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      conflictAlgorithm: ConflictAlgorithm.replace,
    );
  }

  Future<int> offsetMs(String trackId) async {
    final cached = await get(trackId);
    return cached?.offsetMs ?? 0;
  }

  Future<void> setOffsetMs(String trackId, int offsetMs) async {
    final db = await _database;
    final existing = await get(trackId);
    if (existing == null) {
      await db.insert(
        _table,
        {
          'track_id': trackId,
          'synced_lrc': null,
          'plain_text': null,
          'translation_text': null,
          'source': LyricsSource.unknown.name,
          'offset_ms': offsetMs,
          'updated_at': DateTime.now().millisecondsSinceEpoch,
        },
        conflictAlgorithm: ConflictAlgorithm.replace,
      );
      return;
    }
    await db.update(
      _table,
      {
        'offset_ms': offsetMs,
        'updated_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'track_id = ?',
      whereArgs: [trackId],
    );
  }

  Future<void> clear() async {
    final db = await _database;
    await db.delete(_table);
  }

  /// Migrate SharedPreferences keys from Phase 1 into SQLite once.
  Future<void> importLegacyPrefs(
    Map<String, String> prefs, {
    required Future<void> Function(String key) removeKey,
  }) async {
    for (final entry in prefs.entries) {
      final key = entry.key;
      if (key.startsWith('lyric_lrc_')) {
        final id = key.substring('lyric_lrc_'.length);
        await put(
          trackId: id,
          syncedLrc: entry.value,
          source: LyricsSource.cache,
        );
        await removeKey(key);
      } else if (key.startsWith('lyric_plain_')) {
        final id = key.substring('lyric_plain_'.length);
        await put(
          trackId: id,
          plainText: entry.value,
          source: LyricsSource.cache,
        );
        await removeKey(key);
      }
    }
  }

  Future<void> close() async {
    await _db?.close();
    _db = null;
  }
}

class CachedLyrics {
  const CachedLyrics({
    required this.trackId,
    this.syncedLrc,
    this.plainText,
    this.translationText,
    required this.source,
    required this.offsetMs,
  });

  final String trackId;
  final String? syncedLrc;
  final String? plainText;
  final String? translationText;
  final LyricsSource source;
  final int offsetMs;

  factory CachedLyrics.fromRow(Map<String, Object?> row) {
    final sourceName = row['source'] as String? ?? 'unknown';
    return CachedLyrics(
      trackId: row['track_id'] as String,
      syncedLrc: row['synced_lrc'] as String?,
      plainText: row['plain_text'] as String?,
      translationText: row['translation_text'] as String?,
      source: LyricsSource.values.firstWhere(
        (s) => s.name == sourceName,
        orElse: () => LyricsSource.unknown,
      ),
      offsetMs: (row['offset_ms'] as int?) ?? 0,
    );
  }

  Map<String, dynamic> toDebugJson() => {
        'trackId': trackId,
        'hasSynced': syncedLrc != null,
        'hasPlain': plainText != null,
        'offsetMs': offsetMs,
        'source': source.name,
        'meta': jsonEncode({'v': 1}),
      };
}
