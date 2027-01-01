import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:music_app/data/lyrics_repository.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/data/music_repository.dart';
import 'package:music_app/data/catalog.dart';
import 'package:music_app/data/search_history_store.dart';
import 'package:music_app/main.dart';
import 'package:music_app/personalization/location_source.dart';
import 'package:music_app/personalization/personalization_controller.dart';
import 'package:music_app/recommendation/controller.dart';
import 'package:music_app/recommendation/models.dart';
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
import 'package:music_app/ui/navigation.dart';
import 'package:music_app/ui/screens/artist_screen.dart';
import 'package:music_app/ui/screens/discover_screen.dart';
import 'package:music_app/ui/screens/home_shell.dart';
import 'package:music_app/ui/screens/library_screen.dart';
import 'package:music_app/ui/screens/now_playing_screen.dart';
import 'package:music_app/ui/widgets/common.dart';
import 'package:music_app/ui/widgets/mini_player.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/in_memory_taste_store.dart';

/// Renders every screen at small / large / landscape sizes and with a huge
/// font scale; any RenderFlex overflow or other layout error fails the test.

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
      const [];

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

Future<void> _pumpApp(
  WidgetTester tester, {
  required Size size,
  double textScale = 1,
  bool onboarding = false,
  bool offline = false,
  bool newUser = false,
}) async {
  tester.view.devicePixelRatio = 3;
  tester.view.physicalSize = size * 3;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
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
      child: MusicApp(showOnboarding: onboarding),
    ),
  );
  await _settle(tester);
}

/// Lets entrances and transitions finish (looping animations never settle).
/// Splash holds ~2.4s then fades to Home (~0.8s), so pump past that.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 45; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.tap(finder.first, warnIfMissed: false);
  await _settle(tester);
}

/// Bottom nav labels come after the page content in the tree.
Future<void> _tapNav(WidgetTester tester, String label) async {
  await tester.tap(find.text(label).last, warnIfMissed: false);
  await _settle(tester);
}

Future<void> _back(WidgetTester tester) async {
  final nav = tester.state<NavigatorState>(find.byType(Navigator).first);
  nav.pop();
  await _settle(tester);
}

Future<void> _tearDown(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}

const _sizes = {
  'small phone': Size(320, 568),
  'large phone': Size(412, 915),
  'landscape': Size(800, 360),
};

