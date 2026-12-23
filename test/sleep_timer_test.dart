import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/state/player_controller.dart';
import 'package:music_app/state/sleep_timer_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('SleepTimerController starts timer and tracks remaining duration', () async {
    SharedPreferences.setMockInitialValues({});
    final player = PlayerController();
    final timer = SleepTimerController(player);

    expect(timer.isActive, isFalse);
    expect(timer.preset, SleepTimerPreset.off);

    timer.startTimer(const Duration(minutes: 15), preset: SleepTimerPreset.min15);
    expect(timer.isActive, isTrue);
    expect(timer.preset, SleepTimerPreset.min15);
    expect(timer.remaining, const Duration(minutes: 15));

    timer.cancelTimer();
    expect(timer.isActive, isFalse);
    expect(timer.remaining, isNull);
    expect(player.volumeFadeFactor, 1.0);
  });

  test('SleepTimerController handles End of Track preset', () async {
    SharedPreferences.setMockInitialValues({});
    final player = PlayerController();
    final timer = SleepTimerController(player);

    timer.setEndOfTrack();
    expect(timer.isActive, isTrue);
    expect(timer.isEndOfTrack, isTrue);
    expect(timer.preset, SleepTimerPreset.endOfTrack);

    timer.cancelTimer();
    expect(timer.isActive, isFalse);
  });
}
