import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists recent search query strings locally on device.
class SearchHistoryStore extends ChangeNotifier {
  SearchHistoryStore(this._prefs) {
    _load();
  }

  static const _kSearchHistory = 'search_history';
  static const int maxEntries = 15;

  final SharedPreferences _prefs;
  List<String> _history = [];

  List<String> get history => List.unmodifiable(_history);

  static Future<SearchHistoryStore> load() async {
    final prefs = await SharedPreferences.getInstance();
    return SearchHistoryStore(prefs);
  }

  void _load() {
    final list = _prefs.getStringList(_kSearchHistory);
    if (list != null) {
      _history = List.of(list);
    }
  }

  Future<void> addSearch(String query) async {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return;

    // Remove duplicates ignoring case
    _history.removeWhere((q) => q.toLowerCase() == trimmed.toLowerCase());
    _history.insert(0, trimmed);

    if (_history.length > maxEntries) {
      _history = _history.sublist(0, maxEntries);
    }

    await _prefs.setStringList(_kSearchHistory, _history);
    notifyListeners();
  }

  Future<void> removeSearch(String query) async {
    _history.removeWhere((q) => q.toLowerCase() == query.trim().toLowerCase());
    await _prefs.setStringList(_kSearchHistory, _history);
    notifyListeners();
  }

  Future<void> clearAll() async {
    _history.clear();
    await _prefs.remove(_kSearchHistory);
    notifyListeners();
  }
}
