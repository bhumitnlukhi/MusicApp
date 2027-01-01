import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:music_app/data/lyrics_repository.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/data/music_repository.dart';
import 'package:music_app/data/search_history_store.dart';
import 'package:music_app/main.dart';
import 'package:music_app/personalization/location_source.dart';
import 'package:music_app/personalization/personalization_controller.dart';
import 'package:music_app/recommendation/controller.dart';
import 'package:music_app/state/accent_controller.dart';
import 'package:music_app/state/equalizer_controller.dart';
import 'package:music_app/state/home_controller.dart';
import 'package:music_app/state/library_controller.dart';
import 'package:music_app/state/local_audio_controller.dart';
import 'package:music_app/state/lyrics_controller.dart';
import 'package:music_app/state/player_controller.dart';
import 'package:music_app/state/sleep_timer_controller.dart';
import 'package:music_app/state/stream_quality_controller.dart';
import 'package:music_app/state/theme_mode_controller.dart';
import 'package:music_app/voice/speech_engine.dart';
import 'package:music_app/voice/voice_controller.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'in_memory_taste_store.dart';

/// The whole app with fake data and a fake voice controller, for the voice
/// screen tests and pictures.

const _long =
    'An Extremely Long Song Title That Keeps Going (Deluxe Remastered Edition)';

Track _track(int i) => Track(
  id: 't$i',
  title: i.isEven ? _long : 'Song $i',
  artist: 'Some Artist, Another Featured Artist, And One More',
  album: 'Album With A Very Very Long Name $i',
  albumId: 'a$i',
  imageUrl: '',
  streamUrl: 'https://example.com/$i.mp3',
  duration: const Duration(minutes: 3, seconds: 21),
  artistId: 'ar1',
  playCount: 1234567,
);

final _tracks = [for (var i = 0; i < 12; i++) _track(i)];

const _artist = ArtistSummary(
  id: 'ar1',
  name: 'An Artist With A Remarkably Long Stage Name',
  imageUrl: '',
);

const _album = AlbumSummary(
  id: 'a1',
  title: 'A Long Album Title For Testing Purposes',
  artist: 'Some Artist',
  year: '2024',
  imageUrl: '',
);

/// Whether the fake catalog fails. Tests can change it while the app runs.
var _offlineNow = false;

class _FakeRepo implements MusicRepository {
  @override
  Future<List<PlaylistSummary>> searchPlaylists(
    String query, {
    List<String>? languages,
    int limit = 20,
  }) async => const [];

  /// The home feed fails, as with no internet.
  bool get offline => _offlineNow;

  @override
  Future<List<Track>> searchTracks(String query, {int limit = 20}) async =>
      _tracks.take(limit).toList();

  @override
  Future<SearchSuggestions> searchSuggest(String query) async =>
      const SearchSuggestions();

  @override
  Future<List<ArtistSummary>> searchArtists(
    String query, {
    int limit = 10,
  }) async => [_artist];

  @override
  Future<List<AlbumSummary>> searchAlbums(
    String query, {
    int limit = 10,
  }) async => [_album];

  @override
  Future<ArtistSummary?> findArtist(String name) async => _artist;

  @override
  Future<ArtistDetails> artist(String id) async => ArtistDetails(
    summary: _artist,
    topTracks: _tracks,
    albums: const [_album, _album],
    followers: 98765432,
    language: 'english',
    bio: 'A long biography. ' * 20,
  );

  @override
  Future<AlbumDetails> album(String id) async =>
      AlbumDetails(summary: _album, tracks: _tracks);

  @override
  Future<List<Track>> refreshTracks(List<Track> tracks) async => tracks;

  static const _playlist = PlaylistSummary(
    id: 'pl1',
    title: 'Gujarati: An Unusually Long Chart Title For India Superhits Top 50',
    imageUrl: '',
    count: 50,
  );

  @override
  Future<HomeFeed> homeFeed(List<String> languages) async => offline
      ? throw Exception('offline')
      : HomeFeed(
          languages: languages,
          fetchedAt: DateTime.now(),
          tracks: _tracks,
          albums: const [_album, _album],
          charts: const [_playlist, _playlist],
          playlists: const [_playlist],
          artists: const [_artist, _artist],
        );

  @override
  Future<PlaylistDetails> catalogPlaylist(
    String id, {
    List<String>? languages,
  }) async => PlaylistDetails(summary: _playlist, tracks: _tracks);

  @override
  Future<List<Track>> similarTracks(Track seed, {int limit = 20}) async =>
      _tracks.reversed.take(limit).toList();

  @override
  Future<List<Track>> stationTracks(
    List<Track> seeds, {
    String? language,
    int limit = 20,
  }) async => _tracks.take(limit).toList();

  @override
  Future<List<Track>> artistStation(
    String artistName, {
    String? language,
    int limit = 20,
  }) async => _tracks.take(limit).toList();

