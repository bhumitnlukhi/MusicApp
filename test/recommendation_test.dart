import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/data/music_repository.dart';
import 'package:music_app/recommendation/collaborative.dart';
import 'package:music_app/recommendation/engine.dart';
import 'package:music_app/recommendation/models.dart';
import 'package:music_app/recommendation/ranker.dart';
import 'package:music_app/recommendation/similarity.dart';
import 'package:music_app/recommendation/taste.dart';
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
