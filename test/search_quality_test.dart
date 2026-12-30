import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/search/canonical_ranker.dart';
import 'package:music_app/search/query_intent.dart';
import 'package:music_app/search/search_assembler.dart';
import 'package:music_app/search/text_match.dart';

var _ids = 0;

Track song(
  String title,
  String artist, {
  int plays = 1000,
  String? language = 'hindi',
  String? artistId,
  String album = '',
}) => Track(
  id: 's${_ids++}',
  title: title,
  artist: artist,
  artistId: artistId,
  album: album,
  albumId: '',
  imageUrl: '',
  streamUrl: 'https://example.com/a.mp3',
  duration: const Duration(minutes: 4),
  playCount: plays,
  language: language,
);

ArtistSummary artist(String name, {String? id}) =>
    ArtistSummary(id: id ?? 'id-$name', name: name, imageUrl: '');

SearchAssemblerResult assemble(
  String query, {
  List<Track> tracks = const [],
  List<ArtistSummary> artists = const [],
  List<AlbumSummary> albums = const [],
  List<String>? languages,
}) => SearchAssembler.assemble(
  query: query,
  tracks: tracks,
  artists: artists,
  albums: albums,
  listenerLanguages: languages,
);

void main() {
  group('text match', () {
    test('forgives small typos, but not in short words', () {
      expect(closeMatch('Arijit Singh', 'arjit sing'), isTrue);
      expect(closeMatch('Kesariya', 'kesaria'), isTrue);
      expect(closeMatch('Arijit Singh', 'arijitsingh'), isTrue);
      expect(closeMatch('Tum', 'Tom'), isFalse);
      expect(closeMatch('Kesariya', 'Karaoke'), isFalse);
    });

    test('ignores accents and keeps Hindi words', () {
      expect(foldText('Beyoncé - "Halo"'), 'beyonce halo');
      expect(foldWords('तुम ही हो'), ['तुम', 'ही', 'हो']);
    });

    test('artistNamed never settles for a joint credit or a stranger', () {
      final hits = [
        artist('Pritam, Arijit Singh'),
        artist('Arijit Dey'),
        artist('Arijit Singh'),
      ];
      expect(artistNamed('Arijit Singh', hits)?.name, 'Arijit Singh');
      expect(artistNamed('Shreya Ghoshal', hits), isNull);
    });
  });

  group('query intent', () {
    test('a mood word inside a title does not make it a mood search', () {
      expect(QueryIntent.classify('Love Dose').isDescriptive, isFalse);
      expect(QueryIntent.classify('New York Nagaram').isDescriptive, isFalse);
      expect(QueryIntent.classify('love').isDescriptive, isFalse);
    });

    test('descriptions are recognised, with or without a mood', () {
      expect(QueryIntent.classify('hindi songs').isDescriptive, isTrue);
      expect(QueryIntent.classify('love songs').isDescriptive, isTrue);
      expect(QueryIntent.classify('latest punjabi hits').isDescriptive, isTrue);
    });
  });

  group('ranking', () {
    List<String> rank(String query, List<Track> tracks) => [
      for (final t in CanonicalRanker.rankAndCollapse(tracks, query)) t.title,
    ];

    test('a misspelled title still finds the song', () {
      expect(
        rank('kesaria', [
          song('Kerala Boat Song', 'X', plays: 900000),
          song('Kesariya', 'Pritam, Arijit Singh', plays: 200000000),
        ]).first,
        'Kesariya',
      );
    });

    test('"Discover" is not treated as a cover', () {
      QueryIntent q(String t) => QueryIntent.classify(t);
      double score(String title) => CanonicalRanker.scoreTrack(
        track: song(title, 'X'),
        intent: q('something else'),
      );
      expect(score('Discover'), greaterThan(score('Cover')));
    });

    test('a cover account named after the song does not beat the song', () {
      final ranked = CanonicalRanker.rankAndCollapse([
        song('Shape of You', 'Shape Of You', plays: 40000),
        song('Shape of You', 'Ed Sheeran', plays: 164000000),
      ], 'shape of you');
      expect(ranked.first.artist, 'Ed Sheeran');
    });

    test('a description is answered by popular songs, not compilations', () {
      expect(
        rank('sad hindi songs', [
          song('Sad Hindi Songs Mashup', 'DJ', plays: 5000),
          song('Channa Mereya', 'Pritam, Arijit Singh', plays: 300000000),
        ]).first,
        'Channa Mereya',
      );
    });

    test('with equal matches the listener language comes first', () {
      final ranked = CanonicalRanker.rankForListener([
        song('Saathi', 'A', language: 'telugu'),
        song('Saathi', 'B', language: 'hindi'),
      ], 'saathi', ['hindi']);
      expect(ranked.first.artist, 'B');
    });

    test('the shown song carries the year it first came out', () {
      final old = song('Kesariya', 'Arijit Singh', plays: 10);
      final repackaged = song('Kesariya', 'Pritam, Arijit Singh', plays: 9000);
      final ranked = CanonicalRanker.rankAndCollapse([
        repackaged.copyWith(year: '2026'),
        old.copyWith(year: '2022'),
      ], 'kesariya');
      expect(ranked.single.artist, 'Pritam, Arijit Singh');
      expect(ranked.single.year, '2022');
    });

    test('a Hindi script query keeps the catalog order', () {
      expect(
        rank('तुम ही हो', [
          song('Tum Hi Ho', 'Arijit Singh', plays: 10),
          song('Tum Hi Aana', 'Jubin Nautiyal', plays: 900000000),
        ]).first,
        'Tum Hi Ho',
      );
    });
  });

  group('results page', () {
    final hits = [
      for (final t in ['Tum Hi Ho', 'Channa Mereya', 'Kesariya'])
        song(t, 'Pritam, Arijit Singh', artistId: 'pritam'),
    ];

    test('part of a name opens the artist the songs belong to', () {
      final r = assemble(
        'arijit',
        tracks: hits,
        artists: [artist('Arijit'), artist('Arijit Singh')],
      );
      expect(r.topResult?.artist?.name, 'Arijit Singh');
    });

    test('a misspelled name still opens the artist', () {
      final r = assemble(
        'arjit sing',
        tracks: hits,
        artists: [artist('Arijit Singh')],
      );
      expect(r.topResult?.artist?.name, 'Arijit Singh');
    });

    test('an empty artist page never beats the song', () {
      final r = assemble(
        'tum hi hoo',
        tracks: hits,
        artists: [artist('Tumhiho')],
      );
      expect(r.topResult?.track?.title, 'Tum Hi Ho');
    });

    test('an album name opens the album', () {
      final r = assemble(
        'aashiqui 2',
        tracks: [song('Tum Hi Ho', 'Arijit Singh', album: 'Aashiqui 2')],
        albums: const [
          AlbumSummary(
            id: 'al',
            title: 'Aashiqui 2',
            artist: 'Mithoon',
            year: '2013',
            imageUrl: '',
          ),
        ],
      );
      expect(r.topResult?.album?.id, 'al');
    });

    test('artists and albums are never made up from song credits', () {
      final r = assemble('tum hi ho', tracks: hits);
      expect(r.artists, isEmpty);
      expect(r.albums, isEmpty);
    });

    test('joint credits are left out next to the artist', () {
      final r = assemble(
        'arijit singh',
        tracks: hits,
        artists: [
          artist('Arijit Singh'),
          artist('Pritam & Arijit Singh'),
          artist('Javed, Arijit Singh & Shreya Ghoshal'),
        ],
      );
      expect(r.artists, isEmpty);
    });

    test('results that share no word with the query are no results', () {
      final r = assemble('asdkjhqwe', tracks: hits, artists: [artist('Nitya')]);
      expect(r.topResult, isNull);
      expect(r.tracks, isEmpty);
    });
  });
}