void main() {
  testWidgets('dragging the cover down closes the player', (tester) async {
    await _pumpApp(tester, size: const Size(412, 915));
    await _tap(tester, find.byType(MiniPlayer));
    expect(find.byType(NowPlayingScreen), findsOneWidget);
    await tester.dragFrom(const Offset(206, 320), const Offset(0, 450));
    await _settle(tester);
    expect(find.byType(NowPlayingScreen), findsNothing);
    await _tearDown(tester);
  });

  testWidgets('Home recovers by itself when the internet returns', (
    tester,
  ) async {
    await _pumpApp(tester, size: const Size(412, 915), offline: true);
    expect(find.text("Couldn't load music"), findsOneWidget);

    _offlineNow = false;
    await tester.pump(const Duration(seconds: 90));
    await _settle(tester);
    expect(find.text("Couldn't load music"), findsNothing);
    await _tearDown(tester);
  });

  for (final MapEntry(key: name, value: size) in _sizes.entries) {
    for (final scale in [1.0, 2.0]) {
      testWidgets('no overflow on $name at ${scale}x text', (tester) async {
        await _pumpApp(tester, size: size, textScale: scale);
        expect(find.text('Music from your region'), findsOneWidget);

        // Tabs.
        for (final tab in ['Search', 'Library', 'Home']) {
          await _tapNav(tester, tab);
        }

        // Home: the filter tabs, the language sheet and the mood sheet.
        // 'Overview' comes last, which also brings the tiles back.
        final filters = find
            .descendant(
              of: find.byType(PillTabs),
              matching: find.byType(Scrollable),
            )
            .first;
        for (final filter in ['Trending', 'For you', 'Charts', 'Overview']) {
          final chip = find.descendant(
            of: find.byType(DiscoverScreen),
            matching: find.text(filter),
          );
          await tester.scrollUntilVisible(
            chip,
            filter == 'Overview' ? -80 : 80,
            scrollable: filters,
          );
          await _tap(tester, chip);
        }
        for (final tooltip in ['Languages', 'Mood radio']) {
          await _tap(tester, find.byTooltip(tooltip));
          await _back(tester);
        }

        // Liked songs is no longer a tab: it opens from a Home tile.
        await tester.ensureVisible(find.text('Liked songs').first);
        await tester.pump();
        unawaited(
          tester.element(find.byType(HomeShell)).openLiked(),
        );
        await _settle(tester);
        await _back(tester);

        // Library sub-tabs.
        await _tapNav(tester, 'Library');
        final pills = find
            .descendant(
              of: find.byType(LibraryScreen),
              matching: find.byType(Scrollable),
            )
            .first;
        for (final sub in ['Artists', 'Albums', 'Liked', 'Playlists']) {
          final pill = find.descendant(
            of: find.byType(LibraryScreen),
            matching: find.text(sub),
          );
          // 'Playlists' is the first pill: scroll back to the start for it.
          await tester.scrollUntilVisible(
            pill,
            sub == 'Playlists' ? -80 : 80,
            scrollable: pills,
          );
          await _tap(tester, pill);
        }
        await _tapNav(tester, 'Home');

        BuildContext shell() => tester.element(find.byType(HomeShell));

        // A mix (collection screen), then back.
        unawaited(shell().openMix(Catalog.madeForYou.first));
        await _settle(tester);
        await _back(tester);

        // A catalog playlist and the language settings.
        unawaited(shell().openCatalogPlaylist(_FakeRepo._playlist));
        await _settle(tester);
        await _back(tester);
        unawaited(shell().openLanguages());
        await _settle(tester);
        await _back(tester);

        // An album.
        unawaited(shell().openAlbum('a1'));
        await _settle(tester);
        await _back(tester);

        // Artist page, both tabs.
        unawaited(shell().openArtist('ar1'));
        await _settle(tester);
        await tester.scrollUntilVisible(
          find.text('About'),
          120,
          scrollable: find
              .descendant(
                of: find.byType(ArtistScreen),
                matching: find.byType(Scrollable),
              )
              .first,
        );
        await _tap(tester, find.text('About'));
        await _back(tester);

        // Now Playing → Queue / Lyrics.
        await _tap(
          tester,
          find.descendant(
            of: find.byType(MiniPlayer),
            matching: find.text(_tracks.first.title),
          ),
        );
        BuildContext nowPlaying() =>
            tester.element(find.byType(NowPlayingScreen));
        unawaited(nowPlaying().openQueue());
        await _settle(tester);
        await _back(tester);
        unawaited(nowPlaying().openLyrics());
        await _settle(tester);
        await _back(tester);
        await _back(tester);

        await _tearDown(tester);
      });
    }

    testWidgets('offline Home fits on $name at 2.0x text', (tester) async {
      await _pumpApp(tester, size: size, textScale: 2, offline: true);
      expect(find.text("Couldn't load music"), findsOneWidget);
      // The card can be taller than the space above the bars.
      await tester.drag(find.text('Try again'), const Offset(0, -260));
      await _settle(tester);
      await _tap(tester, find.text('Open songs on this phone'));
      expect(find.byType(LibraryScreen), findsOneWidget);
      await _tearDown(tester);
    });

    testWidgets('new listener Home fits on $name at 2.0x text', (tester) async {
      await _pumpApp(tester, size: size, textScale: 2, newUser: true);
      unawaited(
        tester
            .element(find.byType(HomeShell))
            .read<RecommendationController>()
            .completeTasteOnboarding(
              const TasteProfile(
                languages: ['hindi'],
                artistIds: ['ar1', 'ar2'],
                artistNames: ['A Very Long Artist Name Indeed', 'Another'],
                genres: [],
              ),
            ),
      );
      await _settle(tester);
      expect(find.text('Based on the artists you picked'), findsOneWidget);
      await _tearDown(tester);
    });

    testWidgets('onboarding fits on $name', (tester) async {
      await _pumpApp(tester, size: size, textScale: 2, onboarding: true);
      await _tearDown(tester);
    });
  }
}
