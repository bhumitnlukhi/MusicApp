import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/search/search_assembler.dart';

void main() {
  const track1 = Track(
    id: 't1',
    title: 'Kesariya',
    artist: 'Pritam, Arijit Singh',
    album: 'Brahmastra',
    albumId: 'alb1',
    imageUrl: '',
    streamUrl: 'http://stream/1',
    duration: Duration(seconds: 268),
  );

  const artist1 = ArtistSummary(
    id: 'art1',
    name: 'Arijit Singh',
    imageUrl: '',
  );

  const album1 = AlbumSummary(
    id: 'alb1',
    title: 'Brahmastra',
    artist: 'Pritam',
    year: '2022',
    imageUrl: '',
  );

  group('SearchAssembler tests', () {
    test('Selects track as Top Result for song title query and removes it from remaining tracks', () {
      final res = SearchAssembler.assemble(
        query: 'Kesariya',
        tracks: [track1],
        artists: [artist1],
        albums: [album1],
      );

      expect(res.topResult, isNotNull);
      expect(res.topResult!.type, equals(TopResultType.track));
      expect(res.topResult!.track!.id, equals('t1'));
      // Verify track1 is not duplicated in remaining tracks list
      expect(res.tracks, isEmpty);
      expect(res.artists.length, equals(1));
    });

    test('Selects artist as Top Result for artist query', () {
      final res = SearchAssembler.assemble(
        query: 'Arijit Singh',
        tracks: [track1],
        artists: [artist1],
        albums: [album1],
        knownArtists: ['Arijit Singh'],
      );

      expect(res.topResult, isNotNull);
      expect(res.topResult!.type, equals(TopResultType.artist));
      expect(res.topResult!.artist!.id, equals('art1'));
      // Verify artist1 is not duplicated in remaining artists list
      expect(res.artists, isEmpty);
      expect(res.tracks.length, equals(1));
    });
  });
}
