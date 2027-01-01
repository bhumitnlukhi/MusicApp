import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/recommendation/queue_session.dart';
import 'package:music_app/state/player_controller.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('com.ryanheise.just_audio.methods'),
    (methodCall) async {
      if (methodCall.method == 'init') return {'id': '1'};
      if (methodCall.method == 'disposeAllPlayers') return {};
      return {};
    },
  );
  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('com.bestminders.music_app/widget'),
    (methodCall) async => null,
  );

  TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
    const MethodChannel('com.ryanheise.just_audio.methods.1'),
    (methodCall) async => {},
  );

  const seedTrack = Track(
    id: 'seed1',
    title: 'Kesariya',
    artist: 'Arijit Singh',
    album: 'Brahmastra',
    albumId: 'a1',
    imageUrl: '',
    streamUrl: 'http://stream/1',
    duration: Duration(seconds: 268),
  );

  const userTrack = Track(
    id: 'user1',
    title: 'User Track',
    artist: 'User Artist',
    album: 'User Album',
    albumId: 'u1',
    imageUrl: '',
    streamUrl: 'http://stream/user1',
    duration: Duration(seconds: 200),
  );

  const radioTrack1 = Track(
    id: 'r1',
    title: 'Radio Track 1',
    artist: 'Radio Artist 1',
    album: 'Radio Album',
    albumId: 'r1',
    imageUrl: '',
    streamUrl: 'http://stream/r1',
    duration: Duration(seconds: 210),
  );

  const radioTrack2 = Track(
    id: 'r2',
    title: 'Radio Track 2',
    artist: 'Radio Artist 2',
    album: 'Radio Album',
    albumId: 'r2',
    imageUrl: '',
    streamUrl: 'http://stream/r2',
    duration: Duration(seconds: 220),
  );

  group('QueueSession tests', () {
    test('Initializes with anchor track and empty userQueue/radioTail', () {
      final sess = QueueSession(anchor: seedTrack);
      expect(sess.anchor.id, equals('seed1'));
      expect(sess.userQueue, isEmpty);
      expect(sess.radioTail, isEmpty);
    });

    test('radioSeeds includes anchor for first 2 completed songs, then drifts', () {
      final sess = QueueSession(anchor: seedTrack);
      const currentRadioTrack = Track(
        id: 'r0',
        title: 'Current Radio',
        artist: 'Artist',
        album: '',
        albumId: '',
        imageUrl: '',
        streamUrl: 'http://s/0',
        duration: Duration(seconds: 200),
      );

      // < 2 completed radio tracks: includes [current, anchor]
      expect(sess.radioSeeds(currentRadioTrack), equals([currentRadioTrack, seedTrack]));

      // Increment completed count to 2
      sess.completedRadioCount = 2;
      // >= 2 completed radio tracks: drifts to [current]
      expect(sess.radioSeeds(currentRadioTrack), equals([currentRadioTrack]));
    });

    test('Maintains distinct userQueue and radioTail lanes', () {
      final sess = QueueSession(anchor: seedTrack);

      sess.addUserTrack(userTrack, playNext: true);
      expect(sess.userQueue.length, equals(1));
      expect(sess.userQueue.first.id, equals('user1'));

      sess.replaceRadioTail([radioTrack1, radioTrack2]);
      expect(sess.radioTail.length, equals(2));
      expect(sess.userQueue.length, equals(1)); // userQueue intact!

      // Replacing radio tail does NOT clear userQueue
      sess.replaceRadioTail([radioTrack1]);
      expect(sess.radioTail.length, equals(1));
      expect(sess.userQueue.length, equals(1));
      expect(sess.userQueue.first.id, equals('user1'));
    });
  });

  group('PlayerController living queue tests', () {
    test('replaceRadioTail preserves user-queued tracks in player queue', () {
      final player = PlayerController();
      player.initSession(seedTrack, radioMode: true);
      player.session!.addUserTrack(userTrack);
      player.session!.replaceRadioTail([radioTrack1, radioTrack2]);

      expect(player.session, isNotNull);
      expect(player.session!.userQueue.map((t) => t.id), ['user1']);
      expect(player.session!.radioTail.map((t) => t.id), ['r1', 'r2']);
    });

    test('list sessions are not radio mode until marked', () {
      final sess = QueueSession(anchor: seedTrack);
      expect(sess.radioMode, isFalse);
      sess.radioMode = true;
      expect(sess.radioMode, isTrue);
    });

    test('syncUpcoming drops songs that already played', () {
      final sess = QueueSession(anchor: seedTrack, radioMode: true);
      sess.addUserTrack(userTrack);
      sess.replaceRadioTail([radioTrack1, radioTrack2]);
      sess.syncUpcoming({radioTrack2.id});
      expect(sess.userQueue, isEmpty);
      expect(sess.radioTail.map((t) => t.id), ['r2']);
    });
  });

  test('songs the listener removed are remembered until added again', () {
    final session = QueueSession(
      anchor: seedTrack,
      radioTail: [userTrack],
      radioMode: true,
    );
    session.removeTrack(userTrack);
    expect(session.dismissed, {userTrack.id});
    session.addUserTrack(userTrack);
    expect(session.dismissed, isEmpty);
  });
}
