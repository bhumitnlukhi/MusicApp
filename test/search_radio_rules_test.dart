import 'dart:async';
import 'dart:convert';

import 'package:dart_des/dart_des.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:music_app/data/cloud_media_repository.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/data/music_repository.dart';
import 'package:music_app/recommendation/controller.dart';
import 'package:music_app/recommendation/engine.dart';
import 'package:music_app/recommendation/queue_session.dart';
import 'package:music_app/recommendation/similarity.dart';
import 'package:music_app/recommendation/up_next.dart';
import 'package:music_app/search/canonical_ranker.dart';
import 'package:music_app/search/query_intent.dart';
import 'package:music_app/state/library_controller.dart';
import 'package:music_app/state/player_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/in_memory_taste_store.dart';

/// A different word for every id. Numbers would make "a1" and "a11" look like
/// one spelling.
String _title(String id) =>
    id.codeUnits.map((c) => 'ba be bi bo bu da de di do du'.split(' ')[c % 10]
        + String.fromCharCode(97 + c % 26)).join();

Track _song(
  String id, {
  String? title,
  String? artist,
  String? artistId,
  String album = '',
  String language = 'hindi',
  int plays = 100000,
}) => Track(
  id: id,
  title: title ?? _title(id),
  artist: artist ?? 'Singer $id',
  artistId: artistId,
  album: album,
  albumId: 'al-$id',
  imageUrl: '',
  streamUrl: 'https://example.com/$id.mp3',
  duration: const Duration(minutes: 3),
  language: language,
  playCount: plays,
);

class _Repo implements MusicRepository {
  _Repo({
    this.stations = const {},
    this.similar = const [],
    this.artistRadio = const [],
  });

  /// Station songs by the id of the song that seeded it.
  final Map<String, List<Track>> stations;
  final List<Track> similar;
  final List<Track> artistRadio;
  final stationSeeds = <String>[];

  @override
  Future<List<Track>> stationTracks(
    List<Track> seeds, {
    String? language,
    int limit = 20,
  }) async {
    stationSeeds.add(seeds.first.id);
    return stations[seeds.first.id] ?? const [];
  }

  @override
  Future<List<Track>> similarTracks(Track seed, {int limit = 20}) async =>
      similar;

  @override
  Future<List<Track>> artistStation(
    String artistName, {
    String? language,
    int limit = 20,
  }) async => artistRadio;

  @override
  Future<List<Track>> searchTracks(String query, {int limit = 20}) async =>
      const [];

  @override
  Future<List<Track>> refreshTracks(List<Track> tracks) async => tracks;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Player extends ChangeNotifier implements PlayerController {
  final _queue = <Track>[];
  var _index = 0;
  QueueSession? _session;

  @override
  Track? get current => _queue.isEmpty ? null : _queue[_index];

  @override
  List<Track> get queue => _queue;

  @override
  List<Track> get upNext =>
      _queue.isEmpty ? const [] : _queue.sublist(_index + 1);

  @override
  QueueSession? get session => _session;

  @override
  bool get isPlaying => false;

  @override
  LoopMode get loopMode => LoopMode.off;

  @override
  Duration get duration => Duration.zero;

  @override
  Stream<Duration> get positionStream => const Stream.empty();

  @override
  Future<void> playTracks(List<Track> tracks, {int index = 0}) async {
    _queue
      ..clear()
      ..addAll(tracks);
    _index = index;
    _session = QueueSession(anchor: tracks[index]);
    notifyListeners();
  }

  @override
  void markRadioSession() => _session?.radioMode = true;

  @override
  Future<void> replaceRadioTail(List<Track> next) async {
    _session?.replaceRadioTail(next);
    _queue
      ..removeRange(_index + 1, _queue.length)
      ..addAll(next);
  }

  @override
  void jumpTo(int index) {
    _index = index;
    _session?.syncUpcoming({for (final t in upNext) t.id});
    notifyListeners();
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

/// Answers catalog calls from [reply] and records them.
CloudMediaRepository _cloud(
  Map<String, dynamic> Function(Map<String, dynamic> query) reply,
) {
  final dio = Dio()
    ..interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) => handler.resolve(
          Response(
            requestOptions: options,
            statusCode: 200,
            data: jsonEncode(reply(options.queryParameters)),
          ),
        ),
      ),
    );
  return CloudMediaRepository(dio: dio);
}

