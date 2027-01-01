import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/core/theme/app_theme.dart';
import 'package:music_app/data/lyrics_repository.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/data/music_repository.dart';
import 'package:music_app/data/search_history_store.dart';
import 'package:music_app/recommendation/controller.dart';
import 'package:music_app/recommendation/models.dart';
import 'package:music_app/state/accent_controller.dart';
import 'package:music_app/state/library_controller.dart';
import 'package:music_app/state/player_controller.dart';
import 'package:music_app/ui/screens/search_screen.dart';
import 'package:music_app/ui/screens/taste_onboarding_screen.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _Repo implements MusicRepository {
  final artistSearches = <String>[];
  bool offline = false;

  @override
  Future<List<Track>> searchTracks(String query, {int limit = 20}) async =>
      const [];

  @override
  Future<List<ArtistSummary>> searchArtists(
    String query, {
    int limit = 10,
  }) async {
    artistSearches.add(query);
    if (offline) throw const SocketException('offline');
    return [ArtistSummary(id: 'id-$query', name: query, imageUrl: '')];
  }

  @override
  Future<List<AlbumSummary>> searchAlbums(
    String query, {
    int limit = 10,
  }) async => const [];

  @override
  Future<HomeFeed> homeFeed(List<String> languages) async {
    if (offline) throw const SocketException('offline');
    return HomeFeed(languages: languages, fetchedAt: DateTime.now());
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Reco extends ChangeNotifier implements RecommendationController {
  final searches = <String>[];

  @override
  TasteProfile tasteProfile = TasteProfile.empty;

  @override
  void recordSearch(String query) => searches.add(query);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Lyrics implements LyricsRepository {
  @override
  Future<List<LyricSearchHit>> search(String query, {int limit = 20}) async =>
      const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Player extends ChangeNotifier implements PlayerController {
  @override
  Track? get current => null;

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

void main() {
  late _Repo repo;
  late _Reco reco;
  late SearchHistoryStore history;

  Future<void> open(WidgetTester tester, Widget screen) async {
    SharedPreferences.setMockInitialValues({});
    history = await SearchHistoryStore.load();
    final library = await LibraryController.load();
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          Provider<MusicRepository>.value(value: repo),
          Provider<LyricsRepository>.value(value: _Lyrics()),
          ChangeNotifierProvider<RecommendationController>.value(value: reco),
          ChangeNotifierProvider(create: (_) => AccentController(_Player())),
          ChangeNotifierProvider.value(value: history),
          ChangeNotifierProvider.value(value: library),
        ],
        child: MaterialApp(theme: AppTheme.dark, home: screen),
      ),
    );
    await tester.pump(const Duration(milliseconds: 500));
  }

  setUp(() {
    repo = _Repo();
    reco = _Reco();
  });

  group('search box', () {
    testWidgets('half-typed text is not a search the listener made', (
      tester,
    ) async {
      await open(tester, const SearchScreen());
      await tester.enterText(find.byType(TextField), 'ari');
      await tester.pump(const Duration(seconds: 1));
      await tester.enterText(find.byType(TextField), 'arijit');
      await tester.pump(const Duration(seconds: 1));
      expect(repo.artistSearches, ['ari', 'arijit']);
      expect(reco.searches, isEmpty);
      expect(history.history, isEmpty);

      await tester.testTextInput.receiveAction(TextInputAction.search);
      await tester.pump(const Duration(seconds: 1));
      expect(reco.searches, ['arijit']);
      expect(history.history, ['arijit']);
    });

    testWidgets('Clear also stops the search still waiting to run', (
      tester,
    ) async {
      await open(tester, const SearchScreen());
      await tester.enterText(find.byType(TextField), 'arijit');
      await tester.pump(const Duration(milliseconds: 100));
      await tester.tap(find.byTooltip('Clear'));
      await tester.pump(const Duration(seconds: 1));
      expect(repo.artistSearches, isEmpty);
    });
  });

  group('taste quiz', () {
    testWidgets('Back returns to the previous step with the picks kept', (
      tester,
    ) async {
      await open(tester, const TasteOnboardingScreen());
      await tester.tap(find.text('Hindi'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Continue'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Who do you play most?'), findsOneWidget);
      expect(find.text('2 of 3'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('What do you listen to?'), findsOneWidget);

      // Hindi is still picked, so Continue goes straight on.
      await tester.tap(find.text('Continue'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Who do you play most?'), findsOneWidget);
    });

    testWidgets('a retake starts from the last answers', (tester) async {
      reco.tasteProfile = TasteProfile(
        languages: const ['hindi'],
        artistIds: const ['1', '2'],
        artistNames: const ['Arijit Singh', 'Pritam'],
        genres: const ['Romantic'],
        completedAt: DateTime(2026),
      );
      await open(tester, const TasteOnboardingScreen(replaceWithHome: false));
      await tester.tap(find.text('Continue'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('Pick 3 more'), findsOneWidget);
      expect(find.byTooltip('Remove Arijit Singh'), findsOneWidget);
      expect(find.byTooltip('Remove Pritam'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
        isNull,
      );

      await tester.tap(find.byTooltip('Remove Pritam'));
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Pick 4 more'), findsOneWidget);
    });

    testWidgets('a fourth language is not added', (tester) async {
      await open(tester, const TasteOnboardingScreen());
      for (final name in ['Hindi', 'English', 'Punjabi', 'Gujarati']) {
        await tester.ensureVisible(find.text(name).last);
        await tester.tap(find.text(name).last);
        await tester.pump(const Duration(milliseconds: 300));
      }
      expect(find.byIcon(Icons.check_circle_outline_rounded), findsNWidgets(3));
    });

    testWidgets('offline artists can be retried or skipped', (tester) async {
      repo.offline = true;
      await open(tester, const TasteOnboardingScreen());
      await tester.tap(find.text('Hindi'));
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Continue'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('No internet'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      await tester.ensureVisible(find.text('Skip this step'));
      await tester.tap(find.text('Skip this step'));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('What fits your day?'), findsOneWidget);
    });
  });
}
