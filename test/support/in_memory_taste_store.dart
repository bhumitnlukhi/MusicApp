import 'package:music_app/data/db/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

var _ffiReady = false;
var _storeSeq = 0;

void ensureSqfliteFfi() {
  if (_ffiReady) return;
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  _ffiReady = true;
}

/// Pure Dart TasteStore — safe for widget tests (no path_provider / FFI).
TasteStore memoryTasteStore() => TasteStore.memory();

/// SQLite-backed in-memory TasteStore for persistence unit tests.
Future<TasteStore> inMemoryTasteStore([String? name]) async {
  ensureSqfliteFfi();
  // A plain name: ':' from inMemoryDatabasePath is not allowed on Windows.
  final path = 'mem_taste_${name ?? 't'}_${_storeSeq++}';
  await deleteDatabase(path);
  final db = await openDatabase(
    path,
    version: 1,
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
        'CREATE TABLE blocked_tracks (track_id TEXT PRIMARY KEY NOT NULL)',
      );
      await db.execute(
        'CREATE TABLE blocked_artists (artist TEXT PRIMARY KEY NOT NULL)',
      );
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
      await db.execute('''
        CREATE TABLE recommendation_impressions (
          id TEXT PRIMARY KEY NOT NULL,
          item_id TEXT NOT NULL,
          section_id TEXT NOT NULL,
          at INTEGER NOT NULL,
          was_played INTEGER NOT NULL DEFAULT 0
        )
      ''');
    },
  );
  return TasteStore(database: db);
}
