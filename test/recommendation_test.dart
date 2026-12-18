import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/data/music_repository.dart';
import 'package:music_app/recommendation/collaborative.dart';
import 'package:music_app/recommendation/engine.dart';
import 'package:music_app/recommendation/models.dart';
import 'package:music_app/recommendation/ranker.dart';
import 'package:music_app/recommendation/similarity.dart';
import 'package:music_app/recommendation/taste.dart';
import 'package:music_app/recommendation/up_next.dart';
import 'package:music_app/state/library_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

Track song(
  String id, {
  String artist = 'Arijit Singh',
  String? title,
  String? language = 'hindi',
  int? plays = 1000,
  String url = 'https://example.com/a.mp3',
}) => Track(
  id: id,
  title: title ?? 'Song $id',
  artist: artist,
  album: 'Album',
  albumId: 'al-$artist',
  imageUrl: '',
  streamUrl: url,
  duration: const Duration(minutes: 3),
  artistId: artist,
  playCount: plays,
  language: language,
  year: '2024',
);

class _Repo implements MusicRepository {
  _Repo(this.pool);
  final List<Track> pool;
  int searches = 0;

  @override
  Future<List<Track>> searchTracks(String query, {int limit = 20}) async {
    searches++;
    return pool.take(limit).toList();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Future<LibraryController> _library() async {
  SharedPreferences.setMockInitialValues({});
  return LibraryController.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('other releases of a song are the same work, a sibling song is not', () {
    final chalisa = song(
      '1',
      title: 'Hanuman Chalisa',
      artist: 'Sachet Tandon',
    );
    expect(
      sameWork(
        chalisa,
        song('2', title: 'Hanuman Chalisa', artist: 'Anup Jalota'),
      ),
      isTrue,
    );
    expect(
      sameWork(
        chalisa,
        song('3', title: 'Hanuman Chalisa (Lofi)', artist: 'Rasraj Ji Maharaj'),
      ),
      isTrue,
    );
    expect(
      sameWork(
        chalisa,
        song(
          '4',
          title: 'Hanuman Chalisa (From "Hanuman")',
          artist: 'Anup Jalota',
        ),
      ),
      isTrue,
    );
    expect(
      sameWork(
        chalisa,
        song('5', title: 'Hanumanchalisa', artist: 'Hariharan'),
      ),
      isTrue,
    );
    expect(
      sameWork(
        chalisa,
        song('6', title: 'Shri Hanuman Chalisa by Shankar Mahadevan'),
      ),
      isTrue,
    );
    expect(
      sameWork(
        chalisa,
        song(
          '6b',
          title: 'Hanuman Chalisa - Anup Jalota',
          artist: 'Anup Jalota',
        ),
      ),
      isTrue,
    );
    expect(
      sameWork(
        chalisa,
        song(
          '6c',
          title: 'Hanuman Chalisa | Rasraj Ji Maharaj',
          artist: 'Rasraj Ji Maharaj',
        ),
      ),
      isTrue,
    );
    expect(
      sameWork(
        chalisa,
        song('7', title: 'Hanuman Ashtak', artist: 'Hariharan'),
      ),
      isFalse,
    );
    expect(
      sameWork(
        chalisa,
        song('8', title: 'Achyutam Keshavam', artist: 'Sachet Tandon'),
      ),
      isFalse,
    );
  });

  test('a bhajan does not follow a romantic or ordinary song', () {
    final romantic = song('r', title: 'Tum Hi Ho Romantic');
    final film = song('f', title: 'Tum Hi Ho');
    final bhajan = song('b', title: 'Hanuman Chalisa');
    final love = song('l', title: 'Love Song');
    expect(songKindsConflict(romantic, bhajan), isTrue);
    expect(songKindsConflict(film, bhajan), isTrue);
    expect(songKindsConflict(bhajan, love), isTrue);
    expect(songKindsConflict(bhajan, song('ram', title: 'Ram Siya Ram')), isFalse);
    expect(
      siblingQueries(film).any((q) => q.contains('bhajan')),
      isFalse,
    );
    expect(siblingQueries(bhajan), contains('hanuman bhajan'));

    final next = UpNext.pick(
      seed: romantic,
      pool: [
        bhajan,
        love,
        song('party', title: 'Party Song'),
        song('plain', title: 'Kesariya'),
      ],
    );
    expect(next.map((t) => t.id), ['l', 'plain']);
  });

  test('up next keeps the singer and related songs, not the same song', () {
    final seed = song(
      'seed',
      title: 'Hanuman Chalisa',
      artist: 'Sachet Tandon',
    );
    final next = UpNext.pick(
      seed: seed,
      pool: [
        seed,
        song('c1', title: 'Hanuman Chalisa', artist: 'Anup Jalota'),
        song(
          'c2',
          title: 'Hanuman Chalisa (Lofi)',
          artist: 'Rasraj Ji Maharaj',
        ),
        song('c3', title: 'Hanumanchalisa', artist: 'Shankar Mahadevan'),
        song(
          'c4',
          title: 'Hanuman Chalisa - Anup Jalota',
          artist: 'Anup Jalota',
        ),
        song('ashtak', title: 'Hanuman Ashtak', artist: 'Hariharan'),
        song('baan', title: 'Bajrang Baan', artist: 'Anuradha Paudwal'),
        song('ram', title: 'Ram Siya Ram', artist: 'Sachet Tandon'),
        song('achyutam', title: 'Achyutam Keshavam', artist: 'Sachet Tandon'),
        song('other', title: 'Kesariya', artist: 'Arijit Singh'),
      ],
    );
    final ids = next.map((t) => t.id).toList();
    expect(ids, isNot(contains('seed')));
    expect(ids, isNot(contains('c1')));
    expect(ids, isNot(contains('c2')));
    expect(ids, isNot(contains('c3')));
    expect(ids, isNot(contains('c4')));
    expect(ids.first, 'ram');
    expect(ids, containsAll(['ashtak', 'achyutam', 'ram']));
    expect(ids.indexOf('ashtak'), lessThan(ids.indexOf('other')));
    expect(ids.indexOf('baan'), greaterThan(ids.indexOf('ashtak')));
  });

  test('up next skips listening history even when the catalog returns it', () {
    final seed = song('seed', title: 'Tum Hi Ho');
    final next = UpNext.pick(
      seed: seed,
      pool: [
        song('heard', title: 'Kesariya'),
        song('fresh', title: 'Raabta'),
        song('again', title: 'Kesariya (Lofi)', artist: 'Other'),
      ],
      avoid: [song('heard', title: 'Kesariya')],
    );
    expect(next.map((t) => t.id), ['fresh']);
  });

  test('a search page of only covers builds an empty local up-next', () {
    final seed = song(
      'seed',
      title: 'Hanuman Chalisa',
      artist: 'Sachet Tandon',
    );
    final next = UpNext.pick(
      seed: seed,
      pool: [
        seed,
        song('c1', title: 'Hanuman Chalisa', artist: 'Anup Jalota'),
        song(
          'c2',
          title: 'Hanuman Chalisa (Lofi)',
          artist: 'Rasraj Ji Maharaj',
        ),
        song(
          'c3',
          title: 'Hanuman Chalisa - Anup Jalota',
          artist: 'Anup Jalota',
        ),
        song('c4', title: 'Shri Hanuman Chalisa by Shankar Mahadevan'),
      ],
    );
    expect(next, isEmpty);
  });

  test('radio pool weaves seed artist with related and other artists', () {
    // Mimics station/similar results after a search tap — not the search page.
    final seed = song('seed', title: 'Kesariya', artist: 'Arijit Singh');
    final next = UpNext.pick(
      seed: seed,
      pool: [
        song('a1', title: 'Apna Bana Le', artist: 'Arijit Singh'),
        song('a2', title: 'Satranga', artist: 'Arijit Singh'),
        song('a3', title: 'Sajni', artist: 'Arijit Singh'),
        song('a4', title: 'Humdard', artist: 'Arijit Singh'),
        song('r1', title: 'Raataan Lambiyan', artist: 'Jubin Nautiyal'),
        song('r2', title: 'Tere Hawale', artist: 'Arijit Singh'),
        song('o1', title: 'Besharam Rang', artist: 'Shilpa Rao'),
        song('o2', title: 'What Jhumka', artist: 'Arijit Singh'),
        song('o3', title: 'Jhoome Jo Pathaan', artist: 'Arijit Singh'),
        song('o4', title: 'Pasoori', artist: 'Ali Sethi'),
      ],
      limit: 8,
    );
    final ids = next.map((t) => t.id).toList();
    expect(ids, isNot(contains('seed')));
    expect(ids.first, 'a1');
    // Seed artist leads but does not monopolize the queue.
    final arijitCount = next
        .where((t) => t.artist == 'Arijit Singh')
        .length;
    expect(arijitCount, lessThanOrEqualTo(3));
    expect(ids, contains('o4'));
    expect(ids, contains('r1'));
  });

  test('metadata similarity prefers the same artist and language', () {
    final a = song('1', title: 'Kesariya');
    final b = song('2', title: 'Tum Hi Ho');
    final c = song(
      '3',
      artist: 'Drake',
      language: 'english',
      title: 'One Dance',
    );
    expect(
      ContentSimilarity.between(a, b),
      greaterThan(ContentSimilarity.between(a, c)),
    );
  });

  test('missing metadata scores zero instead of inventing features', () {
    const bare = Track(
      id: 'x',
      title: 'Untitled',
      artist: '',
      album: '',
      albumId: '',
      imageUrl: '',
      streamUrl: 'https://example.com/x.mp3',
      duration: Duration.zero,
    );
    expect(ContentSimilarity.between(bare, song('1')), 0);
  });

  test('an early skip is stronger negative evidence than a late skip', () {
    final early = TasteBuilder.skipPenalty(
      RecEvent(
        id: '1',
        type: RecEventType.trackSkipped,
        at: DateTime(2026),
        sessionId: 's',
        positionMs: 4000,
        durationMs: 180000,
      ),
    );
    final late = TasteBuilder.skipPenalty(
      RecEvent(
        id: '2',
        type: RecEventType.trackSkipped,
        at: DateTime(2026),
        sessionId: 's',
        positionMs: 160000,
        durationMs: 180000,
      ),
    );
    expect(early, greaterThan(late));
  });

  test('ranker drops unavailable tracks, dislikes, and repeated artists', () {
    final liked = song('like', artist: 'Liked Artist');
    final candidates = [
      Candidate(
        track: song('a1', artist: 'Liked Artist', title: 'One'),
        sources: {'taste'},
        sourceScores: {'taste': 1},
      ),
      Candidate(
        track: song('a2', artist: 'Liked Artist', title: 'Two'),
        sources: {'taste'},
        sourceScores: {'taste': 1},
      ),
      Candidate(
        track: song('a3', artist: 'Liked Artist', title: 'Three'),
        sources: {'taste'},
        sourceScores: {'taste': 1},
      ),
      Candidate(
        track: song('bad', url: ''),
        sources: {'taste'},
        sourceScores: {'taste': 1},
      ),
      Candidate(
        track: song('nope', artist: 'Blocked'),
        sources: {'taste'},
        sourceScores: {'taste': 1},
      ),
      Candidate(
        track: song('other', artist: 'New Artist', language: 'punjabi'),
        sources: {'discovery'},
        sourceScores: {'discovery': 1},
      ),
    ];
    final ranked = const Ranker().rank(
      candidates: candidates,
      taste: TasteSnapshot(
        longArtists: const {'liked artist': 4},
        sessionArtists: const {},
        languages: const {'hindi': 2},
        likedIds: {liked.id},
        recentIds: const [],
        blockedTrackIds: const {},
        blockedArtists: const {'blocked'},
        hourAffinity: const {},
        searchQueries: const [],
        interactionCount: 8,
      ),
      seeds: [liked],
      collaborative: CollaborativeIndex(),
      sequential: SequentialModel(),
      now: DateTime(2026, 12, 14, 21),
      limit: 10,
    );
    expect(ranked.map((r) => r.track.id), isNot(contains('bad')));
    expect(ranked.map((r) => r.track.id), isNot(contains('nope')));
    expect(
      ranked.where((r) => r.track.artist == 'Liked Artist').length,
      lessThanOrEqualTo(2),
    );
    expect(ranked.first.track.artist, 'Liked Artist');
  });

  test('sequential model learns the song that followed', () {
    final model = SequentialModel()
      ..rebuild([
        RecEvent(
          id: '1',
          type: RecEventType.trackStarted,
          at: DateTime(2026, 1, 1, 10),
          sessionId: 's',
          trackId: 'a',
        ),
        RecEvent(
          id: '2',
          type: RecEventType.trackStarted,
          at: DateTime(2026, 1, 1, 10, 4),
          sessionId: 's',
          trackId: 'b',
        ),
      ]);
    expect(
      model.probability('a', 'b'),
      greaterThan(model.probability('a', 'z')),
    );
  });

  test(
    'cold start and empty history still return playable catalog songs',
    () async {
      final library = await _library();
      final pool = [
        song('1', artist: 'Arijit Singh'),
        song('2', artist: 'Diljit Dosanjh', language: 'punjabi'),
        song('gone', url: ''),
      ];
      final engine = RecommendationEngine(
        repository: _Repo(pool),
        library: library,
      )..ingest(const []);
      final ranked = await engine.recommend(limit: 8);
      expect(ranked, isNotEmpty);
      expect(ranked.every((r) => r.track.streamUrl.isNotEmpty), isTrue);
      expect(engine.snapshot().coldStart, isTrue);
    },
  );

  test('offline metrics reward a hit in the top results', () {
    final report = evaluate(
      events: [
        RecEvent(
          id: '1',
          type: RecEventType.trackStarted,
          at: DateTime(2026),
          sessionId: 's',
          trackId: 'a',
          artist: 'A',
        ),
        RecEvent(
          id: '2',
          type: RecEventType.trackCompleted,
          at: DateTime(2026),
          sessionId: 's',
          trackId: 'a',
          artist: 'A',
        ),
      ],
      recommendedIds: const ['a', 'b', 'c'],
      relevantIds: const {'a'},
      recommendedTracks: [
        song('a'),
        song('b', artist: 'B'),
      ],
      k: 3,
    );
    expect(report.precisionAtK, closeTo(1 / 3, 0.001));
    expect(report.hitRateAtK, 1);
    expect(report.completionRate, 1);
    expect(report.ndcgAtK, greaterThan(0));
  });

  test('ranking a few hundred candidates stays under 300 ms', () {
    final candidates = [
      for (var i = 0; i < 400; i++)
        Candidate(
          track: song('$i', artist: 'Artist ${i % 40}'),
          sources: {'taste'},
          sourceScores: {'taste': 0.5},
        ),
    ];
    final sw = Stopwatch()..start();
    const Ranker().rank(
      candidates: candidates,
      taste: const TasteSnapshot(
        longArtists: {'artist 1': 3},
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
      seeds: [song('seed')],
      collaborative: CollaborativeIndex(),
      sequential: SequentialModel(),
      now: DateTime(2026, 6, 1, 18),
      limit: 24,
    );
    sw.stop();
    expect(sw.elapsedMilliseconds, lessThan(300));
  });
}
