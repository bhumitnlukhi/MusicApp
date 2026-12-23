import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/search_history_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('SearchHistoryStore initializes empty and adds queries with deduplication', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = SearchHistoryStore(prefs);

    expect(store.history, isEmpty);

    await store.addSearch('Taylor Swift');
    await store.addSearch('Acoustic Hits');
    await store.addSearch('taylor swift'); // Duplicate, case insensitive

    expect(store.history.length, 2);
    expect(store.history.first, 'taylor swift');
  });

  test('SearchHistoryStore removes search item and clears history', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = SearchHistoryStore(prefs);

    await store.addSearch('Rock');
    await store.addSearch('Pop');
    await store.addSearch('Jazz');

    expect(store.history.length, 3);

    await store.removeSearch('Pop');
    expect(store.history.length, 2);
    expect(store.history.contains('Pop'), isFalse);

    await store.clearAll();
    expect(store.history, isEmpty);
  });
}
