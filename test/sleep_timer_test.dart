import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/state/player_controller.dart';
import 'package:music_app/state/sleep_timer_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_just_audio.dart';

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

  group('End of track', () {
    late FakeJustAudio audio;
    late PlayerController player;
    late SleepTimerController timer;

    setUp(() async {
      audio = FakeJustAudio.install();
      player = PlayerController();
      timer = SleepTimerController(player);
      await player.playTracks(fakeTracks(3));
      await FakePlayer.settle();
      timer.setEndOfTrack();
    });

    tearDown(() {
      timer.dispose();
      player.dispose();
    });

    test('a manual skip moves the timer and does not pause', () async {
      player.next();
      await FakePlayer.settle();
      expect(player.current!.id, 't1');
      expect(player.isPlaying, isTrue);
      expect(timer.isEndOfTrack, isTrue);
    });

    test('pauses just before the song ends, so the next never starts', () async {
      audio.player!.position =
          FakePlayer.length - const Duration(milliseconds: 150);
      audio.player!.emit();
      await Future<void>.delayed(const Duration(milliseconds: 250));
      expect(player.isPlaying, isFalse);
      expect(player.current!.id, 't0');
      expect(timer.isActive, isFalse);
    });

    test('a missed end stops the next song at its start', () async {
      // Jumps over the watched window, straight to the next song.
      await audio.player!.finishSong();
      expect(player.isPlaying, isFalse);
      expect(player.position, Duration.zero);
      expect(timer.isActive, isFalse);
    });
  });
}
