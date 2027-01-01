import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum EqualizerPreset {
  flat('Flat', [0.0, 0.0, 0.0, 0.0, 0.0]),
  bassBoost('Bass Boost', [6.0, 4.5, 1.0, 0.0, -1.5]),
  trebleBoost('Treble Boost', [-1.5, 0.0, 1.0, 4.5, 6.0]),
  vocal('Vocal', [-2.0, 2.0, 5.0, 3.0, -1.0]),
  rock('Rock', [4.5, 2.5, -1.0, 2.5, 4.5]),
  pop('Pop', [-1.0, 2.0, 4.5, 2.0, -1.0]),
  metal('Heavy Metal', [5.5, 3.5, 0.0, 4.5, 5.5]),
  jazz('Jazz', [3.5, 2.0, 1.0, 2.0, 3.5]),
  acoustic('Acoustic', [3.5, 2.0, 1.0, 2.0, 2.5]),
  custom('Custom', [0.0, 0.0, 0.0, 0.0, 0.0]);

  const EqualizerPreset(this.label, this.defaultGains);
  final String label;
  final List<double> defaultGains;
}

class EqualizerBandInfo {
  const EqualizerBandInfo({
    required this.index,
    required this.frequencyLabel,
    required this.name,
  });

  final int index;
  final String frequencyLabel;
  final String name;
}

const List<EqualizerBandInfo> equalizerBands = [
  EqualizerBandInfo(index: 0, frequencyLabel: '60 Hz', name: 'Sub Bass'),
  EqualizerBandInfo(index: 1, frequencyLabel: '230 Hz', name: 'Bass'),
  EqualizerBandInfo(index: 2, frequencyLabel: '910 Hz', name: 'Midrange'),
  EqualizerBandInfo(index: 3, frequencyLabel: '3.6 kHz', name: 'Upper Mid'),
  EqualizerBandInfo(index: 4, frequencyLabel: '14 kHz', name: 'Treble'),
];

/// Controls the 5-band Equalizer settings and persists preferences.
class EqualizerController extends ChangeNotifier {
  EqualizerController(this._prefs, {AndroidEqualizer? androidEqualizer})
      : _androidEqualizer = androidEqualizer {
    _loadFromPrefs();
  }

  static const _kEnabled = 'eq_enabled';
  static const _kPreset = 'eq_preset';
  static const _kGains = 'eq_gains';

  final SharedPreferences _prefs;
  final AndroidEqualizer? _androidEqualizer;

  bool _enabled = false;
  EqualizerPreset _preset = EqualizerPreset.flat;
  List<double> _gains = List.of(EqualizerPreset.flat.defaultGains);

  /// The equalizer is an Android system effect. There is none on iPhone.
  static bool get isSupported =>
      defaultTargetPlatform == TargetPlatform.android;

  bool get enabled => _enabled;
  EqualizerPreset get preset => _preset;
  List<double> get gains => List.unmodifiable(_gains);

  static Future<EqualizerController> load({AndroidEqualizer? androidEqualizer}) async {
    final prefs = await SharedPreferences.getInstance();
    return EqualizerController(prefs, androidEqualizer: androidEqualizer);
  }

  void _loadFromPrefs() {
    _enabled = _prefs.getBool(_kEnabled) ?? false;
    final presetName = _prefs.getString(_kPreset);
    if (presetName != null) {
      _preset = EqualizerPreset.values.firstWhere(
        (p) => p.name == presetName,
        orElse: () => EqualizerPreset.flat,
      );
    }
    final gainsJson = _prefs.getString(_kGains);
    if (gainsJson != null) {
      try {
        final List<dynamic> list = jsonDecode(gainsJson);
        if (list.length == 5) {
          _gains = list.map((e) => (e as num).toDouble().clamp(-12.0, 12.0)).toList();
        }
      } catch (_) {}
    } else {
      _gains = List.of(_preset.defaultGains);
    }
    _applyToHardware();
  }

  Future<void> setEnabled(bool value) async {
    if (_enabled == value) return;
    _enabled = value;
    await _prefs.setBool(_kEnabled, _enabled);
    _applyToHardware();
    notifyListeners();
  }

  Future<void> setPreset(EqualizerPreset newPreset) async {
    _preset = newPreset;
    if (newPreset != EqualizerPreset.custom) {
      _gains = List.of(newPreset.defaultGains);
    }
    await _prefs.setString(_kPreset, _preset.name);
    await _prefs.setString(_kGains, jsonEncode(_gains));
    _applyToHardware();
    notifyListeners();
  }

  Future<void> setBandGain(int bandIndex, double gainDb) async {
    if (bandIndex < 0 || bandIndex >= _gains.length) return;
    final clamped = gainDb.clamp(-12.0, 12.0);
    _gains[bandIndex] = clamped;
    _preset = EqualizerPreset.custom;
    await _prefs.setString(_kPreset, _preset.name);
    await _prefs.setString(_kGains, jsonEncode(_gains));
    _applyToHardware();
    notifyListeners();
  }

  Future<void> reset() async {
    _enabled = false;
    _preset = EqualizerPreset.flat;
    _gains = List.of(EqualizerPreset.flat.defaultGains);
    await _prefs.setBool(_kEnabled, false);
    await _prefs.setString(_kPreset, _preset.name);
    await _prefs.setString(_kGains, jsonEncode(_gains));
    _applyToHardware();
    notifyListeners();
  }

  Future<void> _applyToHardware() async {
    final eq = _androidEqualizer;
    if (eq == null) return;
    try {
      await eq.setEnabled(_enabled);
      final params = await eq.parameters;
      final bands = params.bands;
      final minDb = params.minDecibels;
      final maxDb = params.maxDecibels;
      for (var i = 0; i < bands.length && i < _gains.length; i++) {
        final band = bands[i];
        final gainDb = _enabled ? _gains[i] : 0.0;
        final targetGain = gainDb.clamp(minDb, maxDb);
        await band.setGain(targetGain);
      }
    } catch (e) {
      debugPrint('AndroidEqualizer hardware update warning: $e');
    }
  }
}
