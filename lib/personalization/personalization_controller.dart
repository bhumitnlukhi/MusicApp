import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'language_profile.dart';
import 'languages.dart';
import 'location_source.dart';
import 'regions.dart';

/// Which music languages the listener gets, and why.
///
/// Signals: languages picked by hand, what has been played, the device's
/// language list, and (only if switched on) the region derived from a coarse
/// location. Coordinates are used once to look up a region and are never
/// stored or sent anywhere; only the region name and its languages are kept.
class PersonalizationController extends ChangeNotifier {
  PersonalizationController({
    LocationSource? location,
    List<DeviceLocale> Function()? deviceLocales,
    bool Function()? deviceIsInIndia,
  }) : _location = location ?? const DeviceLocationSource(),
       _deviceLocales = deviceLocales ?? _platformLocales,
       _deviceIsInIndia = deviceIsInIndia ?? _platformIsInIndia;

  final LocationSource _location;
  final List<DeviceLocale> Function() _deviceLocales;
  final bool Function() _deviceIsInIndia;

  static const _kManual = 'pers_manual_languages';
  static const _kUseRegion = 'pers_use_region';
  static const _kRegion = 'pers_region';
  static const _kRegionAt = 'pers_region_at';
  static const _kPromptDismissed = 'pers_region_prompt_dismissed';
  static const _regionTtl = Duration(hours: 12);

  SharedPreferences? _prefs;

  List<String> _manual = const [];
  bool _useRegion = false;
  Region? _region;
  DateTime? _regionAt;
  bool _promptDismissed = false;

  /// Listening weight per language. Wired by the recommender so the home
  /// feed follows what is actually played.
  Map<String, double> Function() history = () => const {};

  /// Languages picked by hand. Empty means automatic.
  List<String> get manualLanguages => List.unmodifiable(_manual);
  bool get useRegion => _useRegion;
  Region? get region => _region;
  bool get isAutomatic => _manual.isEmpty;

  /// Whether Home should offer "use my region". Only for listeners in India
  /// (the only place a region maps to a language), and only until they answer.
  bool get shouldOfferRegion =>
      _started && !_useRegion && !_promptDismissed && signals.inIndia;

  bool get _started => _starting != null;

  LanguageSignals get signals {
    final device = <String>[];
    var india = _deviceIsInIndia() || _region?.country == 'IN';
    for (final locale in _deviceLocales()) {
      final language = MusicLanguages.fromCode(locale.languageCode);
      if (language != null && !device.contains(language)) device.add(language);
      if (locale.countryCode == 'IN') india = true;
    }
    return LanguageSignals(
      manual: _manual,
      history: history(),
      region: _region?.languages ?? const [],
      deviceLanguages: device,
      inIndia: india,
    );
  }

  /// Ordered shortlist used for the catalog home, radio, and ranking.
  List<String> get languages => resolveLanguages(signals);

