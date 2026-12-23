// ignore_for_file: avoid_print

import 'dart:convert';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/cloud_media_repository.dart';
import 'package:music_app/data/lyrics_repository.dart';
import 'package:music_app/search/lyric_resolver.dart';

void main() {
  const live = bool.fromEnvironment('MELOFY_LIVE_PROBE');
  if (!live) {
    test('Phase 0 live catalog probe is opt-in', () {}, skip: 'Set MELOFY_LIVE_PROBE=true to hit the live catalog');
    return;
  }

  late CloudMediaRepository cloudRepo;
  late LyricsRepository lyricsRepo;
  late Dio rawDio;

  setUp(() {
    cloudRepo = CloudMediaRepository();
    lyricsRepo = LyricsRepository();
    final baseUrl = utf8.decode(
      base64Decode('aHR0cHM6Ly93d3cuamlvc2Fhdm4uY29tL2FwaS5waHA='),
    );
    rawDio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        queryParameters: {
          '_format': 'json',
          '_marker': '0',
          'ctx': 'wap6dot0',
        },
        responseType: ResponseType.plain,
      ),
    );
  });

  test('Phase 0 Baseline Probe - Page index p=0 vs p=1', () async {
    print('\n========================================');
    print('PROBE 1: Search page index p=0 vs p=1');
    print('========================================');

    for (final q in ['Kesariya', 'Tum Hi Ho', 'Pasoori']) {
      final res0 = await rawDio.get<dynamic>(
        '',
        queryParameters: {
          '__call': 'search.getResults',
          'q': q,
          'p': 0,
          'n': 10,
          'sort': 'popularity',
        },
      );
      final res1 = await rawDio.get<dynamic>(
        '',
        queryParameters: {
          '__call': 'search.getResults',
          'q': q,
          'p': 1,
          'n': 10,
          'sort': 'popularity',
        },
      );

      final data0 = jsonDecode(res0.data as String) as Map<String, dynamic>;
      final data1 = jsonDecode(res1.data as String) as Map<String, dynamic>;

      final list0 = (data0['results'] as List?) ?? [];
      final list1 = (data1['results'] as List?) ?? [];

      print('Query "$q":');
      print('  p=0 count: ${list0.length}');
      print('  p=1 count: ${list1.length}');
      if (list0.isNotEmpty && list1.isNotEmpty) {
        final title0 = (list0.first as Map)['song'] ?? (list0.first as Map)['title'];
        final title1 = (list1.first as Map)['song'] ?? (list1.first as Map)['title'];
        print('  p=0 first: $title0 (id: ${(list0.first as Map)['id']})');
        print('  p=1 first: $title1 (id: ${(list1.first as Map)['id']})');
      }
    }
  });

  test('Phase 0 Baseline Probe - Autocomplete endpoint shape', () async {
    print('\n========================================');
    print('PROBE 2: Autocomplete endpoint check');
    print('========================================');

    try {
      final res = await rawDio.get<dynamic>(
        '',
        queryParameters: {
          '__call': 'autocomplete.get',
          'query': 'Kesariya',
        },
      );
      final decoded = jsonDecode(res.data as String);
      print('autocomplete.get response keys/type:');
      if (decoded is Map<String, dynamic>) {
        print('Keys: ${decoded.keys.toList()}');
        for (final k in decoded.keys) {
          if (decoded[k] is List) {
            print('  Key "$k" list length: ${(decoded[k] as List).length}');
            if ((decoded[k] as List).isNotEmpty) {
              print('    Sample element: ${(decoded[k] as List).first}');
            }
          } else if (decoded[k] is Map) {
            print('  Key "$k" map keys: ${(decoded[k] as Map).keys.toList()}');
          }
        }
      } else {
        print('Raw response: ${res.data.toString().substring(0, 200)}');
      }
    } catch (e) {
      print('autocomplete.get failed: $e');
    }
  });

  test('Phase 0 Baseline Probe - Metadata Field Name Verification', () async {
    print('\n========================================');
    print('PROBE 3: Metadata Field Names Verification');
    print('========================================');

    final tracks = await cloudRepo.searchTracks('Kesariya', limit: 5);
    expect(tracks.isNotEmpty, isTrue);
    final topTrack = tracks.first;
    print('Top Track: ${topTrack.title} by ${topTrack.artist}');
    print('  ID: ${topTrack.id}');
    print('  Play Count: ${topTrack.playCount}');
    print('  Language: ${topTrack.language}');
    print('  Year: ${topTrack.year}');
    print('  Duration: ${topTrack.duration.inSeconds}s');
    print('  Album: ${topTrack.album} (id: ${topTrack.albumId})');

    expect(topTrack.playCount, isNotNull);
    expect(topTrack.language, isNotNull);
  });

  test('Phase 0 Baseline Probe - Reco & Station Pool Reliability', () async {
    print('\n========================================');
    print('PROBE 4: Reco & Station Pool Reliability');
    print('========================================');

    final sampleTracks = await cloudRepo.searchTracks('Kesariya', limit: 5);
    sampleTracks.addAll(await cloudRepo.searchTracks('Pasoori', limit: 5));

    int emptyRecoCount = 0;
    int totalTested = 0;

    for (final seed in sampleTracks) {
      totalTested++;
      final recos = await cloudRepo.similarTracks(seed);
      final stations = await cloudRepo.stationTracks([seed]);

      if (recos.isEmpty) emptyRecoCount++;
      print('Seed: "${seed.title}" (id: ${seed.id})');
      print('  Reco count: ${recos.length}');
      print('  Station count: ${stations.length}');
    }

    print('\nSummary: reco.getreco empty rate: $emptyRecoCount / $totalTested (${(emptyRecoCount / totalTested * 100).toStringAsFixed(1)}%)');
  });

  test('Phase 0 Baseline Probe - 30 Fixtures Assessment', () async {
    print('\n========================================');
    print('PROBE 5: 30 Query Fixtures Baseline Assessment');
    print('========================================');

    final fixtures = [
      // Titles (10)
      {'query': 'Kesariya', 'type': 'title'},
      {'query': 'Tum Hi Ho', 'type': 'title'},
      {'query': 'Pasoori', 'type': 'title'},
      {'query': 'Shape of You', 'type': 'title'},
      {'query': 'Chaleya', 'type': 'title'},
      {'query': 'Apna Bana Le', 'type': 'title'},
      {'query': 'Tere Vaaste', 'type': 'title'},
      {'query': 'Deva Deva', 'type': 'title'},
      {'query': 'Heeriye', 'type': 'title'},
      {'query': 'Satranga', 'type': 'title'},

      // Lyrics (10)
      {'query': 'tum hi ho bandhu', 'type': 'lyric'},
      {'query': 'dil ko karaar aaya', 'type': 'lyric'},
      {'query': 'tere bin ab na lenge ek bhi dam', 'type': 'lyric'},
      {'query': 'rang sarfeera sarfeera ho gaya', 'type': 'lyric'},
      {'query': 'tu hai toh mujhe phir aur kya chahiye', 'type': 'lyric'},
      {'query': 'raatan lambiyan lambiyan re', 'type': 'lyric'},
      {'query': 'jeena jeena re uda gulaal', 'type': 'lyric'},
      {'query': 'tere vaaste falak se main chaand launga', 'type': 'lyric'},
      {'query': 'lehra do lehra do', 'type': 'lyric'},
      {'query': 'main nikla gaddi leke', 'type': 'lyric'},

      // Moods (5)
      {'query': 'sad hindi songs', 'type': 'mood'},
      {'query': 'romantic gujarati songs', 'type': 'mood'},
      {'query': 'party songs', 'type': 'mood'},
      {'query': 'lofi hindi', 'type': 'mood'},
      {'query': 'bhajan krishna', 'type': 'mood'},

      // Cover-heavy works (5)
      {'query': 'Kal Ho Naa Ho', 'type': 'cover_heavy'},
      {'query': 'Lag Ja Gale', 'type': 'cover_heavy'},
      {'query': 'Pehla Nasha', 'type': 'cover_heavy'},
      {'query': 'Kun Faya Kun', 'type': 'cover_heavy'},
      {'query': 'Kabira', 'type': 'cover_heavy'},
    ];

    print('| Query | Type | Today Top 1 | Today Lyric Resolve | Up Next Notes |');
    print('|---|---|---|---|---|');

    for (final f in fixtures) {
      final q = f['query']!;
      final type = f['type']!;

      final searchResults = await cloudRepo.searchTracks(q, limit: 5);
      final top1 = searchResults.isNotEmpty
          ? '${searchResults.first.title} - ${searchResults.first.artist}'
          : 'None';

      String lyricResolve = 'N/A';
      if (type == 'lyric') {
        final res = await LyricResolver.resolve(
          query: q,
          musicRepo: cloudRepo,
          lyricsRepo: lyricsRepo,
        );
        if (res.track != null) {
          lyricResolve = '${res.track!.title} - ${res.track!.artist}';
        } else if (res.hit != null) {
          lyricResolve = 'LRCLIB: ${res.hit!.title} (No catalog match)';
        } else {
          lyricResolve = 'No match';
        }
      }

      String upNextNotes = 'N/A';
      if (searchResults.isNotEmpty) {
        final seed = searchResults.first;
        final station = await cloudRepo.stationTracks([seed], limit: 4);
        upNextNotes = station.isNotEmpty
            ? '${station.length} songs (e.g. ${station.first.title})'
            : 'Empty station';
      }

      print('| $q | $type | $top1 | $lyricResolve | $upNextNotes |');
    }
  });
}
