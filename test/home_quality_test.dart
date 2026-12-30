import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/catalog.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/data/music_repository.dart';
import 'package:music_app/personalization/personalization_controller.dart';
import 'package:music_app/recommendation/collaborative.dart';
import 'package:music_app/recommendation/controller.dart';
import 'package:music_app/recommendation/engine.dart';
import 'package:music_app/recommendation/models.dart';
import 'package:music_app/recommendation/ranker.dart';
import 'package:music_app/recommendation/similarity.dart';
import 'package:music_app/recommendation/taste.dart';
import 'package:music_app/state/home_controller.dart';
import 'package:music_app/state/library_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _words = [
  'amber', 'birch', 'cedar', 'delta', 'ember', 'fjord', 'grove', 'harbor', //
  'indigo', 'jasper', 'karma', 'lagoon', 'meadow', 'nectar', 'opal', 'prism',
  'quartz', 'raven', 'saffron', 'tundra', 'umbra', 'velvet', 'willow',
  'xenon', 'yonder', 'zephyr', 'cobalt', 'drift', 'echo', 'flint',
];

/// A song whose title is unlike the others, so dedupe keeps them all.
Track song(
  String id,
  String artist,
  int n, {
  String? title,
  String? mood,
  String year = '2020',
  int? plays,
}) =>
    Track(
      id: id,
      title: title ?? '${_words[n % 30]} ${_words[(n * 7 + 3) % 30]} $id',
      artist: artist,
      album: 'x',
      albumId: 'x$id',
      imageUrl: '',
      streamUrl: 'https://example.com/$id.mp3',
      duration: const Duration(minutes: 3),
      language: 'hindi',
      year: year,
      playCount: plays,
      moodTag: mood,
    );

class _Repo implements MusicRepository {
  final stations = <String>[];
  List<Track> feed = [for (var i = 0; i < 20; i++) song('feed$i', 'Feed $i', i)];

  @override
  Future<List<Track>> artistStation(
    String artist, {
    String? language,
    int limit = 20,
  }) async {
    stations.add(artist);
    final n = stations.length;
    return [
      for (var i = 0; i < 10; i++)
        song('st$n-$i', '$artist peer $i', n * 10 + i),
    ];
  }

  @override
  Future<HomeFeed> homeFeed(List<String> languages) async => HomeFeed(
    languages: languages,
    fetchedAt: DateTime.now(),
    tracks: feed,
  );

  @override
  Future<List<Track>> similarTracks(Track seed, {int limit = 20}) async => [
    song('dup', 'Dup', 5),
  ];

  @override
  Future<List<Track>> stationTracks(
    List<Track> seeds, {
    String? language,
    int limit = 20,
  }) async => [song('dup', 'Dup', 5)];