  @override
  Future<List<Track>> moodTracks(
    String mood, {
    List<String>? languages,
    int limit = 20,
  }) async => _tracks.take(limit).toList();

  @override
  void clearCache() {}
}

class _NoLocation implements LocationSource {
  @override
  Future<LocationOutcome> coarse({required bool prompt}) async =>
      const LocationOutcome(LocationStatus.denied);
}

class _FakeLyrics implements LyricsRepository {
  @override
  Future<Lyrics?> fetch(Track track) async => Lyrics([
    LyricLine(const Duration(seconds: 0), 'First line of the song'),
    LyricLine(const Duration(seconds: 5), 'Second line keeps going'),
    LyricLine(const Duration(seconds: 10), 'Third line for layout'),
  ]);

  @override
  Future<List<LyricSearchHit>> search(String query, {int limit = 20}) async =>
      query != 'Song 1'
      ? const []
      : const [
          LyricSearchHit(
            id: 'hit',
            title: 'Song 1',
            artist: 'Artist',
            album: 'Album',
            duration: Duration(minutes: 3),
            snippet: 'a line of the song 1',
            matchLine: 'a line of the song 1',
          ),
        ];

  @override
  Future<void> prefetchQueue(
    List<Track> queue,
    int? currentIndex, {
    int count = 2,
  }) async {}

  @override
  Future<int> offsetMsFor(String trackId) async => 0;

  @override
  Future<void> setOffsetMs(String trackId, int offsetMs) async {}

  @override
  void invalidate(String trackId) {}

  @override
  Future<void> clearCache() async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePlayer extends ChangeNotifier implements PlayerController {
  @override
  final queue = _tracks;
  @override
  int? currentIndex = 0;
  @override
  Track? get current => queue[currentIndex!];
  @override
  List<Track> get upNext => queue.sublist(currentIndex! + 1);
  @override
  bool isPlaying = true;
  @override
  bool get isBuffering => false;
  @override
  bool get shuffleEnabled => true;
  @override
  LoopMode get loopMode => LoopMode.all;
  @override
  Stream<Duration> get positionStream =>
      Stream.value(const Duration(minutes: 1));
  @override
  Duration get position => const Duration(minutes: 1);
  @override
  Duration get duration => const Duration(minutes: 3, seconds: 21);
  @override
  Stream<String> get errors => const Stream.empty();
  @override
  Stream<void> get trackFinished => const Stream.empty();
  @override
  Stream<Duration> finePositionStream() => const Stream.empty();
  @override
  double speed = 1.0;
  @override
  double volumeFadeFactor = 1.0;
  @override
  double crossfadeDurationSeconds = 0.0;
  @override
  AndroidEqualizer? androidEqualizer;
  @override
  Future<void> setSpeed(double speed) async {
    this.speed = speed;
    notifyListeners();
  }

  @override
  void setVolumeFadeFactor(double factor) {
    volumeFadeFactor = factor;
    notifyListeners();
  }

  @override
  void setCrossfadeDurationSeconds(double seconds) {
    crossfadeDurationSeconds = seconds;
    notifyListeners();
  }

  @override
  void togglePlay() {
    isPlaying = !isPlaying;
    notifyListeners();
  }

  @override
  void next() {
    currentIndex = currentIndex! + 1;
    notifyListeners();
  }

  @override
  void previous() {}
  @override
  void seek(Duration position) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

Future<void> pumpApp(
  WidgetTester tester, {
  required Size size,
  double textScale = 1,
  bool onboarding = false,
  bool offline = false,
  bool newUser = false,
  bool dark = true,
  bool reducedMotion = false,
  VoiceController? voice,
}) async {
  tester.platformDispatcher.platformBrightnessTestValue = dark
      ? Brightness.dark
      : Brightness.light;
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = size * 3;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  if (reducedMotion) {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
  }
  tester.view.padding = const FakeViewPadding(top: 96, bottom: 72);
  tester.view.viewPadding = const FakeViewPadding(top: 96, bottom: 72);
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);

  _offlineNow = offline;
  SharedPreferences.setMockInitialValues({
    // Skip splash → home delay: mark onboarded; hide Phase 3 taste banner.
    'onboarded': true,
    'taste_onboarded': true,
    'taste_banner_dismissed': true,
  });
  final prefs = await SharedPreferences.getInstance();
  final library = await LibraryController.load();
  final themeMode = ThemeModeController(prefs);
  final streamQuality = StreamQualityController(prefs);
  if (!newUser) {
    for (final t in _tracks.take(5)) {
      library.addRecent(t);
      library.toggleLike(t);
    }
  }
  final player = _FakePlayer();

  await tester.pumpWidget(
    MultiProvider(
      providers: [
        Provider<MusicRepository>(create: (_) => _FakeRepo()),
        Provider<LyricsRepository>(create: (_) => _FakeLyrics()),
        ChangeNotifierProvider.value(value: library),
        ChangeNotifierProvider.value(value: themeMode),
        ChangeNotifierProvider.value(value: streamQuality),
        ChangeNotifierProvider.value(value: SearchHistoryStore(prefs)),
        ChangeNotifierProvider<PlayerController>.value(value: player),
        ChangeNotifierProvider.value(value: EqualizerController(prefs)),
        ChangeNotifierProvider(create: (_) => SleepTimerController(player)),
        ChangeNotifierProvider(
          lazy: false,
          create: (context) => LyricsController(
            repository: context.read<LyricsRepository>(),
            player: player,
          ),
        ),
        ChangeNotifierProvider(
          create: (_) => PersonalizationController(
            location: _NoLocation(),
            // India, so the one-time "use my region" card is on screen too.
            deviceIsInIndia: () => true,
          )..start(),
        ),
        ChangeNotifierProvider(
          create: (context) => RecommendationController(
            repository: _FakeRepo(),
            library: library,
            player: player,
            languageSettings: context.read<PersonalizationController>(),
            store: memoryTasteStore(),
          )..start(),
        ),
        ChangeNotifierProvider(
          lazy: false,
          create: (context) => HomeController(
            repository: _FakeRepo(),
            library: library,
            recommendation: context.read<RecommendationController>(),
            personalization: context.read<PersonalizationController>(),
          )..start(),
        ),
        ChangeNotifierProvider(create: (_) => LocalAudioController()),
        ChangeNotifierProvider(
          create: (context) =>
              AccentController(context.read<PlayerController>()),
        ),
      ],
      child: RepaintBoundary(
        key: const ValueKey('shot'),
        child: ChangeNotifierProvider<VoiceController>(
          create: (_) => voice ?? FakeVoice(supported: false),
          child: MusicApp(showOnboarding: onboarding),
        ),
      ),
    ),
  );
  await settle(tester);
}

/// Lets entrances and transitions finish (looping animations never settle).
/// Splash holds ~2.4s then fades to Home (~0.8s), so pump past that.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 45; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder.first, warnIfMissed: false);
  await settle(tester);
}

