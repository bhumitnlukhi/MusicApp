import 'package:firebase_analytics/firebase_analytics.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_crashlytics/firebase_crashlytics.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_theme.dart';
import 'data/cloud_media_repository.dart';
import 'data/fallback_media_repository.dart';
import 'data/lyrics_repository.dart';
import 'data/music_repository.dart';
import 'data/search_history_store.dart';
import 'personalization/personalization_controller.dart';
import 'recommendation/controller.dart';
import 'state/accent_controller.dart';
import 'state/equalizer_controller.dart';
import 'state/home_controller.dart';
import 'state/in_app_review_controller.dart';
import 'state/library_controller.dart';
import 'state/local_audio_controller.dart';
import 'state/lyrics_controller.dart';
import 'state/player_controller.dart';
import 'state/sleep_timer_controller.dart';
import 'state/stream_quality_controller.dart';
import 'state/theme_mode_controller.dart';
import 'ui/screens/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await Firebase.initializeApp();

  // Forward Flutter fatal errors to Crashlytics
  FlutterError.onError = (errorDetails) {
    FirebaseCrashlytics.instance.recordFlutterFatalError(errorDetails);
  };

  // Forward uncaught asynchronous errors to Crashlytics
  PlatformDispatcher.instance.onError = (error, stack) {
    FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
    return true;
  };

  SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);

  // Background playback + lock-screen / notification controls.
  await JustAudioBackground.init(
    androidNotificationChannelId: 'com.bestminders.music_app.audio',
    androidNotificationChannelName: 'Playback',
    androidNotificationOngoing: false,
  );

  final library = await LibraryController.load();
  final themeMode = await ThemeModeController.load();
  final streamQuality = await StreamQualityController.load();
  final searchHistory = await SearchHistoryStore.load();
  final inAppReviewController = InAppReviewController()..start();

  final cloudRepository = CloudMediaRepository(quality: streamQuality);
  final musicRepository = FallbackMediaRepository(primary: cloudRepository);
  final playerController = PlayerController(
    onTrackStarted: library.addRecent,
    refreshTracks: musicRepository.refreshTracks,
    streamQuality: streamQuality,
  );
  final equalizer = await EqualizerController.load(
    androidEqualizer: playerController.androidEqualizer,
  );

  runApp(
    MultiProvider(
      providers: [
        // Swap CloudMediaRepository for another MusicRepository to change the
        // music source — no UI changes needed.
        ChangeNotifierProvider.value(value: streamQuality),
        ChangeNotifierProvider.value(value: searchHistory),
        ChangeNotifierProvider.value(value: inAppReviewController),
        Provider<MusicRepository>(
          create: (_) => musicRepository,
        ),
        Provider<LyricsRepository>(create: (_) => LyricsRepository()),
        ChangeNotifierProvider.value(value: library),
        ChangeNotifierProvider.value(value: themeMode),
        ChangeNotifierProvider.value(value: playerController),
        ChangeNotifierProvider.value(value: equalizer),
        ChangeNotifierProvider(
          create: (_) => SleepTimerController(playerController),
        ),
        ChangeNotifierProvider(
          lazy: false,
          create: (context) => LyricsController(
            repository: context.read<LyricsRepository>(),
            player: context.read<PlayerController>(),
          ),
        ),
        ChangeNotifierProvider(
          lazy: false,
          create: (_) => PersonalizationController()..start(),
        ),
        ChangeNotifierProvider(
          create: (context) => RecommendationController(
            repository: context.read<MusicRepository>(),
            library: library,
            player: context.read<PlayerController>(),
            languageSettings: context.read<PersonalizationController>(),
          )..start(),
        ),
        // Rebuilt on every app open from the listener's languages and taste.
        ChangeNotifierProvider(
          lazy: false,
          create: (context) => HomeController(
            repository: context.read<MusicRepository>(),
            library: library,
            recommendation: context.read<RecommendationController>(),
            personalization: context.read<PersonalizationController>(),
          )..start(),
        ),
        ChangeNotifierProvider(
          create: (_) => LocalAudioController(),
        ),
        // New accent color for every song, taken from its album art.
        ChangeNotifierProvider(
          create: (context) =>
              AccentController(context.read<PlayerController>()),
        ),
      ],
      child: MusicApp(showOnboarding: !library.onboarded),
    ),
  );
}

class MusicApp extends StatelessWidget {
  const MusicApp({super.key, required this.showOnboarding});

  final bool showOnboarding;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Melofy',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark,
      navigatorObservers: [
        FirebaseAnalyticsObserver(analytics: FirebaseAnalytics.instance),
      ],
      scrollBehavior: const _SmoothScrollBehavior(),
      // Cap huge accessibility font sizes so fixed-height rows and cards
      // never overflow, while still honoring the user's setting.
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: mq.textScaler.clamp(maxScaleFactor: 1.25),
          ),
          child: child!,
        );
      },
      // The native launch screen hands off to this splash with no visible jump.
      home: SplashScreen(showOnboarding: showOnboarding),
    );
  }
}

/// Springy iOS-style bounce on every scrollable, on every platform.
class _SmoothScrollBehavior extends MaterialScrollBehavior {
  const _SmoothScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) =>
      const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics());
}
