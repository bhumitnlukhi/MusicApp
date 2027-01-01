import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/cloud_media_repository.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/search/canonical_ranker.dart';
import 'package:music_app/search/query_intent.dart';
import 'package:music_app/search/search_assembler.dart';

var _ids = 0;

Track song(String title, String artist, {int? plays, String album = ''}) =>
    Track(
      id: 'r${_ids++}',
      title: title,
      artist: artist,
      album: album,
      albumId: '',
      imageUrl: '',
      streamUrl: 'https://example.com/a.mp3',
      duration: const Duration(minutes: 4),
      playCount: plays,
    );

List<Track> rank(String query, List<Track> tracks) =>
    CanonicalRanker.rankAndCollapse(tracks, query);

AlbumSummary album(String title, String artist) => AlbumSummary(
  id: title + artist,
  title: title,
  artist: artist,
  year: '2020',
  imageUrl: '',
);

/// Answers every catalog call with an empty object, as odd queries do.
class _Empty extends Interceptor {
  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    handler.resolve(Response(requestOptions: options, data: '{}'));
  }
}

void main() {
  test('markup in a search box is no results, not an error', () async {
    final repo = CloudMediaRepository(dio: Dio()..interceptors.add(_Empty()));
    expect(await repo.searchTracks('<b>test</b>'), isEmpty);
    expect(await repo.searchArtists('<b>test</b>'), isEmpty);
    expect(await repo.searchAlbums('<b>test</b>'), isEmpty);
  });

  test('the same title by unrelated singers stays two songs', () {
    final ranked = rank('saathi', [
      song('Saathi', 'A, B, C', plays: 1900000),
      song('Saathi', 'D', plays: 93000000),
    ]);
    expect(ranked.map((t) => t.artist), ['D', 'A, B, C']);
    expect(ranked.first.otherVersions, isEmpty);
  });

  test('covers, remixes, guest credits and aartis still group', () {
    expect(
      rank('saathi', [
        song('Saathi', 'A', plays: 9000000),
        song('Saathi (feat. A)', 'B, A', plays: 5000),
        song('Saathi (Cover)', 'C', plays: 5000),
      ]),
      hasLength(1),
    );
    expect(
      rank('hanuman chalisa', [
        song('Hanuman Chalisa', 'A', plays: 900),
        song('Shri Hanuman Chalisa', 'B', plays: 800),
      ]),
      hasLength(1),
    );
  });

  test('a language preference does not bury a far bigger hit', () {
    Track tongue(String artist, String language, int plays) =>
        song('Saathi', artist, plays: plays).copyWith(language: language);
    String first(List<Track> tracks) => CanonicalRanker.rankForListener(
      tracks,
      'saathi',
      ['hindi', 'gujarati'],
    ).first.artist;

    expect(
      first([tongue('Own', 'hindi', 1900000), tongue('Hit', 'english', 93000000)]),
      'Hit',
    );
    // With a smaller gap the listener's language still wins.
    expect(
      first([tongue('Own', 'hindi', 30000000), tongue('Hit', 'english', 93000000)]),
      'Own',
    );
  });

  test('a barely played exact match loses to a far bigger close one', () {
    final ranked = rank('bliding lights', [
      song('Bliding Lights', 'X', plays: 519),
      song('Blinding Lights', 'Y', plays: 39000000),
    ]);
    expect(ranked.first.artist, 'Y');
  });

  test('"<singer> ke sad songs" lists the singer, not a mashup', () {
    expect(QueryIntent.classify('arijit singh ke sad songs').subject,
        'arijit singh');
    final ranked = rank('arijit singh ke sad songs', [
      song('Holi Party Mashup', 'DJ, Arijit Singh', plays: 400000000),
      song('Channa Mereya', 'Pritam, Arijit Singh', plays: 150000000),
    ]);
    expect(ranked.first.title, 'Channa Mereya');
  });

  test('a film name in the query finds the film\'s songs', () {
    final ranked = rank('toofan 2 song', [
      song('Toofan', 'Nobody 2', plays: 68),
      song('Nazar (From "Toofan 2")', 'Singer', plays: 8000000),
    ]);
    expect(ranked.first.title, startsWith('Nazar'));
  });

  group('film or song', () {
    TopResultType? top(String query, List<Track> tracks, List<AlbumSummary> a) =>
        SearchAssembler.assemble(
          query: query,
          tracks: tracks,
          artists: const [],
          albums: a,
        ).topResult?.type;

    final film = [
      song('Jangal', 'Other', plays: 60000),
      song('Pehle', 'Composer', plays: 100000000, album: 'Jangal'),
      song('Satran', 'Composer', plays: 80000000, album: 'Jangal'),
    ];

    test('a far bigger film of that name comes first', () {
      expect(
        top('jangal', film, [album('Jangal', 'Composer')]),
        TopResultType.album,
      );
    });

    test('a big song keeps the top over a small upload named alike', () {
      expect(
        top(
          'apna bna le',
          [song('Apna Bana Le', 'A', plays: 200000000)],
          [album('Apna Bna Le', 'Stranger')],
        ),
        TopResultType.track,
      );
    });

    test('"<film> songs" opens the film', () {
      expect(
        top(
          'jangal songs',
          [song('Jangali', 'A', plays: 40000)],
          [album('Jangal', 'Composer')],
        ),
        TopResultType.album,
      );
    });
  });
}
