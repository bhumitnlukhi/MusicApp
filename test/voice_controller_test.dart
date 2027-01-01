import 'dart:async';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/data/music_repository.dart';
import 'package:music_app/personalization/personalization_controller.dart';
import 'package:music_app/recommendation/controller.dart';
import 'package:music_app/state/library_controller.dart';
import 'package:music_app/state/player_controller.dart';
import 'package:music_app/voice/app_voice_controller.dart';
import 'package:music_app/voice/popular_index.dart';
import 'package:music_app/voice/speech_engine.dart';
import 'package:music_app/voice/voice_controller.dart';
import 'package:music_app/voice/voice_volume.dart';

import 'support/fake_just_audio.dart';

class _Engine implements SpeechEngine {
  var ready = SpeechEngineStatus.ready;
  var microphone = true;
  var listens = 0;
  var freed = 0;
  List<String> hints = const [];
  StreamController<SpeechEvent>? speech;
  var downloads = StreamController<double>();

  void add(SpeechEvent event) => speech!.add(event);

  Future<void> say(String text) async {
    add(SpeechFinal(text));
    await FakePlayer.settle();
  }

  @override
  bool get isSupported => true;
  @override
  int get downloadBytes => 100;
  @override
  Future<SpeechEngineStatus> status() async => ready;
  @override
  Stream<double> install() => downloads.stream;
  @override
  Future<void> uninstall() async => ready = SpeechEngineStatus.notInstalled;
  @override
  Future<bool> ensureMicrophone() async => microphone;
  @override
  Future<void> openMicrophoneSettings() async {}
  @override
  Stream<SpeechEvent> listen({List<String> hints = const []}) {
    listens++;
    this.hints = hints;
    speech = StreamController<SpeechEvent>(onCancel: () => freed++);
    return speech!.stream;
  }

  @override
  Future<void> dispose() async {}

  /// The microphone opens: the first loudness arrives.
  Future<void> open() async {
    add(const SpeechLevel(0));
    await FakePlayer.settle();
  }
}

class _Catalog implements MusicRepository {
  List<Track> songs = const [];

  /// What the playlists hold, for the popular names.
  List<Track> popular = const [];

  static const _list = PlaylistSummary(id: 'p', title: 'Top', imageUrl: '');

  @override
  Future<HomeFeed> homeFeed(List<String> languages) async => HomeFeed(
    languages: languages,
    fetchedAt: DateTime.now(),
    charts: const [_list],
  );

  @override
  Future<List<PlaylistSummary>> searchPlaylists(
    String query, {
    List<String>? languages,
    int limit = 20,
  }) async => const [];

  @override
  Future<PlaylistDetails> catalogPlaylist(
    String id, {
    List<String>? languages,
  }) async => PlaylistDetails(summary: _list, tracks: popular);
  Object? failure;
  Completer<List<Track>>? pending;
  final queries = <String>[];

  @override
  Future<List<Track>> searchTracks(String query, {int limit = 20}) async {
    queries.add(query);
    if (failure != null) throw failure!;
    return pending?.future ?? songs;
  }

