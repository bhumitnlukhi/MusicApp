import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/data/music_repository.dart';
import 'package:music_app/recommendation/radio_pool.dart';
import 'package:music_app/recommendation/up_next.dart';

class _FakeRadioRepository implements MusicRepository {
  List<String> executedQueries = [];

  @override
  Future<List<Track>> stationTracks(
    List<Track> seeds, {
    String? language,
    int limit = 20,
  }) async {
    final seed = seeds.first;
    if (seed.title.contains('Kesariya')) {
      return [
        const Track(
          id: 's1',
          title: 'O Maahi',
          artist: 'Arijit Singh',
          album: 'Dunki',
          albumId: 'alb1',
          imageUrl: '',
          streamUrl: 'http://s/1',
          duration: Duration(seconds: 230),
          language: 'hindi',
        ),
        const Track(
          id: 's2',
          title: 'Apna Bana Le',
          artist: 'Arijit Singh',
          album: 'Bhediya',
          albumId: 'alb2',
          imageUrl: '',
          streamUrl: 'http://s/2',
          duration: Duration(seconds: 260),
          language: 'hindi',
        ),
        const Track(
          id: 's3',
          title: 'Tere Hawaale',
          artist: 'Arijit Singh, Shilpa Rao',
          album: 'Laal Singh Chaddha',
          albumId: 'alb3',
          imageUrl: '',
          streamUrl: 'http://s/3',
          duration: Duration(seconds: 300),
          language: 'hindi',
        ),
        const Track(
          id: 's4',
          title: 'Kesariya (Lofi Remix)',
          artist: 'DJ Lofi',
          album: 'Lofi',
          albumId: 'alb4',
          imageUrl: '',
          streamUrl: 'http://s/4',
          duration: Duration(seconds: 180),
          language: 'hindi',
        ),
      ];
    } else if (seed.title.contains('Hanuman Chalisa')) {
      return [
        const Track(
          id: 'h1',
          title: 'Shri Hanuman Aarti',
          artist: 'Anuradha Paudwal',
          album: 'Aarti Sangrah',
          albumId: 'alb10',
          imageUrl: '',
          streamUrl: 'http://s/10',
          duration: Duration(seconds: 300),
          language: 'hindi',
        ),
        const Track(
          id: 'h2',
          title: 'Sankat Mochan Hanuman Ashtak',
          artist: 'Hariharan',
          album: 'Bhajan Sangrah',
          albumId: 'alb11',
          imageUrl: '',
          streamUrl: 'http://s/11',
          duration: Duration(seconds: 320),
          language: 'hindi',
        ),
        const Track(
          id: 'h3',
          title: 'Hanuman Chalisa (Lofi)',
          artist: 'Lofi Devotional',
          album: 'Lofi',
          albumId: 'alb12',
          imageUrl: '',
          streamUrl: 'http://s/12',
          duration: Duration(seconds: 200),
          language: 'hindi',
        ),
      ];
    }
    return [];
  }

  @override
  Future<List<Track>> artistStation(
    String artistName, {
    String? language,
    int limit = 20,
  }) async {
    if (artistName.contains('Arijit') || artistName.contains('Pritam')) {
      return [
        const Track(
          id: 'a1',
          title: 'Chaleya',
          artist: 'Arijit Singh, Shilpa Rao',
          album: 'Jawan',
          albumId: 'alb20',
          imageUrl: '',
          streamUrl: 'http://s/20',
          duration: Duration(seconds: 200),
          language: 'hindi',
        ),
        const Track(
          id: 'a2',
          title: 'Satranga',
          artist: 'Arijit Singh',
          album: 'Animal',
          albumId: 'alb21',
          imageUrl: '',
          streamUrl: 'http://s/21',
          duration: Duration(seconds: 270),
          language: 'hindi',
        ),
        const Track(
          id: 'a3',
          title: 'Tum Hi Ho',
          artist: 'Arijit Singh',
          album: 'Aashiqui 2',
          albumId: 'alb22',
          imageUrl: '',
          streamUrl: 'http://s/22',
          duration: Duration(seconds: 260),
          language: 'hindi',
        ),
      ];
    }
    return [];
  }

  @override
  Future<List<Track>> similarTracks(Track seed, {int limit = 20}) async {
    // Stub empty to verify radio pool works cleanly when reco.getreco is empty!
    return [];
  }

  @override
  Future<List<Track>> searchTracks(String query, {int limit = 20}) async {
    executedQueries.add(query);
    if (query == 'Arijit Singh') {
      return [
        const Track(
          id: 'q1',
          title: 'Agar Tum Saath Ho',
          artist: 'Arijit Singh, Alka Yagnik',
          album: 'Tamasha',
          albumId: 'alb30',
          imageUrl: '',
          streamUrl: 'http://s/30',
          duration: Duration(seconds: 330),
          language: 'hindi',
        ),
      ];
    }
    return [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('RadioPool tests', () {
    late _FakeRadioRepository repo;
    late RadioPool pool;

    setUp(() {
      repo = _FakeRadioRepository();
      pool = RadioPool(repository: repo);
    });

    test('Filters out edition/lofi candidates when seed is canonical', () async {
      const kesariyaSeed = Track(
        id: 'k1',
        title: 'Kesariya',
        artist: 'Pritam, Arijit Singh',
        album: 'Brahmastra',
        albumId: 'k_alb',
        imageUrl: '',
        streamUrl: 'http://s/k',
        duration: Duration(seconds: 268),
        language: 'hindi',
      );

      final result = await pool.fetchCandidates(
        seed: kesariyaSeed,
        listenerLanguages: ['hindi'],
      );

      // Verify Kesariya (Lofi Remix) was filtered out
      expect(result.tracks.any((t) => t.id == 's4'), isFalse);
      // Verify canonical tracks from station & artistStation are present
      expect(result.tracks.map((t) => t.id), containsAll(['s1', 's2', 's3', 'a1', 'a2', 'a3']));
    });

    test('Never executes raw seed title search as fallback query', () async {
      const kesariyaSeed = Track(
        id: 'k1',
        title: 'Kesariya',
        artist: 'Arijit Singh',
        album: 'Brahmastra',
        albumId: 'k_alb',
        imageUrl: '',
        streamUrl: 'http://s/k',
        duration: Duration(seconds: 268),
        language: 'hindi',
      );

      await pool.fetchCandidates(seed: kesariyaSeed);

      // Verify 'Kesariya' alone was NEVER executed as a fallback search query
      expect(repo.executedQueries.contains('Kesariya'), isFalse);
    });

    test('UpNext fills related bhajans for Hanuman Chalisa seed without covers', () async {
      const hanumanSeed = Track(
        id: 'h0',
        title: 'Shri Hanuman Chalisa',
        artist: 'Hariharan',
        album: 'Hanuman Chalisa',
        albumId: 'h_alb',
        imageUrl: '',
        streamUrl: 'http://s/h',
        duration: Duration(seconds: 500),
        language: 'hindi',
      );

      final result = await pool.fetchCandidates(seed: hanumanSeed);
      final picked = UpNext.pick(seed: hanumanSeed, pool: result.tracks, limit: 10);

      expect(picked.isNotEmpty, isTrue);
      // Verify Hanuman Chalisa (Lofi) was filtered out by originality filter
      expect(picked.any((t) => t.id == 'h3'), isFalse);
      // Verify devotional items are present
      expect(picked.map((t) => t.id), containsAll(['h1', 'h2']));
    });
  });
}
