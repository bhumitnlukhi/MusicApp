import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/data/music_repository.dart';
import 'package:music_app/recommendation/controller.dart';
import 'package:music_app/recommendation/models.dart';
import 'package:music_app/recommendation/ranker.dart';
import 'package:music_app/recommendation/up_next.dart';
import 'package:music_app/state/library_controller.dart';
import 'package:music_app/state/player_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/in_memory_taste_store.dart';

Track song(
  String title, {
  String artist = 'A',
  String language = 'hindi',
  int? plays,
}) => Track(
  id: '$title|$artist',
  title: title,
  artist: artist,
  album: '',
  albumId: '',
  imageUrl: '',
  streamUrl: 'https://example.com/a.mp3',
  duration: const Duration(minutes: 3),
  language: language,
  playCount: plays,
);

class _Repo implements MusicRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Player extends ChangeNotifier implements PlayerController {
  @override
  Track? get current => null;
  @override
  List<Track> get upNext => const [];
  @override
  LoopMode get loopMode => LoopMode.off;
  @override
  Stream<Duration> get positionStream => const Stream.empty();
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

List<RankedTrack> ranked(List<Track> tracks) => [
  for (final (i, t) in tracks.indexed)
    RankedTrack(
      track: t,
      score: 1 - i / 100,
      parts: const {},
      sources: const {'station'},
    ),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('onboarding saves every chosen artist', () async {
    SharedPreferences.setMockInitialValues({});
    final rec = RecommendationController(
      repository: _Repo(),
      library: await LibraryController.load(),
      player: _Player(),
      store: memoryTasteStore(),
    );
    const names = ['One', 'Two', 'Three', 'Four', 'Five'];
    await rec.completeTasteOnboarding(
      const TasteProfile(
        languages: ['hindi'],
        artistIds: [],
        artistNames: names,
        genres: [],
        completedAt: null,
      ),
    );
    for (final type in [RecEventType.tasteSeed, RecEventType.artistFollowed]) {
      expect([
        for (final e in rec.events)
          if (e.type == type) e.artist,
      ], names);
    }
    rec.dispose();
  });

  test('undo forgets the dislike, a later unblock keeps it', () async {
    SharedPreferences.setMockInitialValues({});
    final store = memoryTasteStore();
    await store.insertEvent(
      RecEvent(
        id: 'old',
        type: RecEventType.hideArtist,
        at: DateTime.now().subtract(const Duration(days: 1)),
        sessionId: 's',
        artist: 'Old Singer',
      ),
    );
    final rec = RecommendationController(
      repository: _Repo(),
      library: await LibraryController.load(),
      player: _Player(),
      store: store,
    );
    await rec.start();
    final track = song('Kite', artist: 'Star, Guest');
    rec
      ..markNotInterested(track)
      ..hideArtist(track);
    // Long enough for the events to reach the store.
    await Future<void>.delayed(const Duration(milliseconds: 600));

    await rec.unblockTrack(track.id);
    await rec.unblockArtist('star');
    await rec.unblockArtist('old singer');

    for (final events in [rec.events, await store.loadAllEvents()]) {
      expect(
        [
          for (final e in events)
            if (e.type == RecEventType.hideArtist ||
                e.type == RecEventType.notInterested)
              e.id,
        ],
        ['old'],
      );
    }
    rec.dispose();
  });

  const titles = [
    'Kite', 'River', 'Monsoon', 'Lantern', 'Harbour', 'Meadow', 'Ember', //
    'Comet', 'Orchid', 'Falcon', 'Quartz', 'Willow',
  ];

  test('a singer credited second still counts towards the limit', () {
    final list = const Ranker().diversify(
      ranked([
        for (var i = 0; i < 8; i++) song(titles[i], artist: 'C$i, Star'),
        for (var i = 8; i < 12; i++) song(titles[i], artist: 'D$i'),
      ]),
      limit: 8,
    );
    expect(list.where((r) => r.track.artist.contains('Star')), hasLength(4));
  });

  test('each chosen language gets a share', () {
    final list = const Ranker().diversify(
      ranked([
        for (var i = 0; i < 8; i++) song(titles[i], artist: 'H$i'),
        for (var i = 8; i < 12; i++)
          song(titles[i], artist: 'P$i', language: 'punjabi'),
      ]),
      limit: 8,
      shareLanguages: ['hindi', 'punjabi'],
    );
    expect(
      list.where((r) => r.track.language == 'punjabi').length,
      greaterThanOrEqualTo(2),
    );
  });

  group('next song', () {
    test('a second spelling or a sequel of the seed is not next', () {
      final next = UpNext.pick(
        seed: song('Lag Jaa Gale', plays: 9000000),
        pool: [
          song('Lag Ja Gale', artist: 'B', plays: 9000000),
          song('Lag Ja Gale Se Phir', artist: 'C', plays: 9000000),
          song('Monsoon', artist: 'D', plays: 9000000),
        ],
      );
      expect(next.map((t) => t.title), ['Monsoon']);
    });

    test('barely played songs wait behind better ones', () {
      final pool = [
        song('Kite', artist: 'B', plays: 6),
        song('River', artist: 'C', plays: 9000000),
        song('Ember', artist: 'D', plays: 8000000),
      ];
      expect(
        UpNext.pick(seed: song('Seed'), pool: pool, limit: 2).map((t) => t.title),
        ['River', 'Ember'],
      );
      // With nothing better left they still keep the music going.
      expect(UpNext.pick(seed: song('Seed'), pool: pool).last.title, 'Kite');
    });
  });
}
