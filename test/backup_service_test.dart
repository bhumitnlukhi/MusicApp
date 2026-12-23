import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/core/utils/backup_service.dart';
import 'package:music_app/data/search_history_store.dart';
import 'package:music_app/state/equalizer_controller.dart';
import 'package:music_app/state/library_controller.dart';
import 'package:music_app/state/stream_quality_controller.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
}