  /// Current time-of-day listening context: morning, afternoon, evening, late_night.
  String get timeOfDayContext {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) return 'morning';
    if (hour >= 12 && hour < 17) return 'afternoon';
    if (hour >= 17 && hour < 22) return 'evening';
    return 'late_night';
  }

  int get currentHourSlot => DateTime.now().hour;

  /// Short human description for settings, e.g. "Gujarat · Gujarati, Hindi".
  String get summary {
    final names = languages.map(MusicLanguages.label).join(', ');
    final place = _region?.name;
    return place == null ? names : '$place · $names';
  }

  Future<void>? _starting;

  /// Safe to call from several places; they all wait for the same load.
  Future<void> start() => _starting ??= _start();

  Future<void> _start() async {
    _prefs = await SharedPreferences.getInstance();
    _manual = [
      for (final l in _prefs!.getStringList(_kManual) ?? const <String>[])
        if (MusicLanguages.isSupported(l)) l,
    ];
    _useRegion = _prefs!.getBool(_kUseRegion) ?? false;
    _promptDismissed = _prefs!.getBool(_kPromptDismissed) ?? false;
    final rawRegion = _prefs!.getString(_kRegion);
    if (_useRegion && rawRegion != null) {
      try {
        _region = Region.fromJson(
          jsonDecode(rawRegion) as Map<String, dynamic>,
        );
        final at = _prefs!.getInt(_kRegionAt);
        _regionAt = at == null ? null : DateTime.fromMillisecondsSinceEpoch(at);
      } catch (e) {
        debugPrint('Discarding corrupt region: $e');
      }
    }
    notifyListeners();
    // Already-granted permission only: never prompt on launch.
    if (_useRegion) unawaited(refreshRegion());
  }

  Future<void> setManualLanguages(List<String> languages) async {
    _manual = [
      for (final l in languages)
        if (MusicLanguages.isSupported(l)) l.toLowerCase(),
    ].take(3).toList();
    await _prefs?.setStringList(_kManual, _manual);
    notifyListeners();
  }

  Future<void> dismissRegionPrompt() async {
    _promptDismissed = true;
    await _prefs?.setBool(_kPromptDismissed, true);
    notifyListeners();
  }

  /// Switches region-based languages on or off. Turning it on may show the
  /// system permission dialog. Returns the final status.
  Future<LocationStatus> setUseRegion(bool enabled) async {
    if (!enabled) {
      _useRegion = false;
      _region = null;
      _regionAt = null;
      await _prefs?.setBool(_kUseRegion, false);
      await _prefs?.remove(_kRegion);
      await _prefs?.remove(_kRegionAt);
      notifyListeners();
      return LocationStatus.ok;
    }
    final outcome = await _location.coarse(prompt: true);
    if (outcome.status != LocationStatus.ok || outcome.fix == null) {
      return outcome.status;
    }
    _useRegion = true;
    _promptDismissed = true;
    await _prefs?.setBool(_kUseRegion, true);
    await _applyFix(outcome.fix!);
    return LocationStatus.ok;
  }

  /// Re-reads the region at most every 12 hours, without prompting.
  Future<void> refreshRegion({bool force = false}) async {
    if (!_useRegion) return;
    final at = _regionAt;
    if (!force &&
        _region != null &&
        at != null &&
        DateTime.now().difference(at) < _regionTtl) {
      return;
    }
    final outcome = await _location.coarse(prompt: false);
    final fix = outcome.fix;
    if (outcome.status != LocationStatus.ok || fix == null) return;
    await _applyFix(fix);
  }

  Future<void> _applyFix(LocationFix fix) async {
    final next = RegionResolver.resolve(fix.lat, fix.lng);
    _regionAt = DateTime.now();
    final changed =
        next?.name != _region?.name ||
        !listEquals(next?.languages, _region?.languages);
    _region = next;
    if (next == null) {
      await _prefs?.remove(_kRegion);
    } else {
      await _prefs?.setString(_kRegion, jsonEncode(next.toJson()));
    }
    await _prefs?.setInt(_kRegionAt, _regionAt!.millisecondsSinceEpoch);
    if (changed) notifyListeners();
  }

  /// Wipes everything this controller stores.
  Future<void> reset() async {
    _manual = const [];
    _useRegion = false;
    _promptDismissed = false;
    _region = null;
    _regionAt = null;
    await _prefs?.remove(_kPromptDismissed);
    await _prefs?.remove(_kManual);
    await _prefs?.remove(_kUseRegion);
    await _prefs?.remove(_kRegion);
    await _prefs?.remove(_kRegionAt);
    notifyListeners();
  }

  static List<DeviceLocale> _platformLocales() => [
    for (final l in PlatformDispatcher.instance.locales)
      DeviceLocale(l.languageCode, l.countryCode),
  ];

  static bool _platformIsInIndia() {
    final now = DateTime.now();
    return now.timeZoneName == 'IST' &&
        now.timeZoneOffset == const Duration(hours: 5, minutes: 30);
  }
}

/// Plain language/country pair, so tests need no Flutter locale types.
class DeviceLocale {
  const DeviceLocale(this.languageCode, [this.countryCode]);
  final String languageCode;
  final String? countryCode;
}