  @override
  Future<List<Track>> searchTracks(String query, {int limit = 20}) async => [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _picks = [
  'Arijit Singh',
  'Shreya Ghoshal',
  'Pritam',
  'Badshah',
  'Neha Kakkar',
];

Future<(RecommendationEngine, _Repo)> _engine({
  List<Track> recent = const [],
}) async {
  SharedPreferences.setMockInitialValues({});
  final library = await LibraryController.load();
  for (final t in recent) {
    library.addRecent(t);
  }
  final repo = _Repo();
  final engine = RecommendationEngine(
    repository: repo,
    library: library,
    taste: TasteBuilder(),
    ranker: const Ranker(),
  )..languages = () => ['hindi'];
  final now = DateTime.now();
  engine.ingest([
    for (final artist in _picks)
      for (final type in [RecEventType.tasteSeed, RecEventType.artistFollowed])
        RecEvent(
          id: '$artist$type',
          type: type,
          at: now,
          sessionId: 's',
          artist: artist,
        ),
  ]);
  return (engine, repo);
}

List<RankedTrack> _rank(
  List<Track> tracks, {
  Map<String, int> unplayedShows = const {},
  DateTime? now,
  bool newOnly = false,
}) => const Ranker().rank(
  candidates: [
    for (final t in tracks)
      Candidate(track: t, sources: {'s'}, sourceScores: {'s': 1}),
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
    interactionCount: 0,
  ),
  seeds: const [],
  collaborative: CollaborativeIndex(),
  sequential: SequentialModel(),
  unplayedShows: unplayedShows,
  isNewReleases: newOnly,
  now: now ?? DateTime(2026, 12, 16, 12),
);

class _SlowReco implements RecommendationController {
  final pending = <String, Completer<List<Track>>>{};

  @override
  Future<List<Track>> forSelection(
    String selection, {
    String? language,
    int limit = 24,
  }) => (pending['$language'] = Completer<List<Track>>()).future;

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      invocation.memberName == #dynamicMixesForSelection
      ? Future.value(<({String id, String title, List<Track> tracks})>[])
      : super.noSuchMethod(invocation);
}

class _Stub implements LibraryController, PersonalizationController {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('candidates', () {
    test('every artist picked in onboarding feeds the first Home', () async {
      final (engine, repo) = await _engine();
      await engine.recommend(limit: 20);
      expect(repo.stations.toSet(), _picks.toSet());
    });

    test('a song two sources agree on remembers both', () async {
      final (engine, _) = await _engine(recent: [song('r', 'R', 9)]);
      final ranked = await engine.recommend(limit: 40);
      expect(ranked.firstWhere((r) => r.track.id == 'dup').sources, {
        'station',
        'similar',
      });
    });
  });

  group('rows', () {
    test('no song appears in two rows', () async {
      final (engine, _) = await _engine();
      final picked = [
        for (final r in await engine.recommend(limit: 20)) r.track,
      ];
      final mixes = await engine.dynamicMixes(language: null, exclude: picked);
      final shown = [
        for (final t in picked) t.id,
        for (final mix in mixes) ...mix.tracks.map((t) => t.id),
      ];
      expect(mixes, isNotEmpty);
      expect(shown.toSet().length, shown.length);
    });

    test('Deep Cuts leaves out both big hits and unheard uploads', () async {
      final (engine, repo) = await _engine();
      const plays = [40, 300000, 250000000];
      repo.feed = [
        for (var i = 0; i < 30; i++)
          song('feed$i', 'Feed $i', i, plays: plays[i % 3]),
      ];
      final mixes = await engine.dynamicMixes(limit: 6);
      final deep = mixes.firstWhere((m) => m.id == 'deep_cuts').tracks;
      expect(deep, isNotEmpty);
      for (final t in deep) {
        expect(t.playCount, anyOf(isNull, 300000));
      }
    });

    test('a slow old language never replaces the new one', () async {
      final reco = _SlowReco();
      final home = HomeController(
        repository: _Repo(),
        library: _Stub(),
        recommendation: reco,
        personalization: _Stub(),
      );
      home.selectedLanguageFilter = 'Hindi';
      home.selectedLanguageFilter = 'Punjabi';
      reco.pending['Punjabi']!.complete([song('new', 'A', 1)]);
      await pumpEventQueue();
      reco.pending['Hindi']!.complete([song('old', 'B', 2)]);
      await pumpEventQueue();
      expect(home.picked.single.id, 'new');
    });

    test('Trending has songs of its own to fall back on', () {
      expect(LocalCatalog.filters(['hindi']), contains('Trending'));
    });
  });

  group('ranking', () {
    test('a calm song fits late night better than a workout one', () {
      final ranked = _rank([
        song('calm', 'A', 1, mood: 'chill'),
        song('loud', 'B', 2, mood: 'workout'),
      ], now: DateTime(2026, 12, 16, 23));
      double context(String id) =>
          ranked.firstWhere((r) => r.track.id == id).parts['context']!;
      expect(context('calm'), greaterThan(context('loud')));
    });

    test('an old hit repackaged this year is not a new release', () {
      final year = '${DateTime.now().year}';
      final hit = song('hit', 'A', 1, year: year, plays: 215000000);
      final fresh = song('new', 'B', 2, year: year, plays: 400000);
      expect(hit.releaseYear, isNull);
      expect(fresh.releaseYear, DateTime.now().year);
      final ranked = _rank([hit, fresh], now: DateTime.now(), newOnly: true);
      expect(ranked.first.track.id, 'new');
    });

    test('a song shown again and again without a play drops', () {
      final tracks = [song('a', 'A', 1), song('b', 'B', 2)];
      final top = _rank(tracks).first.track.id;
      final after = _rank(tracks, unplayedShows: {top: 4});
      expect(after.first.track.id, isNot(top));
    });
  });

  test('comparing hundreds of songs stays fast', () {
    final tracks = [for (var i = 0; i < 300; i++) song('$i', 'Artist $i', i)];
    final watch = Stopwatch()..start();
    var same = 0;
    for (final a in tracks) {
      for (final b in tracks) {
        if (sameWork(a, b)) same++;
      }
    }
    expect(same, greaterThanOrEqualTo(tracks.length));
    // It took about ten seconds when every comparison parsed both titles.
    expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
  });
}
