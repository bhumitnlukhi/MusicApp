import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/db/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('opening the store drops impressions older than 90 days', () async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    final dir = Directory.systemTemp.createTempSync('melofy_prune');
    addTearDown(() => dir.deleteSync(recursive: true));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async => dir.path,
        );

    var store = TasteStore();
    await store.recordImpression('new', 's');
    await store.close();

    final db = await databaseFactory.openDatabase('${dir.path}/melofy_taste.db');
    await db.insert('recommendation_impressions', {
      'id': 'old',
      'item_id': 'old',
      'section_id': 's',
      'at': DateTime.now()
          .subtract(const Duration(days: 91))
          .millisecondsSinceEpoch,
    });
    await db.close();

    store = TasteStore();
    expect(await store.loadRecentImpressionIds(), {'new'});
    await store.close();
  });
}
