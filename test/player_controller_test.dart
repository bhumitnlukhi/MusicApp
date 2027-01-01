// ignore_for_file: depend_on_referenced_packages
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_platform_interface/just_audio_platform_interface.dart';
import 'package:music_app/state/player_controller.dart';
import 'package:music_app/state/stream_quality_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/fake_just_audio.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeJustAudio audio;

  setUp(() => audio = FakeJustAudio.install());

  Future<PlayerController> playing(int count, {bool withQuality = false}) async {
    final prefs = await SharedPreferences.getInstance();
    final player = PlayerController(
      streamQuality: withQuality ? StreamQualityController(prefs) : null,
    );
    await player.playTracks(fakeTracks(count));
    await FakePlayer.settle();
    return player;
  }

  List<String> upNext(PlayerController p) => [for (final t in p.upNext) t.id];

  test('bitrate retry keeps the position and handles a second error', () async {
    final player = await playing(2, withQuality: true);
    // Paused, so play() after the retry stays pending until playback stops.
    player.pause();
    await FakePlayer.settle();
    final engine = audio.player!;
    engine.position = const Duration(seconds: 60);
    engine.emit();
    await FakePlayer.settle();

    engine.emit(state: ProcessingStateMessage.idle, errorCode: 1);
    await FakePlayer.settle();
    expect(player.current!.streamUrl, contains('_160'));
    expect(
      audio.player!.loads.last.initialPosition,
      const Duration(seconds: 60),
    );

    audio.player!.emit(state: ProcessingStateMessage.idle, errorCode: 2);
    await FakePlayer.settle();
    expect(player.current!.streamUrl, contains('_96'));
    player.dispose();
  });

  test('a song moved while shuffled keeps its place after shuffle', () async {
    final player = await playing(5);
    await player.setShuffle(true);
    // Send the last song to the end, then bring it up to play next.
    await player.move(upNext(player).indexOf('t4') + 1, 4);
    await player.move(4, 1);
    await player.setShuffle(false);

    // It was moved right after the current song, so it stays there.
    expect(upNext(player), ['t4', 't1', 't2', 't3']);
    player.dispose();
  });

  test('setShuffle and setRepeat are idempotent setters', () async {
    final player = await playing(4);
    await player.setShuffle(false);
    expect(upNext(player), ['t1', 't2', 't3']);
    await player.setShuffle(true);
    final shuffled = upNext(player);
    await player.setShuffle(true);
    expect(upNext(player), shuffled);
    await player.toggleShuffle();
    expect(player.shuffleEnabled, isFalse);
    expect(upNext(player), ['t1', 't2', 't3']);

    await player.setRepeat(LoopMode.one);
    expect(player.loopMode, LoopMode.one);
    player.cycleRepeat();
    await FakePlayer.settle();
    expect(player.loopMode, LoopMode.off);
    player.dispose();
  });

  test('only songs played to the end are counted', () async {
    final player = await playing(3);
    var finished = 0;
    player.trackFinished.listen((_) => finished++);

    player.next();
    await FakePlayer.settle();
    await player.playTracks(fakeTracks(3));
    await FakePlayer.settle();
    expect(finished, 0);

    await audio.player!.finishSong();
    expect(finished, 1);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getInt('app_review_finished_songs_v1'), 1);
    player.dispose();
  });

  test('restoreAt undoes a removal without changing the lane', () async {
    final player = await playing(3);
    final extra = fakeTracks(5).last;
    await player.addToQueue(extra);
    expect(upNext(player), ['t4', 't1', 't2']);

    // A list song stays a list song.
    final listSong = player.queue[2];
    await player.removeAt(2);
    await player.restoreAt(2, listSong);
    expect(upNext(player), ['t4', 't1', 't2']);
    expect(player.session!.userQueue.map((t) => t.id), ['t4']);

    // A user queued song stays user queued.
    await player.removeAt(1);
    expect(player.session!.userQueue, isEmpty);
    await player.restoreAt(1, extra);
    expect(upNext(player), ['t4', 't1', 't2']);
    expect(player.session!.userQueue.map((t) => t.id), ['t4']);
    expect(audio.player!.sources, [for (final t in player.queue) t.streamUrl]);

    // Removing one of two copies keeps the other one marked.
    await player.addToQueue(extra);
    await player.removeAt(1);
    expect(player.session!.userQueue, isNotEmpty);
    player.dispose();
  });

  test('final volume is user volume x sleep fade x duck', () async {
    final player = await playing(1);
    await player.setUserVolume(0.8);
    player.setVolumeFadeFactor(0.5);
    player.setDucked(true);
    await FakePlayer.settle();
    expect(audio.player!.volumes.last, closeTo(0.1, 0.001));
    player.setDucked(false);
    await FakePlayer.settle();
    expect(audio.player!.volumes.last, closeTo(0.4, 0.001));
    player.dispose();
  });

  test('user volume is saved and never silent', () async {
    final player = await playing(1);
    await player.setUserVolume(0);
    expect(player.userVolume, PlayerController.minUserVolume);
    player.dispose();

    final next = PlayerController();
    await FakePlayer.settle();
    expect(next.userVolume, PlayerController.minUserVolume);
    next.dispose();
  });

  test('seekBy stays inside the song', () async {
    final player = await playing(1);
    player.seekBy(const Duration(seconds: 30));
    await FakePlayer.settle();
    expect(audio.player!.position.inSeconds, 30);
    player.seekBy(const Duration(minutes: -5));
    await FakePlayer.settle();
    expect(audio.player!.position, Duration.zero);
    player.seekBy(const Duration(minutes: 30));
    await FakePlayer.settle();
    expect(audio.player!.position, FakePlayer.length);
    player.dispose();
  });
}
