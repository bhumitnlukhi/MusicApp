import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/db/app_database.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/in_memory_taste_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('a database from before 1.5.0 gets the impressions table', () async {
    ensureSqfliteFfi();
    final dir = await Directory.systemTemp.createTemp('melofy_upgrade');
    addTearDown(() => dir.delete(recursive: true));
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => dir.path,
        );

    // Create a current file, then turn it into the old one: version 1 and no
    // impressions table.
    final fresh = TasteStore();
    await fresh.recordImpression('before', 'home');
    expect(await fresh.loadRecentImpressionIds(), {'before'});
    await fresh.close();
    final old = await openDatabase(
      '${dir.path}${Platform.pathSeparator}melofy_taste.db',
    );
    await old.execute('DROP TABLE recommendation_impressions');
    await old.setVersion(1);
    await old.close();

    final upgraded = TasteStore();
    await upgraded.recordImpression('after', 'home');
    expect(await upgraded.loadRecentImpressionIds(), {'after'});

    await upgraded.clearAll();
    expect(await upgraded.loadRecentImpressionIds(), isEmpty);
    await upgraded.close();
  });
}
