import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/search/canonical_ranker.dart';
import 'package:music_app/search/query_intent.dart';

void main() {
  group('QueryIntent tests', () {
    test('Classifies empty query', () {
      final intent = QueryIntent.classify('');
      expect(intent.type, equals(QueryIntentType.empty));
    });

    test('Classifies mood query with language', () {
      final intent = QueryIntent.classify('sad hindi songs');
      expect(intent.type, equals(QueryIntentType.mood));
      expect(intent.moodKeyword, equals('sad'));
      expect(intent.targetLanguage, equals('hindi'));
    });

    test('Classifies latest query', () {
      final intent = QueryIntent.classify('latest punjabi hits 2026');
      expect(intent.type, equals(QueryIntentType.latest));
    });

    test('Classifies lyric query', () {
      final intent = QueryIntent.classify('tum hi ho bandhu subah ho');
      expect(intent.type, equals(QueryIntentType.lyric));
    });

    test('Classifies known artist query', () {
      final intent = QueryIntent.classify(
        'Arijit Singh',
        knownArtists: ['Arijit Singh', 'Pritam'],
      );
      expect(intent.type, equals(QueryIntentType.artist));
    });
  });

  group('CanonicalRanker tests', () {
    late Track originalTrack;
    late Track lofiTrack;
    late Track karaokeTrack;

    setUp(() {
      originalTrack = const Track(
        id: 'orig1',
        title: 'Kesariya',
        artist: 'Pritam, Arijit Singh',
        album: 'Brahmastra',
        albumId: 'alb1',
        imageUrl: 'http://img/1',
        streamUrl: 'http://stream/1',
        duration: Duration(seconds: 268),
        playCount: 200000000,
        language: 'hindi',
        year: '2022',
      );

      lofiTrack = const Track(
        id: 'lofi1',
        title: 'Kesariya (Lofi Flip)',
        artist: 'DJ Lofi',
        album: 'Lofi Hits',
        albumId: 'alb2',
        imageUrl: 'http://img/2',
        streamUrl: 'http://stream/2',
        duration: Duration(seconds: 180),
        playCount: 500000,
        language: 'hindi',
        year: '2023',
      );

      karaokeTrack = const Track(
        id: 'kar1',
        title: 'Kesariya (Karaoke Version)',
        artist: 'Karaoke Band',
        album: 'Karaoke',
        albumId: 'alb3',
        imageUrl: 'http://img/3',
        streamUrl: 'http://stream/3',
        duration: Duration(seconds: 260),
        playCount: 10000,
        language: 'hindi',
        year: '2022',
      );
    });

    test('Scores original higher than lofi or karaoke on standard query', () {
      final intent = QueryIntent.classify('Kesariya');
      final sOrig = CanonicalRanker.scoreTrack(
        track: originalTrack,
        intent: intent,
        maxLogPopularity: 20.0,
      );
      final sLofi = CanonicalRanker.scoreTrack(
        track: lofiTrack,
        intent: intent,
        maxLogPopularity: 20.0,
      );
      final sKaraoke = CanonicalRanker.scoreTrack(
        track: karaokeTrack,
        intent: intent,
        maxLogPopularity: 20.0,
      );

      expect(sOrig, greaterThan(sLofi));
      expect(sOrig, greaterThan(sKaraoke));
    });

    test('Does not penalize lofi when query asks for lofi', () {
      final intent = QueryIntent.classify('Kesariya lofi');
      final sOrig = CanonicalRanker.scoreTrack(
        track: originalTrack,
        intent: intent,
        maxLogPopularity: 20.0,
      );
      final sLofi = CanonicalRanker.scoreTrack(
        track: lofiTrack,
        intent: intent,
        maxLogPopularity: 20.0,
      );

      // Lofi track gets full originality score when query contains "lofi"
      expect(sLofi, greaterThan(0.5));
      expect(sLofi, greaterThanOrEqualTo(sOrig * 0.9));
    });

    test('rankAndCollapse groups alternate versions under canonical track', () {
      final candidates = [karaokeTrack, lofiTrack, originalTrack];
      final ranked = CanonicalRanker.rankAndCollapse(candidates, 'Kesariya');

      expect(ranked.length, equals(1));
      final top = ranked.first;
      expect(top.id, equals('orig1'));
      expect(top.otherVersions.length, equals(2));
      expect(
        top.otherVersions.map((t) => t.id),
        containsAll(['lofi1', 'kar1']),
      );
    });
  });
}