/// Bottom nav labels come after the page content in the tree.
Future<void> tapNav(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).last, warnIfMissed: false);
  await settle(tester);
}

Future<void> back(WidgetTester tester) async {
  final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
  nav.pop();
  await settle(tester);
}

Future<void> finish(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}

final voiceSongs = [
  for (final (i, title) in const ['Doori', 'Doori (Live)', 'Dooriyan'].indexed)
    Track(
      id: 'v$i',
      title: title,
      artist: 'Zoya K, Arav and a much longer list of featured artists',
      album: 'Album',
      albumId: 'a1',
      imageUrl: '',
      streamUrl: 'https://example.com/v$i.mp3',
      duration: const Duration(minutes: 3),
    ),
];

/// The song the fake player is playing.
Track get playingSong => _tracks.first;

/// A voice controller that shows whatever a test sets with [update].
class FakeVoice extends ChangeNotifier implements VoiceController {
  FakeVoice({
    this.supported = true,
    this.engineStatus = SpeechEngineStatus.ready,
  });

  final bool supported;

  @override
  bool get isSupported => supported;
  @override
  SpeechEngineStatus? engineStatus;
  @override
  int downloadBytes = 45 * 1000 * 1000;
  @override
  double? installProgress;
  @override
  SpeechSetupFailure? installError;
  @override
  VoicePhase phase = VoicePhase.idle;
  @override
  String heard = '';
  @override
  final ValueNotifier<double> level = ValueNotifier(0.4);
  @override
  String message = '';
  @override
  Track? track;
  @override
  List<Track> choices = const [];
  @override
  final destination = ValueNotifier<VoiceDestination?>(null);

  /// Names of the methods that were called, in order.
  final calls = <String>[];

  int count(String name) => calls.where((c) => c == name).length;

  void update(VoidCallback change) {
    change();
    notifyListeners();
  }

  @override
  Future<void> install() async {
    calls.add('install');
    update(() {
      installError = null;
      installProgress = 0;
    });
  }

  @override
  void cancelInstall() {
    calls.add('cancelInstall');
    update(() => installProgress = null);
  }

  @override
  Future<void> uninstall() async {
    calls.add('uninstall');
    update(() => engineStatus = SpeechEngineStatus.notInstalled);
  }

  @override
  Future<void> start() async {
    calls.add('start');
    update(() => phase = VoicePhase.listening);
  }

  @override
  Future<void> choose(Track track) async => calls.add('choose ${track.id}');

  @override
  Future<void> reject() async => calls.add('reject');

  @override
  void close() {
    calls.add('close');
    update(() {
      phase = VoicePhase.idle;
      choices = const [];
    });
  }

  @override
  Future<void> openMicrophoneSettings() async => calls.add('microphone');

  @override
  bool screenReader = false;
}
