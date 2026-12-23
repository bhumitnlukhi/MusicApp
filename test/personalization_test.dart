import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:music_app/data/catalog.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/data/music_repository.dart';
import 'package:music_app/personalization/language_profile.dart';
import 'package:music_app/personalization/location_source.dart';
import 'package:music_app/personalization/personalization_controller.dart';
import 'package:music_app/personalization/regions.dart';
import 'package:music_app/recommendation/controller.dart';
import 'package:music_app/recommendation/engine.dart';
import 'package:music_app/recommendation/models.dart';
import 'package:music_app/state/home_controller.dart';
import 'package:music_app/state/library_controller.dart';
import 'package:music_app/state/player_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/in_memory_taste_store.dart';

Track song(
  String id, {
  String artist = 'Arijit Singh',
  String? title,
  String? language = 'hindi',
}) => Track(
  id: id,
  title: title ?? 'Song $id',
  artist: artist,
  album: 'Album $id',
  albumId: 'al-$id',
  imageUrl: '',
  streamUrl: 'https://example.com/$id.mp3',
  duration: const Duration(minutes: 3),
  artistId: artist,
  language: language,
  year: '2025',
);

/// Distinct artists so the per-artist diversity cap never hides a result.
List<Track> songs(String prefix, int n, {String language = 'hindi'}) => [
  for (var i = 0; i < n; i++)
    song('$prefix$i', artist: '$prefix artist $i', language: language),
];

class _Location implements LocationSource {
  _Location(this.outcome);
  LocationOutcome outcome;
  final prompts = <bool>[];

  @override
  Future<LocationOutcome> coarse({required bool prompt}) async {
    prompts.add(prompt);
    return outcome;
  }
}

const _surat = LocationOutcome(LocationStatus.ok, LocationFix(21.17, 72.83));

class _Repo implements MusicRepository {
  _Repo({
    this.station = const [],
    this.similar = const [],
    this.artistRadio = const [],
    this.trending = const [],
    this.charts = const [],
    this.search = const [],
    this.failFeed = false,
  });

  List<Track> station;
  List<Track> similar;
  List<Track> artistRadio;
  List<Track> trending;
  List<PlaylistSummary> charts;
  List<Track> search;
  bool failFeed;

  final queries = <String>[];
  final stationSeeds = <List<String>>[];
  final stationLanguages = <String?>[];
  final feedRequests = <List<String>>[];

  @override
  Future<List<Track>> searchTracks(String query, {int limit = 20}) async {
    queries.add(query);
    return search.take(limit).toList();
  }

  @override
  Future<List<Track>> stationTracks(
    List<Track> seeds, {
    String? language,
    int limit = 20,
  }) async {
    stationSeeds.add([for (final t in seeds) t.id]);
    stationLanguages.add(language);
    return station.take(limit).toList();
  }

  @override
  Future<List<Track>> similarTracks(Track seed, {int limit = 20}) async =>
      similar.take(limit).toList();

  @override
  Future<List<Track>> artistStation(
    String artistName, {
    String? language,
    int limit = 20,
  }) async => artistRadio.take(limit).toList();

  @override
  Future<HomeFeed> homeFeed(List<String> languages) async {
    feedRequests.add(List.of(languages));
    if (failFeed) throw Exception('offline');
    return HomeFeed(
      languages: languages,
      fetchedAt: DateTime.now(),
      tracks: trending,
      charts: charts,
    );
  }

