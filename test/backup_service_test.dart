import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/core/utils/backup_service.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/data/search_history_store.dart';
import 'package:music_app/state/equalizer_controller.dart';
import 'package:music_app/state/library_controller.dart';
import 'package:music_app/state/stream_quality_controller.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_just_audio.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('BackupService exports and restores JSON state cleanly', (tester) async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final library = await LibraryController.load();
    final eq = EqualizerController(prefs);
    final quality = StreamQualityController(prefs);
    final searchHistory = SearchHistoryStore(prefs);

    await eq.setEnabled(true);
    await eq.setPreset(EqualizerPreset.rock);
    await searchHistory.addSearch('Coldplay');

    late String jsonBackup;

    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: library),
          ChangeNotifierProvider.value(value: eq),
          ChangeNotifierProvider.value(value: quality),
          ChangeNotifierProvider.value(value: searchHistory),
        ],
        child: Builder(
          builder: (context) {
            jsonBackup = BackupService.exportBackupJson(context);
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(jsonBackup, contains('Coldplay'));
    expect(jsonBackup, contains('rock'));

    // Reset local state
    await eq.reset();
    await searchHistory.clearAll();

    expect(eq.enabled, isFalse);
    expect(searchHistory.history, isEmpty);

    // Restore from JSON
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider.value(value: library),
          ChangeNotifierProvider.value(value: eq),
          ChangeNotifierProvider.value(value: quality),
          ChangeNotifierProvider.value(value: searchHistory),
        ],
        child: Builder(
          builder: (context) {
            BackupService.restoreBackupJson(context, jsonBackup);
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    await tester.pumpAndSettle();
    expect(eq.enabled, isTrue);
    expect(eq.preset, EqualizerPreset.rock);
    expect(searchHistory.history, contains('Coldplay'));
  });

  /// Fresh controllers on empty storage, plus the context that reaches them.
  Future<(BuildContext, LibraryController, EqualizerController,
      SearchHistoryStore)> freshApp(WidgetTester tester) async {
    SharedPreferences.resetStatic();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final library = await LibraryController.load();
    final eq = EqualizerController(prefs);
    final history = SearchHistoryStore(prefs);
    late BuildContext context;
    await tester.pumpWidget(
      MultiProvider(
        key: UniqueKey(),
        providers: [
          ChangeNotifierProvider.value(value: library),
          ChangeNotifierProvider.value(value: eq),
          ChangeNotifierProvider.value(value: StreamQualityController(prefs)),
          ChangeNotifierProvider.value(value: history),
        ],
        child: Builder(
          builder: (c) {
            context = c;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    return (context, library, eq, history);
  }

  testWidgets('a backup restores everything, in order, only once', (
    tester,
  ) async {
    final tracks = fakeTracks(3);
    var (context, library, eq, history) = await freshApp(tester);
    for (final t in tracks) {
      library.toggleLike(t);
      library.addRecent(t);
    }
    final playlist = library.createPlaylist('Road');
    library.addToPlaylist(playlist.id, tracks[0]);
    library.addToPlaylist(playlist.id, tracks[1]);
    library.toggleFollow(
      const ArtistSummary(id: 'ar', name: 'Artist', imageUrl: ''),
    );
    library.toggleSaveAlbum(
      const AlbumSummary(
        id: 'al',
        title: 'Album',
        artist: 'Artist',
        imageUrl: '',
        year: '2020',
      ),
    );
    await eq.setBandGain(0, 7);
    await eq.setBandGain(4, -3);
    await history.addSearch('first');
    await history.addSearch('second');
    final json = BackupService.exportBackupJson(context);

    (context, library, eq, history) = await freshApp(tester);
    expect(library.liked, isEmpty);
    expect(await BackupService.restoreBackupJson(context, json), isTrue);
    expect(await BackupService.restoreBackupJson(context, json), isTrue);

    expect([for (final t in library.liked) t.id], ['t2', 't1', 't0']);
    expect([for (final t in library.recent) t.id], ['t2', 't1', 't0']);
    expect(library.playlists, hasLength(1));
    expect(library.playlists.single.id, playlist.id);
    expect(
      [for (final t in library.playlists.single.tracks) t.id],
      ['t0', 't1'],
    );
    expect(library.followedArtists.single.id, 'ar');
    expect(library.savedAlbums.single.id, 'al');
    expect(eq.preset, EqualizerPreset.custom);
    expect(eq.gains, [7.0, 0.0, 0.0, 0.0, -3.0]);
    expect(history.history, ['second', 'first']);
  });

  testWidgets('a format 1 backup still restores', (tester) async {
    final (context, library, _, _) = await freshApp(tester);
    final old = jsonEncode({
      'version': '1.4.0',
      'likedTracks': [for (final t in fakeTracks(2)) t.toJson()],
      'playlists': [
        {'id': 'p1', 'name': 'Old', 'tracks': <Object>[]},
      ],
    });

    expect(await BackupService.restoreBackupJson(context, old), isTrue);
    expect([for (final t in library.liked) t.id], ['t0', 't1']);
    expect(library.playlists.single.name, 'Old');
  });

  test('the backup carries the app version', () {
    final pubspec = File('pubspec.yaml').readAsStringSync();
    expect(pubspec, contains('version: ${BackupService.version}+'));
  });
}
