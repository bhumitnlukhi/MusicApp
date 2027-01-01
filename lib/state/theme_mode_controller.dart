import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppThemeMode {
  system('Follow phone', 'Matches your phone setting'),
  dark('Dark', 'Deep plum'),
  light('Light', 'Soft and bright');

  const AppThemeMode(this.label, this.description);

  final String label;
  final String description;
}

class ThemeModeController extends ChangeNotifier {
  ThemeModeController(this._prefs) {
    // Older versions also saved "dynamicTab", which no longer exists.
    _mode =
        AppThemeMode.values.asNameMap()[_prefs.getString(_kThemeMode)] ??
        AppThemeMode.system;
  }

  static Future<ThemeModeController> load() async {
    final prefs = await SharedPreferences.getInstance();
    return ThemeModeController(prefs);
  }

  static const _kThemeMode = 'app_theme_mode';

  final SharedPreferences _prefs;
  AppThemeMode _mode = AppThemeMode.system;

  AppThemeMode get mode => _mode;

  Future<void> setMode(AppThemeMode newMode) async {
    if (_mode == newMode) return;
    _mode = newMode;
    await _prefs.setString(_kThemeMode, newMode.name);
    notifyListeners();
  }
}