  @override
  Future<List<Track>> refreshTracks(List<Track> tracks) async => tracks;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Player extends ChangeNotifier implements PlayerController {
  _Player(this._queue, {int index = 0}) : _index = index;

  final List<Track> _queue;
  final int _index;
  final added = <Track>[];

  @override
  List<Track> get queue => [..._queue, ...added];
  @override
  Track? get current => _queue[_index];
  @override
  List<Track> get upNext => [..._queue.skip(_index + 1), ...added];
  @override
  bool get isPlaying => true;
  @override
  LoopMode get loopMode => LoopMode.off;
  @override
  Duration get duration => const Duration(minutes: 3);
  @override
  Stream<Duration> get positionStream => const Stream.empty();
  @override
  Future<void> addToQueue(Track track) async => added.add(track);
  @override
  Future<void> replaceRadioTail(List<Track> tracks) async => added.addAll(tracks);
  @override
  Future<void> appendRadioTail(List<Track> tracks) async => added.addAll(tracks);
  @override
  Future<void> playTracks(List<Track> tracks, {int index = 0}) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

Future<LibraryController> _library([Map<String, Object> prefs = const {}]) {
  SharedPreferences.setMockInitialValues(prefs);
  return LibraryController.load();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('language fusion', () {
    test('a Gujarat listener with an English phone gets Gujarati, Hindi', () {
      final langs = resolveLanguages(
        const LanguageSignals(
          region: ['gujarati'],
          deviceLanguages: ['english'],
          inIndia: true,
        ),
      );
      expect(langs, ['gujarati', 'hindi', 'english']);
    });

    test('Delhi and an India phone default to Hindi', () {
      expect(
        resolveLanguages(
          const LanguageSignals(
            region: ['hindi'],
            deviceLanguages: ['english'],
            inIndia: true,
          ),
        ),
        ['hindi', 'english'],
      );
      expect(
        resolveLanguages(
          const LanguageSignals(deviceLanguages: ['english'], inIndia: true),
        ),
        ['hindi', 'english'],
      );
    });

    test('outside India or with no signal it is English, not Hindi', () {
      expect(
        resolveLanguages(const LanguageSignals(deviceLanguages: ['english'])),
        ['english'],
      );
      expect(resolveLanguages(const LanguageSignals()), ['english']);
    });

    test('languages the catalog does not have are ignored', () {
      expect(
        resolveLanguages(
          const LanguageSignals(
            deviceLanguages: ['spanish'],
            manual: ['klingon'],
          ),
        ),
        ['english'],
      );
    });

    test('a manual choice always wins and region still gets a slot', () {
      final langs = resolveLanguages(
        const LanguageSignals(
          manual: ['tamil'],
          region: ['gujarati'],
          deviceLanguages: ['english'],
          inIndia: true,
        ),
      );
      expect(langs.first, 'tamil');
      expect(langs, contains('gujarati'));
      expect(langs.length, lessThanOrEqualTo(3));
    });

    test('strong history shifts the order, a few plays do not', () {
      const base = LanguageSignals(
        region: ['gujarati'],
        deviceLanguages: ['english'],
        inIndia: true,
      );
      final few = resolveLanguages(
        const LanguageSignals(
          region: ['gujarati'],
          deviceLanguages: ['english'],
          inIndia: true,
          history: {'punjabi': 2},
        ),
      );
      expect(few.first, resolveLanguages(base).first);

      final many = resolveLanguages(
        const LanguageSignals(
          region: ['gujarati'],
          deviceLanguages: ['english'],
          inIndia: true,
          history: {'punjabi': 40, 'hindi': 4},
        ),
      );
      expect(many.first, 'punjabi');
      // The regional language is never pushed out.
      expect(many, contains('gujarati'));
    });
  });

  group('regions', () {
    test('Indian cities map to their regional language', () {
      Region? at(double lat, double lng) => RegionResolver.resolve(lat, lng);
      expect(at(23.03, 72.58)?.name, 'Gujarat'); // Ahmedabad
      expect(at(21.20, 72.84)?.languages.first, 'gujarati'); // Surat
      expect(at(20.37, 72.91)?.name, 'Gujarat'); // Vapi, on the border
      expect(at(19.07, 72.87)?.languages, ['marathi']); // Mumbai
      expect(at(13.08, 80.27)?.languages, ['tamil']); // Chennai
      expect(at(17.38, 78.48)?.languages, ['telugu']); // Hyderabad
      expect(at(30.90, 75.85)?.languages, ['punjabi']); // Ludhiana
      expect(at(25.60, 85.10)?.languages.first, 'bhojpuri'); // Patna
      expect(at(28.61, 77.20)?.languages, ['hindi']); // Delhi
      expect(at(25.33, 83.00)?.languages, ['bhojpuri', 'hindi']); // Varanasi
    });

    test('outside India returns no region instead of guessing', () {
      expect(RegionResolver.resolve(51.50, -0.12), isNull); // London
      expect(RegionResolver.resolve(25.20, 55.27), isNull); // Dubai
      expect(RegionResolver.resolve(40.71, -74.0), isNull); // New York
    });
  });

  group('PersonalizationController', () {
    PersonalizationController make(LocationSource location) =>
        PersonalizationController(
          location: location,
          deviceLocales: () => const [DeviceLocale('en', 'IN')],
          deviceIsInIndia: () => false,
        );

    test(
      'region on: Surat gives Gujarati then Hindi, coordinates not kept',
      () async {
        SharedPreferences.setMockInitialValues({});
        final settings = make(_Location(_surat));
        await settings.start();
        expect(settings.languages, ['hindi', 'english']);

        expect(await settings.setUseRegion(true), LocationStatus.ok);
        expect(settings.region?.name, 'Gujarat');
        expect(settings.languages.take(2), ['gujarati', 'hindi']);

        final prefs = await SharedPreferences.getInstance();
        final stored = prefs
            .getKeys()
            .map((k) => '$k=${prefs.get(k)}')
            .join(' ');
        expect(stored, isNot(contains('21.17')));
        expect(stored, isNot(contains('72.83')));
        expect(stored, contains('Gujarat'));
      },
    );

    test(
      'denied permission leaves region off and languages unchanged',
      () async {
        SharedPreferences.setMockInitialValues({});
        final settings = make(
          _Location(const LocationOutcome(LocationStatus.denied)),
        );
        await settings.start();
        final before = settings.languages;
        expect(await settings.setUseRegion(true), LocationStatus.denied);
        expect(settings.useRegion, isFalse);
        expect(settings.languages, before);
      },
    );

    test(
      'the saved region survives a restart and turning it off clears it',
      () async {
        SharedPreferences.setMockInitialValues({});
        final first = make(_Location(_surat));
        await first.start();
        await first.setUseRegion(true);

        final second = make(_Location(_surat));
        await second.start();
        expect(second.useRegion, isTrue);
        expect(second.region?.name, 'Gujarat');

        await second.setUseRegion(false);
        expect(second.region, isNull);
        final third = make(_Location(_surat));
        await third.start();
        expect(third.region, isNull);
        expect(third.useRegion, isFalse);
      },
    );

    test('startup never prompts for permission', () async {
      SharedPreferences.setMockInitialValues({'pers_use_region': true});
      final location = _Location(_surat);
      final settings = make(location);
      await settings.start();
      await Future<void>.delayed(Duration.zero);
      expect(settings.useRegion, isTrue);
      expect(location.prompts, isNotEmpty);
      expect(location.prompts, everyElement(isFalse));
    });

    test(
      'the region offer shows once, only in India, until answered',
      () async {
        SharedPreferences.setMockInitialValues({});
        final india = make(_Location(_surat));
        await india.start();
        expect(india.shouldOfferRegion, isTrue);

        await india.dismissRegionPrompt();
        expect(india.shouldOfferRegion, isFalse);
        final again = make(_Location(_surat));
        await again.start();
        expect(
          again.shouldOfferRegion,
          isFalse,
          reason: 'answer is remembered',
        );

        SharedPreferences.setMockInitialValues({});
        final abroad = PersonalizationController(
          location: _Location(_surat),
          deviceLocales: () => const [DeviceLocale('en', 'US')],
          deviceIsInIndia: () => false,
        );
        await abroad.start();
        expect(abroad.shouldOfferRegion, isFalse);
      },
    );

    test(
      'allowing the region ends the offer; refusing leaves it off',
      () async {
        SharedPreferences.setMockInitialValues({});
        final ok = make(_Location(_surat));
        await ok.start();
        await ok.setUseRegion(true);
        expect(ok.shouldOfferRegion, isFalse);

        SharedPreferences.setMockInitialValues({});
        final no = make(
          _Location(const LocationOutcome(LocationStatus.denied)),
        );
        await no.start();
        await no.setUseRegion(true);
        expect(no.useRegion, isFalse);
      },
    );

    test('manual picks are capped at three and persisted', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = make(_Location(_surat));
      await settings.start();
      await settings.setManualLanguages(['tamil', 'telugu', 'kannada', 'urdu']);
      expect(settings.manualLanguages, ['tamil', 'telugu', 'kannada']);
      expect(settings.languages.first, 'tamil');
    });

    test('listening history feeds the languages', () async {
      SharedPreferences.setMockInitialValues({});
      final settings = make(_Location(_surat));
      await settings.start();
      settings.history = () => const {'punjabi': 30};
      expect(settings.languages.first, 'punjabi');
    });
  });

  group('radio candidates', () {
    test('queue comes from the catalog radio, not text search', () async {
      final library = await _library();
      final station = songs('st', 12);
      final repo = _Repo(station: station, similar: songs('sim', 6));
      final engine = RecommendationEngine(repository: repo, library: library)
        ..languages = (() => const ['hindi'])
        ..ingest(const []);

      final seed = song('seed', title: 'Tum Hi Ho');
      final ranked = await engine.recommend(seed: seed, radio: true, limit: 10);

      expect(repo.queries, isEmpty, reason: 'text search is only a fallback');
      expect(repo.stationSeeds.single, ['seed']);
      expect(repo.stationLanguages.single, 'hindi');
      final ids = ranked.map((r) => r.track.id).toList();
      expect(ids, isNotEmpty);
      expect(
        ids.every((id) => id.startsWith('st') || id.startsWith('sim')),
        isTrue,
      );
      // The catalog's own order is kept: its top pick leads the queue.
      expect(ids.first, 'st0');
    });

    test('other versions of the same song are not the radio queue', () async {
      final library = await _library();
      final repo = _Repo(
        station: [
          song('c1', title: 'Hanuman Chalisa', artist: 'Anup Jalota'),
          song(
            'c2',
            title: 'Hanuman Chalisa (Lofi)',
            artist: 'Rasraj Ji Maharaj',
          ),
          song(
            'c3',
            title: 'Hanuman Chalisa (From "Hanuman")',
            artist: 'Anup Jalota, Sanjeev-Ajay',
          ),
          song('c4', title: 'Hanumanchalisa', artist: 'Shankar Mahadevan'),
        ],
        similar: [song('ashtak', title: 'Hanuman Ashtak', artist: 'Hariharan')],
        artistRadio: [
          song('ram', title: 'Ram Siya Ram', artist: 'Sachet Tandon'),
        ],
        search: [
          song('baan', title: 'Bajrang Baan', artist: 'Anuradha Paudwal'),
          song(
            'achyutam',
            title: 'Achyutam Keshavam',
            artist: 'Anuradha Paudwal',
          ),
        ],
      );
      final engine = RecommendationEngine(repository: repo, library: library)
        ..ingest(const []);
      final ranked = await engine.recommend(
        seed: song('seed', title: 'Hanuman Chalisa', artist: 'Sachet Tandon'),
        radio: true,
        limit: 8,
      );
      final ids = ranked.map((r) => r.track.id).toList();
      expect(ids, isNot(contains('c1')));
      expect(ids, isNot(contains('c2')));
      expect(ids, isNot(contains('c3')));
      expect(ids, isNot(contains('c4')));
      expect(ids, containsAll(['ashtak', 'ram', 'baan']));
      expect(ids.indexOf('ram'), lessThan(3));
      expect(repo.queries, contains('hanuman bhajan'));
    });

    test('a bhajan from history does not enter a romantic queue', () async {
      final library = await _library();
      library.addRecent(
        song('hist', title: 'Hanuman Chalisa', artist: 'Anup Jalota'),
      );
      final repo = _Repo(
        station: [
          song('love', title: 'Raabta', artist: 'Arijit Singh'),
          song('bhj', title: 'Shiv Bhajan', artist: 'Anup Jalota'),
        ],
        similar: [song('sim', title: 'Tum Se Hi', artist: 'Mohit Chauhan')],
        search: [
          song('searched', title: 'Om Jai Shiv Omkara Bhajan'),
          song('ok', title: 'Phir Mohabbat'),
        ],
      );
      final engine = RecommendationEngine(repository: repo, library: library)
        ..languages = (() => const ['hindi'])
        ..ingest([
          RecEvent(
            id: 'q',
            type: RecEventType.searchPerformed,
            at: DateTime.now(),
            sessionId: 's',
            query: 'hanuman bhajan',
          ),
        ]);
      final ranked = await engine.recommend(
        seed: song('seed', title: 'Tum Hi Ho', artist: 'Arijit Singh'),
        radio: true,
        limit: 8,
      );
      final ids = ranked.map((r) => r.track.id).toList();
      expect(repo.stationSeeds.single, ['seed']);
      expect(ids, isNot(contains('hist')));
      expect(ids, isNot(contains('bhj')));
      expect(ids, isNot(contains('searched')));
      expect(repo.queries.any((q) => q.contains('bhajan')), isFalse);
      expect(ids, containsAll(['love', 'sim']));
    });

    test('listening history songs are never queued as next', () async {
      final library = await _library();
      final heard = song('heard', title: 'Kesariya', artist: 'Arijit Singh');
      final cover = song(
        'cover',
        title: 'Kesariya (Lofi)',
        artist: 'Someone Else',
      );
      library.addRecent(heard);
      final repo = _Repo(
        station: [
          heard,
          cover,
          song('fresh', title: 'Raabta', artist: 'Arijit Singh'),
          ...songs('st', 6),
        ],
        similar: [song('sim', title: 'Tum Se Hi')],
      );
      final engine = RecommendationEngine(repository: repo, library: library)
        ..languages = (() => const ['hindi'])
        ..ingest(const []);
      final ranked = await engine.recommend(
        seed: song('seed', title: 'Tum Hi Ho'),
        radio: true,
        limit: 8,
      );
      final ids = ranked.map((r) => r.track.id).toList();
      expect(repo.stationSeeds.single, ['seed']);
      expect(ids, isNot(contains('heard')));
      expect(ids, isNot(contains('cover')));
      expect(ids, contains('fresh'));
    });

    test('the seed itself and its alternate version are not queued', () async {
      final library = await _library();
      final repo = _Repo(
        station: [
          song('seed', title: 'Tum Hi Ho'),
          song('alt', title: 'Tum Hi Ho (From "Aashiqui 2")'),
          // Same song, credits listed in another order.
          song(
            'reordered',
            title: 'Tum Hi Ho',
            artist: 'Arijit Singh, Mithoon',
          ),
          ...songs('ok', 6),
        ],
      );
      final engine = RecommendationEngine(repository: repo, library: library)
        ..ingest(const []);
      final ranked = await engine.recommend(
        seed: song('seed', title: 'Tum Hi Ho', artist: 'Mithoon, Arijit Singh'),
        radio: true,
        limit: 8,
      );
      final ids = ranked.map((r) => r.track.id);
      expect(ids, isNot(contains('seed')));
      expect(ids, isNot(contains('alt')));
      expect(ids, isNot(contains('reordered')));
    });

    test('songs in an unused language fall behind', () async {
      final library = await _library();
      final repo = _Repo(
        station: [
          ...songs('te', 3, language: 'telugu'),
          ...songs('hi', 8),
        ],
      );
      final engine = RecommendationEngine(repository: repo, library: library)
        ..languages = (() => const ['hindi'])
        ..ingest(const []);
      final ranked = await engine.recommend(
        seed: song('seed'),
        radio: true,
        limit: 8,
      );
      final langs = ranked.map((r) => r.track.language).toList();
      expect(langs.take(6).every((l) => l == 'hindi'), isTrue);
    });

    test('a song skipped early is not suggested again', () async {
      final library = await _library();
      final repo = _Repo(station: songs('st', 10));
      final engine = RecommendationEngine(repository: repo, library: library)
        ..ingest([
          RecEvent(
            id: '1',
            type: RecEventType.trackSkipped,
            at: DateTime.now().subtract(const Duration(days: 2)),
            sessionId: 's',
            trackId: 'st0',
            artist: 'st artist 0',
            positionMs: 3000,
            durationMs: 180000,
          ),
        ]);
      final ranked = await engine.recommend(
        seed: song('seed'),
        radio: true,
        limit: 8,
      );
      expect(ranked.map((r) => r.track.id), isNot(contains('st0')));
      expect(ranked, isNotEmpty);
    });

    test(
      'For You seeds each language station with songs played in it',
      () async {
        final guj = song('g1', artist: 'Aditya Gadhvi', language: 'gujarati');
        final library = await _library();
        library.addRecent(guj);
        final repo = _Repo(station: songs('gs', 10, language: 'gujarati'));
        final engine = RecommendationEngine(repository: repo, library: library)
          ..languages = (() => const ['gujarati', 'hindi'])
          ..ingest(const []);

        final ranked = await engine.recommend(limit: 10);

        expect(repo.stationLanguages, contains('gujarati'));
        expect(repo.stationSeeds.first, ['g1']);
        expect(ranked, isNotEmpty);
      },
    );

    test(
      'with no catalog radio it falls back to language-pure search',
      () async {
        final library = await _library();
        final repo = _Repo(search: songs('q', 10, language: 'gujarati'));
        final engine = RecommendationEngine(repository: repo, library: library)
          ..languages = (() => const ['gujarati', 'hindi'])
          ..ingest(const []);
        final ranked = await engine.recommend(limit: 8);
        expect(repo.queries, contains('latest gujarati songs'));
        expect(repo.queries.any((q) => q.contains('hindi')), isTrue);
        expect(ranked, isNotEmpty);
      },
    );

    test('autoplay fills the queue with related songs only', () async {
      final seed = song('seed', title: 'Tum Hi Ho');
      final library = await _library();
      final repo = _Repo(station: songs('st', 12), similar: songs('sim', 6));
      final player = _Player([seed]);
      final controller = RecommendationController(
        repository: repo,
        library: library,
        player: player,
        store: memoryTasteStore(),
      );
      await controller.start();
      // Autoplay runs in the background after start.
      await Future<void>.delayed(const Duration(milliseconds: 100));

      expect(player.added, isNotEmpty);
      expect(player.added.length, lessThanOrEqualTo(12));
      expect(
        player.added.every(
          (t) => t.id.startsWith('st') || t.id.startsWith('sim'),
        ),
        isTrue,
      );
      expect(player.added.map((t) => t.id), isNot(contains('seed')));
      expect(repo.queries, isEmpty);
      controller.dispose();
    });
  });

  group('home', () {
    Future<
      ({
        HomeController home,
        _Repo repo,
        PersonalizationController settings,
        RecommendationController rec,
        LibraryController library,
      })
    >
    build({
      required _Repo repo,
      Map<String, Object> prefs = const {},
      List<Track> recent = const [],
      List<DeviceLocale> locales = const [DeviceLocale('en', 'IN')],
    }) async {
      final library = await _library(prefs);
      for (final t in recent.reversed) {
        library.addRecent(t);
      }
      final settings = PersonalizationController(
        location: _Location(_surat),
        deviceLocales: () => locales,
        deviceIsInIndia: () => false,
      );
      final rec = RecommendationController(
        repository: repo,
        library: library,
        player: _Player([song('x')]),
        languageSettings: settings,
        store: memoryTasteStore(),
      );
      final home = HomeController(
        repository: repo,
        library: library,
        recommendation: rec,
        personalization: settings,
      );
      return (
        home: home,
        repo: repo,
        settings: settings,
        rec: rec,
        library: library,
      );
    }

    test('every open asks the catalog for the listener\'s languages', () async {
      final repo = _Repo(
        trending: [
          ...songs('en', 3, language: 'english'),
          ...songs('hi', 3),
        ],
        charts: const [
          PlaylistSummary(id: 'e', title: 'English Top 50', imageUrl: ''),
          PlaylistSummary(id: 'h', title: 'Hindi: Superhits', imageUrl: ''),
        ],
        station: songs('st', 10),
      );
      final b = await build(repo: repo);
      await b.home.start();

      expect(repo.feedRequests, isNotEmpty);
      expect(repo.feedRequests.last, ['hindi', 'english']);
      expect(b.home.languages, ['hindi', 'english']);
      // Hindi first, because that is the listener's first language.
      expect(b.home.trending.first.language, 'hindi');
      expect(b.home.charts.first.id, 'h');
      expect(b.home.mixes.first.language, 'hindi');
      expect(b.home.hero.queries.first, 'hindi chill songs');
      b.rec.dispose();
      b.home.dispose();
    });

    test('a saved feed is shown even when the network is down', () async {
      final cached = HomeFeed(
        languages: const ['hindi'],
        fetchedAt: DateTime(2026),
        tracks: songs('c', 4),
      );
      final b = await build(
        repo: _Repo(failFeed: true),
        prefs: {'home_feed_v1': jsonEncode(cached.toJson())},
      );
      await b.home.start();
      expect(b.home.feed?.tracks.length, 4);
      b.rec.dispose();
      b.home.dispose();
    });

    test('past searches and plays become their own rows', () async {
      final repo = _Repo(
        search: songs('s', 8),
        similar: songs('sim', 8),
        station: songs('st', 10),
      );
      final b = await build(
        repo: repo,
        recent: [song('p1', title: 'Kesariya')],
      );
      await b.rec.start();
      b.rec.recordSearch('arijit singh');
      await b.home.start();

      expect(b.home.becausePlayed?.title, 'Because you played Kesariya');
      expect(b.home.becauseSearched?.title, contains('arijit singh'));
      expect(repo.queries, contains('arijit singh'));
      expect(b.home.becauseSearched!.tracks.length, greaterThanOrEqualTo(4));
      b.rec.dispose();
      b.home.dispose();
    });

    test('with personalization off, history rows disappear', () async {
      final repo = _Repo(search: songs('s', 8), station: songs('st', 10));
      final b = await build(repo: repo, recent: [song('p1')]);
      await b.rec.start();
      b.rec.recordSearch('arijit singh');
      await b.rec.setPersonalization(false);
      await b.home.start();
      expect(b.home.becausePlayed, isNull);
      expect(b.home.becauseSearched, isNull);
      b.rec.dispose();
      b.home.dispose();
    });

    test('changing languages rebuilds the home content', () async {
      final repo = _Repo(station: songs('st', 10));
      final b = await build(repo: repo);
      await b.home.start();
      final before = repo.feedRequests.length;

      await b.settings.setManualLanguages(['tamil']);
      await Future<void>.delayed(const Duration(milliseconds: 700));

      expect(repo.feedRequests.length, greaterThan(before));
      expect(repo.feedRequests.last.first, 'tamil');
      expect(b.home.languages.first, 'tamil');
      expect(
        b.home.filters['New Releases']!.queries.first,
        'latest tamil songs',
      );
      b.rec.dispose();
      b.home.dispose();
    });
  });

  group('localized catalog', () {
    test('mixes follow the primary language and filter other languages', () {
      final mixes = LocalCatalog.madeForYou(['gujarati', 'hindi']);
      expect(mixes.map((m) => m.title), contains('Romance'));
      final romance = mixes.firstWhere((m) => m.title == 'Romance');
      expect(romance.queries.first, 'gujarati romantic songs');
      expect(romance.language, 'gujarati');
      expect(
        LocalCatalog.hero(['punjabi']).queries.first,
        'punjabi chill songs',
      );
    });

    test('a language-tagged mix drops songs in other languages', () async {
      final repo = _Repo(
        search: [
          ...songs('gu', 6, language: 'gujarati'),
          ...songs('hi', 4),
        ],
      );
      final tracks = await repo.mixTracks(
        const Mix(
          id: 'm',
          title: 'M',
          queries: ['gujarati romantic songs'],
          language: 'gujarati',
        ),
      );
      expect(tracks.every((t) => t.language == 'gujarati'), isTrue);
      expect(tracks, hasLength(6));
    });
  });
}
