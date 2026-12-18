import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum AppThemeMode {
  system,
  dark,
  light,
  dynamicTab;

  String get label {
    switch (this) {
      case AppThemeMode.system:
        return 'System Default';
      case AppThemeMode.dark:
        return 'Dark (Melofy Ink)';
      case AppThemeMode.light:
        return 'Light (Melofy Paper)';
      case AppThemeMode.dynamicTab:
        return 'Dynamic per Tab';
    }
  }

  String get description {
    switch (this) {
      case AppThemeMode.system:
        return 'Follow your device system dark/light theme setting.';
      case AppThemeMode.dark:
        return 'Pure ink-black aesthetic across all app screens.';
      case AppThemeMode.light:
        return 'Warm paper off-white aesthetic across all app screens.';
      case AppThemeMode.dynamicTab:
        return 'Signature design alternating light and dark per tab.';
    }
  }
}

class ThemeModeController extends ChangeNotifier {
  ThemeModeController(this._prefs) {
    final modeName = _prefs.getString(_kThemeMode);
    if (modeName != null) {
      _mode = AppThemeMode.values.firstWhere(
        (e) => e.name == modeName,
        orElse: () => AppThemeMode.dynamicTab,
      );
    } else {
      _mode = AppThemeMode.dynamicTab;
    }
  }

  static Future<ThemeModeController> load() async {
    final prefs = await SharedPreferences.getInstance();
    return ThemeModeController(prefs);
  }

  static const _kThemeMode = 'app_theme_mode';

  final SharedPreferences _prefs;
  AppThemeMode _mode = AppThemeMode.dynamicTab;

  AppThemeMode get mode => _mode;

  Future<void> setMode(AppThemeMode newMode) async {
    if (_mode == newMode) return;
    _mode = newMode;
    await _prefs.setString(_kThemeMode, newMode.name);
    notifyListeners();
  }
}
