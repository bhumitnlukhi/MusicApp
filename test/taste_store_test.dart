import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/recommendation/collaborative.dart';
import 'package:music_app/recommendation/models.dart';
import 'package:music_app/recommendation/ranker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/in_memory_taste_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(ensureSqfliteFfi);

  test('TasteStore inserts, loads, and prunes events', () async {
    final taste = await inMemoryTasteStore('crud');
    final now = DateTime(2026, 6, 1);
    await taste.insertEvents([
      for (var i = 0; i < 5; i++)
        RecEvent(
          id: 'e$i',
          type: RecEventType.trackCompleted,
          at: now.add(Duration(minutes: i)),
          sessionId: 's',
          trackId: 't$i',
          artist: 'Artist $i',
          language: 'hindi',
        ),
    ]);

    final loaded = await taste.loadAllEvents();
    expect(loaded, hasLength(5));
    expect(loaded.first.trackId, 't0');

    await taste.replaceBlocks(
      tracks: {'t1'},
      artists: {'blocked artist'},
    );
    final blocks = await taste.loadBlocks();
    expect(blocks.tracks, contains('t1'));
    expect(blocks.artists, contains('blocked artist'));

    await taste.saveTasteProfile(
      TasteProfile(
        languages: const ['hindi', 'gujarati'],
        artistIds: const ['a1'],
        artistNames: const ['Arijit Singh'],
        genres: const ['Romantic'],
        completedAt: now,
      ),
    );
    final profile = await taste.loadTasteProfile();
    expect(profile.isComplete, isTrue);
    expect(profile.languages, ['hindi', 'gujarati']);
    expect(profile.artistNames, ['Arijit Singh']);

    final dropped = await taste.pruneEvents(max: 2);
    expect(dropped, 3);
    expect(await taste.eventCount(), 2);

    await taste.clearAll();
    expect(await taste.eventCount(), 0);
    expect((await taste.loadTasteProfile()).isComplete, isFalse);

    await taste.close();
  });

  test('legacy SharedPreferences events migrate once', () async {
    SharedPreferences.setMockInitialValues({
      'rec_events':
          '[{"id":"legacy","type":"trackStarted","at":1710000000000,"sessionId":"s","trackId":"x"}]',
      'rec_blocked_tracks': ['bad'],
      'rec_blocked_artists': ['skip me'],
    });
    final prefs = await SharedPreferences.getInstance();
    final store = await inMemoryTasteStore('legacy');
    expect(await store.importLegacyPrefs(prefs), isTrue);
    expect(await store.loadAllEvents(), hasLength(1));
    expect((await store.loadBlocks()).tracks, contains('bad'));
    expect(prefs.getString('rec_events'), isNull);
    expect(await store.importLegacyPrefs(prefs), isFalse);
    await store.close();
  });

  test('RankWeights.forContext boosts session and weekend freshness', () {
    const cold = TasteSnapshot(
      longArtists: {},
      sessionArtists: {},
      languages: {'hindi': 1},
      likedIds: {},
      recentIds: [],
      blockedTrackIds: {},
      blockedArtists: {},
      hourAffinity: {},
      searchQueries: [],
      interactionCount: 0,
    );
    final weekend = RankWeights.forContext(
      taste: cold,
      now: DateTime(2026, 12, 19), // Saturday
      continuousPlay: true,
    );
    final weekday = RankWeights.forContext(
      taste: cold,
      now: DateTime(2026, 12, 16), // Wednesday
      continuousPlay: false,
    );
    expect(weekend.session, greaterThan(weekday.session));
    expect(weekend.freshness, greaterThan(weekday.freshness));
    expect(weekend.language, greaterThan(const RankWeights().language));
  });

  test('lessLikeThis soft-penalizes matching artists in ranker', () {
    Track track(String id, String artist) => Track(
          id: id,
          title: 'Song $id',
          artist: artist,
          album: '',
          albumId: '',
          imageUrl: '',
          streamUrl: 'https://example.com/$id.mp3',
          duration: const Duration(minutes: 3),
          language: 'hindi',
        );

    final ranked = const Ranker().rank(
      candidates: [
        Candidate(
          track: track('1', 'Same Artist'),
          sources: {'taste'},
          sourceScores: {'taste': 1},
        ),
        Candidate(
          track: track('2', 'Other Artist'),
          sources: {'taste'},
          sourceScores: {'taste': 0.9},
        ),
      ],
      taste: const TasteSnapshot(
        longArtists: {},
        sessionArtists: {},
        languages: {'hindi': 1},
        likedIds: {},
        recentIds: [],
        blockedTrackIds: {},
        blockedArtists: {},
        hourAffinity: {},
        searchQueries: [],
        interactionCount: 10,
      ),
      seeds: const [],
      collaborative: CollaborativeIndex(),
      sequential: SequentialModel(),
      now: DateTime(2026, 6, 1),
      lessLikeArtists: const {'same artist'},
      limit: 5,
    );
    expect(ranked.first.track.id, '2');
  });
}