Map<String, dynamic> _raw(String id, String title, {int plays = 1000}) => {
  'id': id,
  'song': title,
  'primary_artists': 'Singer $id',
  'language': 'hindi',
  'play_count': '$plays',
  'duration': '200',
  'encrypted_media_url': base64Encode(
    DES(
      key: '38346591'.codeUnits,
      mode: DESMode.ECB,
      paddingType: DESPaddingType.PKCS7,
    ).encrypt(utf8.encode('https://example.com/$id.mp4')),
  ),
};

Future<LibraryController> _library() async {
  SharedPreferences.setMockInitialValues({});
  return LibraryController.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('an artist station of somebody else with the same name', () {
    final seed = _song('seed', artist: 'Kaka', artistId: 'punjabi-kaka');
    final station = [
      for (var i = 0; i < 16; i++) _song('st$i', artist: 'Station artist $i'),
    ];

    Future<Set<String>> radio(List<Track> artistRadio) async {
      final engine = RecommendationEngine(
        repository: _Repo(
          stations: {'seed': station},
          artistRadio: artistRadio,
        ),
        library: await _library(),
      )..ingest(const []);
      final ranked = await engine.recommend(
        seed: seed,
        radio: true,
        limit: 40,
      );
      return {for (final r in ranked) r.track.id};
    }

    test('is left out when the catalog id differs', () async {
      final ids = await radio([
        _song('other1', artist: 'Kaka', artistId: 'old-hindi-kaka'),
        _song('other2', artist: 'Rafi'),
      ]);
      expect(ids, contains('st0'));
      expect(ids, isNot(contains('other1')));
      expect(ids, isNot(contains('other2')));
    });

    test('is kept when the id is the same', () async {
      final ids = await radio([
        _song('own', artist: 'Kaka', artistId: 'punjabi-kaka'),
      ]);
      expect(ids, contains('own'));
    });

    test('is left out when it sings in another language', () async {
      final ids = await radio([
        _song('a', artist: 'Mohammed Rafi', language: 'english'),
        _song('b', artist: 'Lata Mangeshkar', language: 'english'),
      ]);
      expect(ids, isNot(contains('a')));
    });
  });

  group('radio', () {
    test('a station song leads a "similar" song', () async {
      final engine = RecommendationEngine(
        repository: _Repo(
          stations: {
            'seed': [for (var i = 0; i < 14; i++) _song('st$i')],
          },
          similar: [_song('sim', artist: 'Singer seed')],
        ),
        library: await _library(),
      )..ingest(const []);
      final ranked = await engine.recommend(
        seed: _song('seed'),
        radio: true,
        limit: 20,
      );
      expect(ranked.last.track.id, 'sim');
    });

    test('a chant without a form word is devotional', () {
      expect(textKind('Om Jai Jagdish Hare'), SongKind.devotional);
      expect(textKind('Hare Krishna Hare Rama'), SongKind.devotional);
      expect(textKind('Jai Ho'), SongKind.unknown);
      expect(textKind('Ram Chahe Leela'), SongKind.unknown);
    });

    test('a devotional queue takes no film song from the singer', () async {
      final engine = RecommendationEngine(
        repository: _Repo(
          stations: {
            'seed': [
              for (var i = 0; i < 14; i++)
                _song('st$i', title: 'Shiv Bhajan $i'),
            ],
          },
          similar: [_song('film', title: 'Masakali', artist: 'Singer seed')],
          artistRadio: [_song('pop', title: 'Nai Jaana', artist: 'Singer seed')],
        ),
        library: await _library(),
      )..ingest(const []);
      final ranked = await engine.recommend(
        seed: _song('seed', title: 'Hanuman Chalisa'),
        radio: true,
        limit: 20,
      );
      final ids = ranked.map((r) => r.track.id);
      expect(ids, isNot(contains('film')));
      expect(ids, isNot(contains('pop')));
    });

    test('one singer behind different composers does not fill the queue', () {
      final pool = [
        for (var i = 0; i < 8; i++)
          _song('a$i', artist: 'Composer $i, Arijit'),
        for (var i = 0; i < 12; i++) _song('b$i'),
      ];
      final next = UpNext.pick(seed: _song('seed'), pool: pool, limit: 12);
      expect(next, hasLength(12));
      expect(next.where((t) => t.artist.contains('Arijit')), hasLength(5));
    });

    test('with nobody else to play, the same singer still fills it', () {
      final pool = [
        for (var i = 0; i < 12; i++)
          _song('a$i', artist: 'Composer $i, Arijit'),
      ];
      expect(
        UpNext.pick(seed: _song('seed'), pool: pool, limit: 10),
        hasLength(10),
      );
    });

    test('a refill comes from the first song, not the current one', () async {
      final library = await _library();
      final player = _Player();
      final repo = _Repo(
        stations: {
          'first': [for (var i = 0; i < 30; i++) _song('home$i')],
        },
      );
      final rec = RecommendationController(
        repository: repo,
        library: library,
        player: player,
        store: memoryTasteStore(),
      );
      addTearDown(rec.dispose);
      await rec.start();
      final first = _song('first');
      library.addRecent(first);
      await rec.playFromSearch(first);
      expect(player.upNext, hasLength(12));

      repo.stationSeeds.clear();
      rec.engine.clearCache();
      for (final t in player.queue.take(9)) {
        library.addRecent(t);
      }
      player.jumpTo(8);
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(repo.stationSeeds, ['first']);
      expect(player.upNext, hasLength(12));
      expect(player.upNext.every((t) => t.id.startsWith('home')), isTrue);
    });
  });

  group('era searches', () {
    test('are told apart from song titles', () {
      String? era(String q) => QueryIntent.classify(q).era;
      expect(era('90s hindi songs'), '1990s');
      expect(era("90's songs"), '1990s');
      expect(era('90 ke gaane'), '1990s');
      expect(era('2000s hindi songs'), '2000s');
      expect(era('purane gaane'), 'old');
      expect(era('old is gold'), 'old');
      expect(era('old town road'), isNull);
      expect(era('old'), isNull);
      expect(era('summer of 69'), isNull);
    });

    test('are answered from the catalog playlist of that era', () async {
      final calls = <String>[];
      final repo = _cloud((q) {
        calls.add('${q['__call']} ${q['q'] ?? q['listid'] ?? ''}');
        if (q['__call'] == 'search.getPlaylistResults') {
          return {
            'results': [
              {
                'id': 'remix',
                'title': '90s Remix Hindi',
                'more_info': {'song_count': '200'},
              },
              {
                'id': 'era',
                'title': 'Hindi 1990s',
                'more_info': {'song_count': '100'},
              },
            ],
          };
        }
        return {
          'id': 'era',
          'title': 'Hindi 1990s',
          'list': [for (var i = 0; i < 6; i++) _raw('$i', 'Nasha $i')],
        };
      });
      final songs = await repo.searchTracks('90s hindi songs');
      expect(songs, hasLength(6));
      expect(calls, [
        'search.getPlaylistResults 1990s hindi',
        'playlist.getDetails era',
      ]);
    });

    test('fall back to song search when no playlist fits', () async {
      final repo = _cloud(
        (q) => q['__call'] == 'search.getResults'
            ? {
                'results': [for (var i = 0; i < 6; i++) _raw('$i', 'Old $i')],
              }
            : {'results': <Object>[]},
      );
      expect(await repo.searchTracks('old hindi songs'), isNotEmpty);
    });
  });

  group('search ranking', () {
    test('"lofi" finds the song released as "Lo-Fi"', () {
      final ranked = CanonicalRanker.rankAndCollapse([
        _song(
          'mix',
          title: 'Pachtaoge-Tum Hi Ho Lofi Mix(Remix By Dj X)',
          plays: 114000,
        ),
        _song('lofi', title: 'Tum Hi Ho (Lo-Fi)', plays: 22000),
      ], 'tum hi ho lofi');
      expect(ranked.first.id, 'lofi');
    });

    test('a near copy of a long line beats songs sharing a few words', () {
      final ranked = CanonicalRanker.rankAndCollapse([
        _song('loose', title: 'Tu Hai Meri', plays: 15000000),
        _song('line', title: 'Tu Aati Hai Seene Me', plays: 25000),
      ], 'tu aata hai seene mein');
      expect(ranked.first.id, 'line');
    });

    test('a repeated phrase also searches the phrase once', () async {
      final asked = <String>[];
      final repo = _cloud((q) {
        if (q['__call'] != 'search.getResults') return {};
        asked.add('${q['q']}');
        return {
          'results': q['q'] == 'kaise hua'
              ? [_raw('real', 'Kaise Hua', plays: 9000000)]
              : [for (var i = 0; i < 6; i++) _raw('$i', 'Hua Kaise $i')],
        };
      });
      final songs = await repo.searchTracks('kaise hua kaise hua');
      expect(asked, contains('kaise hua'));
      expect(songs.first.id, 'real');
    });
  });
}
