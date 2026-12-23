import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/lyrics_repository.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/data/music_repository.dart';
import 'package:music_app/search/lyric_resolver.dart';

class _FakeMusicRepository implements MusicRepository {
  @override
  Future<List<Track>> searchTracks(String query, {int limit = 20}) async {
    final q = query.toLowerCase();
    if (q.contains('tum hi ho bandhu')) {
      return [
        const Track(
          id: 'cover1',
          title: 'Tum Hi Ho Bandhu (Karaoke)',
          artist: 'Karaoke Hits',
          album: 'Karaoke',
          albumId: 'a1',
          imageUrl: '',
          streamUrl: 'http://s/1',
          duration: Duration(seconds: 240),
          playCount: 1000,
        ),
        const Track(
          id: 'canon1',
          title: 'Tum Hi Ho Bandhu',
          artist: 'Pritam, Neeraj Shridhar, Kavita Seth',
          album: 'Cocktail',
          albumId: 'a2',
          imageUrl: '',
          streamUrl: 'http://s/2',
          duration: Duration(seconds: 282),
          playCount: 50000000,
          language: 'hindi',
          year: '2012',
        ),
      ];
    }
    return [];
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeLyricsRepository extends LyricsRepository {
  _FakeLyricsRepository() : super();

  @override
  Future<List<LyricSearchHit>> search(String query, {int limit = 20}) async {
    return [
      LyricSearchHit(
        id: '1',
        title: 'Tum Hi Ho Bandhu',
        artist: 'Neeraj Shridhar, Kavita Seth',
        album: 'Cocktail',
        duration: const Duration(seconds: 284),
        snippet: 'tum hi ho bandhu subah ho',
        matchLine: 'tum hi ho bandhu subah ho',
        hasSynced: true,
      ),
      LyricSearchHit(
        id: '2',
        title: 'Tum Hi Ho Bandhu (Karaoke)',
        artist: 'Unknown',
        album: '',
        duration: const Duration(seconds: 240),
        snippet: 'tum hi ho bandhu',
        matchLine: 'tum hi ho bandhu',
        hasSynced: false,
      ),
    ];
  }
}

void main() {
  group('LyricResolver tests', () {
    test('rankLyricHits prioritizes synced lyrics and snippet relevance', () {
      const hit1 = LyricSearchHit(
        id: '1',
        title: 'Tum Hi Ho Bandhu',
        artist: 'Neeraj Shridhar',
        album: '',
        duration: Duration(seconds: 280),
        snippet: 'tum hi ho bandhu subah ho tumhi',
        matchLine: 'tum hi ho bandhu subah ho tumhi',
        hasSynced: true,
      );
      const hit2 = LyricSearchHit(
        id: '2',
        title: 'Tum Hi Ho Bandhu Karaoke',
        artist: 'Karaoke',
        album: '',
        duration: Duration(seconds: 280),
        snippet: 'tum hi ho bandhu',
        matchLine: 'tum hi ho bandhu',
        hasSynced: false,
      );

      final ranked = LyricResolver.rankLyricHits([hit2, hit1], 'tum hi ho bandhu subah ho');
      expect(ranked.first.id, equals('1'));
    });

    test('resolve selects canonical original over karaoke track', () async {
      final music = _FakeMusicRepository();
      final lyrics = _FakeLyricsRepository();

      final res = await LyricResolver.resolve(
        query: 'tum hi ho bandhu subah ho',
        musicRepo: music,
        lyricsRepo: lyrics,
      );

      expect(res.track, isNotNull);
      expect(res.track!.id, equals('canon1'));
      expect(res.track!.title, equals('Tum Hi Ho Bandhu'));
      expect(res.otherVersions.length, equals(1));
      expect(res.otherVersions.first.id, equals('cover1'));
    });
  });
}
