import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/state/equalizer_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('EqualizerController defaults to disabled and flat preset', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final controller = EqualizerController(prefs);

    expect(controller.enabled, isFalse);
    expect(controller.preset, EqualizerPreset.flat);
    expect(controller.gains, EqualizerPreset.flat.defaultGains);
  });

  test('EqualizerController preset selection updates gains', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final controller = EqualizerController(prefs);

    await controller.setEnabled(true);
    await controller.setPreset(EqualizerPreset.bassBoost);

    expect(controller.enabled, isTrue);
    expect(controller.preset, EqualizerPreset.bassBoost);
    expect(controller.gains, EqualizerPreset.bassBoost.defaultGains);
  });

  test('EqualizerController custom band gain clamping and custom preset switch', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final controller = EqualizerController(prefs);

    await controller.setEnabled(true);
    await controller.setBandGain(0, 15.0); // should clamp to 12.0

    expect(controller.preset, EqualizerPreset.custom);
    expect(controller.gains[0], 12.0);

    await controller.setBandGain(1, -20.0); // should clamp to -12.0
    expect(controller.gains[1], -12.0);
  });

  test('EqualizerController persistence across reloads', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final first = EqualizerController(prefs);
    await first.setEnabled(true);
    await first.setPreset(EqualizerPreset.rock);

    final second = EqualizerController(prefs);
    expect(second.enabled, isTrue);
    expect(second.preset, EqualizerPreset.rock);
    expect(second.gains, EqualizerPreset.rock.defaultGains);
  });

  test('EqualizerController reset restores flat defaults', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final controller = EqualizerController(prefs);
    await controller.setEnabled(true);
    await controller.setPreset(EqualizerPreset.metal);

    await controller.reset();
    expect(controller.enabled, isFalse);
    expect(controller.preset, EqualizerPreset.flat);
    expect(controller.gains, EqualizerPreset.flat.defaultGains);
  });
}