  @override
  Future<ArtistSummary?> findArtist(String name) async {
    if (failure != null) throw failure!;
    return null;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Recommendation implements RecommendationController {
  _Recommendation(this.player);
  @override
  final PlayerController player;
  final played = <Track>[];
  final recorded = <String>[];

  @override
  void recordSearchPlay(Track track, String query) => recorded.add(query);

  @override
  Future<void> playFromSearch(Track seed) {
    played.add(seed);
    return player.playTracks([seed]);
  }

  @override
  PersonalizationController? get languageSettings => null;

  @override
  Future<List<Track>> moodMix(
    String mood, {
    required List<String> languages,
    int limit = 25,
  }) async => fakeTracks(2);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Track _song(
  String id,
  String title, [
  String artist = 'Arijit Singh',
  int? plays,
]) => Track(
  playCount: plays,
  id: id,
  title: title,
  artist: artist,
  album: 'Album',
  albumId: 'a',
  imageUrl: '',
  streamUrl: 'http://stream/$id/song_320.mp4',
  duration: FakePlayer.length,
  fetchedAt: DateTime.now(),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late FakeJustAudio audio;
  late PlayerController player;
  late LibraryController library;
  late _Engine engine;
  late _Catalog catalog;
  late _Recommendation rec;
  late AppVoiceController voice;
  late PopularIndex names;
  late Directory dir;

  setUp(() async {
    audio = FakeJustAudio.install();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(VoiceVolume.channel, null);
    library = await LibraryController.load();
    player = PlayerController();
    engine = _Engine();
    catalog = _Catalog();
    rec = _Recommendation(player);
    dir = Directory.systemTemp.createTempSync('voice_names');
    names = PopularIndex(
      catalog,
      file: () async => File('${dir.path}/names.json'),
      pause: Duration.zero,
    );
    voice = AppVoiceController(
      engine: engine,
      player: player,
      library: library,
      repository: catalog,
      recommendation: rec,
      index: names,
      findingTimeout: const Duration(milliseconds: 100),
      listeningTimeout: const Duration(milliseconds: 500),
      doneFor: const Duration(milliseconds: 100),
      choosingFor: const Duration(milliseconds: 150),
    );
    await FakePlayer.settle();
  });

  tearDown(() {
    voice.dispose();
    player.dispose();
    dir.deleteSync(recursive: true);
  });

  Future<void> ask(String text) async {
    await voice.start();
    await engine.say(text);
  }

  Future<void> playing([int count = 3]) async {
    await player.playTracks(fakeTracks(count));
    await FakePlayer.settle();
  }

  Future<void> wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

  test('starts idle and knows the engine is ready', () {
    expect(voice.phase, VoicePhase.idle);
    expect(voice.engineStatus, SpeechEngineStatus.ready);
    expect(voice.downloadBytes, 100);
  });

  test('listening, hearing, done and back to idle', () async {
    await playing();
    await voice.start();
    expect(voice.phase, VoicePhase.preparing);

    await engine.open();
    expect(voice.phase, VoicePhase.listening);
    engine.add(const SpeechLevel(0.5));
    engine.add(const SpeechPartial('pau'));
    await FakePlayer.settle();
    expect(voice.phase, VoicePhase.hearing);
    expect(voice.heard, 'pau');
    expect(voice.level.value, 0.5);

    await engine.say('pause');
    expect(voice.phase, VoicePhase.done);
    expect(voice.message, 'Paused');
    expect(voice.track, isNull);
    expect(player.isPlaying, isFalse);
    expect(engine.freed, 1);
    expect(voice.level.value, 0);

    await wait(150);
    expect(voice.phase, VoicePhase.idle);
  });

  test('a song from the library plays like a tap in Search', () async {
    library.toggleLike(_song('k', 'Kesariya'));
    await ask('play kesaria');

    expect(voice.phase, VoicePhase.done);
    expect(voice.message, 'Playing Kesariya');
    expect(voice.track!.id, 'k');
    expect(rec.played.single.id, 'k');
    // The words that were spoken are not recorded or sent.
    expect(rec.recorded, ['']);
    expect(catalog.queries, isEmpty);
    expect(engine.hints, contains('Kesariya'));
  });

  test('a song not in the library is searched for', () async {
    catalog.songs = [_song('h', 'Heeriye', 'Jasleen Royal', 5000000)];
    await ask('play hiriye');
    expect(catalog.queries, ['hiriye']);
    expect(rec.played.single.id, 'h');
  });

  test('a little known search result is asked about, not started', () async {
    catalog.songs = [_song('h', 'Heeriye', 'Somebody', 900)];
    await ask('play heeriye');
    expect(voice.phase, VoicePhase.choosing);
    expect(voice.message, 'Did you mean this?');
    expect(rec.played, isEmpty);
  });

  test('close matches are offered and "the second one" picks one', () async {
    catalog.songs = [
      _song('1', 'Sanam Re', 'Arijit Singh'),
      _song('2', 'Sanam Re', 'Mithoon'),
    ];
    await ask('play sanam re');
    expect(voice.phase, VoicePhase.choosing);
    expect(voice.choices, hasLength(2));
    expect(rec.played, isEmpty);

    await ask('the second one');
    expect(voice.phase, VoicePhase.done);
    expect(rec.played.single.id, '2');
  });

  test('choices close by themselves', () async {
    catalog.songs = [
      _song('1', 'Sanam Re', 'A'),
      _song('2', 'Sanam Re', 'B'),
    ];
    await ask('play sanam re');
    await wait(200);
    expect(voice.phase, VoicePhase.idle);
    expect(voice.choices, isEmpty);
  });

  test('"Not this one" shows the other matches', () async {
    library
      ..toggleLike(_song('a', 'Tum Hi Ho'))
      ..toggleLike(_song('b', 'Tum Hi Aana'));
    await ask('play tum hi ho');
    await voice.reject();
    expect(voice.phase, VoicePhase.choosing);
    expect(voice.choices.map((t) => t.id), ['b']);
    await voice.choose(voice.choices.single);
    expect(rec.played.last.id, 'b');
  });

  test('"Not this one" with nothing else listens again', () async {
    library.toggleLike(_song('k', 'Kesariya'));
    await ask('play kesariya');
    await voice.reject();
    expect(voice.phase, VoicePhase.preparing);
    expect(engine.listens, 2);
  });

  test('negation does nothing and says so', () async {
    await playing();
    await ask("don't play the next song");
    expect(player.currentIndex, 0);
    expect(voice.message, "Okay, I won't do that");
  });

  test('nonsense and silence are not understood', () async {
    await ask('purple elephant');
    expect(voice.phase, VoicePhase.notUnderstood);
    expect(voice.message, isNotEmpty);

    await ask('');
    expect(voice.phase, VoicePhase.notUnderstood);
  });

  test('offline when the catalog cannot be reached', () async {
    catalog.failure = Exception('no network');
    await ask('play heeriye');
    expect(voice.phase, VoicePhase.offline);
    expect(voice.message, isNotEmpty);
  });

  test('a slow search ends as offline and never starts late', () async {
    catalog.pending = Completer();
    await ask('play heeriye');
    expect(voice.phase, VoicePhase.finding);
    await wait(150);
    expect(voice.phase, VoicePhase.offline);

    catalog.pending!.complete([_song('h', 'Heeriye')]);
    await FakePlayer.settle();
    expect(rec.played, isEmpty);
    expect(voice.phase, VoicePhase.offline);
  });

  test('a late result after close is ignored', () async {
    catalog.pending = Completer();
    await ask('play heeriye');
    voice.close();
    catalog.pending!.complete([_song('h', 'Heeriye')]);
    await FakePlayer.settle();
    expect(rec.played, isEmpty);
    expect(voice.phase, VoicePhase.idle);
  });

  test('a new request replaces the one before', () async {
    catalog.pending = Completer();
    await ask('play heeriye');
    await voice.start();
    catalog.pending!.complete([_song('h', 'Heeriye')]);
    await FakePlayer.settle();
    expect(rec.played, isEmpty);
    expect(voice.phase, VoicePhase.preparing);
  });

  test('microphone not allowed', () async {
    engine.microphone = false;
    await voice.start();
    expect(voice.phase, VoicePhase.microphoneBlocked);
    expect(engine.listens, 0);
  });

  test('not installed: nothing listens', () async {
    engine.ready = SpeechEngineStatus.notInstalled;
    await voice.start();
    expect(voice.phase, VoicePhase.idle);
    expect(engine.listens, 0);
  });

  for (final (reason, phase) in [
    (SpeechFailureReason.microphoneBlocked, VoicePhase.microphoneBlocked),
    (SpeechFailureReason.microphoneBusy, VoicePhase.microphoneBusy),
    (SpeechFailureReason.engine, VoicePhase.failed),
  ]) {
    test('engine failure: ${reason.name}', () async {
      await voice.start();
      engine.add(SpeechFailure(reason));
      await FakePlayer.settle();
      expect(voice.phase, phase);
      expect(engine.freed, 1);
    });
  }

  group('ducking', () {
    late List<double> volumes;
    setUp(() async {
      await playing();
      volumes = [];
      audio.player!.volumes = volumes;
    });

    Future<void> check(Future<void> Function() end) async {
      await voice.start();
      await FakePlayer.settle();
      expect(volumes.last, 0.25);
      await end();
      await FakePlayer.settle();
      expect(volumes.last, 1.0);
    }

    test('restored after a command', () => check(() => engine.say('next')));
    test('restored after close', () => check(() async => voice.close()));
    test(
      'restored after a failure',
      () => check(
        () async => engine.add(
          const SpeechFailure(SpeechFailureReason.microphoneBusy),
        ),
      ),
    );
    test(
      'restored after a stream error',
      () => check(() async => engine.speech!.addError(StateError('x'))),
    );
    test(
      'restored when the engine just ends',
      () => check(() async => unawaited(engine.speech!.close())),
    );
    test(
      'restored when the engine says nothing',
      () => check(() async {
        await engine.open();
        await wait(550);
      }),
    );
    test(
      'restored when the app leaves the screen',
      () => check(() async {
        voice.didChangeAppLifecycleState(AppLifecycleState.hidden);
        expect(voice.phase, VoicePhase.idle);
      }),
    );
  });

  test('the safety timer starts when the microphone opens', () async {
    await voice.start();
    await wait(550);
    expect(voice.phase, VoicePhase.preparing);
    await engine.open();
    await wait(550);
    expect(voice.phase, VoicePhase.notUnderstood);
  });

  test('leaving the app while the model loads ends the request', () async {
    await voice.start();
    voice.didChangeAppLifecycleState(AppLifecycleState.paused);
    await FakePlayer.settle();
    expect(voice.phase, VoicePhase.idle);
    expect(engine.freed, 1);
  });

  test('a permission dialog does not end the request', () async {
    await voice.start();
    voice.didChangeAppLifecycleState(AppLifecycleState.inactive);
    expect(voice.phase, VoicePhase.preparing);
  });

  test('a screen reader keeps the sheet open', () async {
    await playing();
    voice.screenReader = true;
    await ask('pause');
    await wait(150);
    expect(voice.phase, VoicePhase.done);

    catalog.songs = [
      _song('1', 'Sanam Re', 'A'),
      _song('2', 'Sanam Re', 'B'),
    ];
    await ask('play sanam re');
    await wait(200);
    expect(voice.phase, VoicePhase.choosing);
  });

  test('a song that cannot load is not reported as playing', () async {
    library.toggleLike(_song('k', 'Kesariya'));
    await playing();
    audio.player!.failLoads = true;
    await ask('play kesariya');
    await FakePlayer.settle();
    expect(voice.phase, VoicePhase.offline);
    expect(voice.message, contains("Couldn't play"));
    expect(voice.track, isNull);
  });

  test('softer never makes a very low phone louder', () async {
    var phone = 0.05;
    final asked = <double>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(VoiceVolume.channel, (call) async {
          if (call.method == 'setVolume') {
            phone = (call.arguments as Map)['volume'] as double;
            asked.add(phone);
          }
          return phone;
        });
    await ask('volume down');
    expect(phone, 0.05);
    await ask('volume 0');
    expect(phone, 0.05);
    phone = 0;
    await ask('volume down');
    expect(phone, 0);
    expect(asked, isEmpty);
    await ask('volume up');
    expect(phone, closeTo(0.2, 0.001));
  });

  test('an error from a cancelled download is not a crash', () async {
    engine.downloads = StreamController<double>(
      onCancel: () async => throw StateError('late'),
    );
    final done = voice.install();
    voice.cancelInstall();
    await done;
    await FakePlayer.settle();
    expect(voice.installProgress, isNull);
  });

  test('removing voice data removes the popular names', () async {
    catalog.popular = [_song('k', 'Kesariya')];
    await names.build(['hindi', 'english']);
    final file = File('${dir.path}/names.json');
    expect(file.existsSync(), isTrue);
    await voice.uninstall();
    expect(file.existsSync(), isFalse);
    expect(names.isEmpty, isTrue);
  });

  test('transport, volume, shuffle, repeat, like and what song', () async {
    await playing();
    await ask('next song');
    await FakePlayer.settle();
    expect(player.currentIndex, 1);

    await ask('volume down');
    expect(voice.message, 'Volume 80 percent');
    expect(player.userVolume, closeTo(0.8, 0.001));
    await ask('volume up');
    expect(voice.message, 'Volume 100 percent');
    await ask('volume up');
    expect(voice.message, 'Volume is already full');
    await ask('volume 0');
    expect(voice.message, 'Volume 10 percent');

    await ask('forward 30 seconds');
    expect(audio.player!.position.inSeconds, 30);

    await ask('shuffle on');
    expect(player.shuffleEnabled, isTrue);
    await ask('repeat this song');
    expect(player.loopMode, LoopMode.one);

    await ask('like this song');
    expect(library.isLiked(player.current!.id), isTrue);
    await ask('unlike this song');
    expect(library.isLiked(player.current!.id), isFalse);

    await ask('what song is this');
    expect(voice.message, 'This is ${player.current!.title} by Artist');
  });

  test('volume goes to the phone when it can', () async {
    var phone = 0.4;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(VoiceVolume.channel, (call) async {
          if (call.method == 'setVolume') {
            phone = (call.arguments as Map)['volume'] as double;
          }
          return phone;
        });
    await ask('volume up');
    expect(phone, closeTo(0.6, 0.001));
    expect(player.userVolume, 1.0);
  });

  test('playlist, liked songs and mood', () async {
    final gym = library.createPlaylist('Gym');
    library.addToPlaylist(gym.id, _song('g', 'Zinda'));
    await ask('play my gym playlist');
    await FakePlayer.settle();
    expect(player.current!.id, 'g');

    library.toggleLike(_song('l', 'Tum Hi Ho'));
    await ask('play my liked songs');
    await FakePlayer.settle();
    expect(player.current!.id, 'l');

    await ask('play sad songs');
    await FakePlayer.settle();
    expect(player.current!.id, 't0');
  });

  test('open and search set a destination and close', () async {
    await ask('open my library');
    expect(voice.destination.value, isA<OpenLibrary>());
    expect(voice.phase, VoicePhase.idle);

    await ask('search for kesariya');
    expect((voice.destination.value! as OpenSearch).query, 'kesariya');
  });

  test('cancel closes', () async {
    await ask('never mind');
    expect(voice.phase, VoicePhase.idle);
  });

  group('popular names', () {
    Future<void> popular(List<Track> songs) async {
      catalog.popular = songs;
      await names.build(['hindi', 'english']);
    }

    test('repair a misheard title without a search', () async {
      await popular([_song('k', 'Kesariya')]);
      await ask('play case ria');
      expect(voice.phase, VoicePhase.done);
      expect(rec.played.single.id, 'k');
      expect(catalog.queries, isEmpty);
    });

    test('ask "did you mean" for one doubtful song, and take a yes', () async {
      await popular([_song('k', 'Kesariya')]);
      await ask('play casurian');
      expect(voice.phase, VoicePhase.choosing);
      expect(voice.message, 'Did you mean this?');
      expect(rec.played, isEmpty);
      await ask('yes');
      expect(rec.played.single.id, 'k');
    });

    test('a weak single result is not understood', () async {
      catalog.songs = [_song('x', 'En El Caserio', 'Somebody')];
      await ask('play caseria');
      expect(voice.phase, VoicePhase.notUnderstood);
      expect(rec.played, isEmpty);
    });

    test('a guessed "play" only acts on a close match', () async {
      await popular([_song('k', 'Kesariya')]);
      await ask('le casurian');
      expect(voice.phase, VoicePhase.notUnderstood);
      await ask('lay kesariya');
      expect(rec.played.single.id, 'k');
    });
  });

  test('voice never makes a second player', () async {
    await playing();
    final only = audio.player;
    library.toggleLike(_song('k', 'Kesariya'));
    await ask('play kesariya');
    await ask('next');
    expect(identical(audio.player, only), isTrue);
  });

  test('install reports progress and can be cancelled', () async {
    engine.ready = SpeechEngineStatus.notInstalled;
    final done = voice.install();
    engine.downloads.add(0.5);
    await FakePlayer.settle();
    expect(voice.installProgress, 0.5);
    voice.close();
    expect(voice.installProgress, 0.5);
    voice.cancelInstall();
    await done;
    expect(voice.installProgress, isNull);
  });

  test('a failed install says why', () async {
    final done = voice.install();
    engine.downloads.addError(
      const SpeechSetupError(SpeechSetupFailure.noSpace),
    );
    await done;
    expect(voice.installError, SpeechSetupFailure.noSpace);
    expect(voice.installProgress, isNull);
  });
}
