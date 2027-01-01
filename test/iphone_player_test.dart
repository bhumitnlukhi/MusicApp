import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/state/equalizer_controller.dart';
import 'package:music_app/state/player_controller.dart';

import 'support/fake_just_audio.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  tearDown(() => debugDefaultTargetPlatformOverride = null);

  // just_audio starts every effect on every platform. On iPhone the Android
  // equalizer call fails, and then no song plays at all.
  test('the Android equalizer exists on Android only', () {
    FakeJustAudio.install();
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(PlayerController().androidEqualizer, isNull);
    expect(EqualizerController.isSupported, isFalse);

    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(PlayerController().androidEqualizer, isNotNull);
    expect(EqualizerController.isSupported, isTrue);
  });
}
