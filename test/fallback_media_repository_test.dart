import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/cloud_media_repository.dart';
import 'package:music_app/data/fallback_media_repository.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/data/music_repository.dart';

Track song(String id, {String artist = 'A', String? artistId, String? title}) =>
    Track(
      id: id,
      title: title ?? 'Title $id',
      artist: artist,
      artistId: artistId,
      album: 'Album $id',
      albumId: 'al$id',
      imageUrl: '',
      streamUrl: 'https://example.com/$id.mp3',
      duration: const Duration(minutes: 3),
    );

/// Every call fails, as with no connection.
class _FailingRepo implements MusicRepository {
  Future<T> _fail<T>() async => throw Exception('Network 503');

  @override
  Future<HomeFeed> homeFeed(List<String> languages) => _fail();
  @override
  Future<List<Track>> searchTracks(String query, {int limit = 20}) => _fail();
  @override
  Future<List<ArtistSummary>> searchArtists(String query, {int limit = 10}) =>
      _fail();
  @override
  Future<List<AlbumSummary>> searchAlbums(String query, {int limit = 10}) =>
      _fail();
  @override
  Future<ArtistDetails> artist(String id) => _fail();
  @override
  Future<AlbumDetails> album(String id) => _fail();
  @override
  Future<List<Track>> refreshTracks(List<Track> tracks) => _fail();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Repo implements MusicRepository {
  _Repo(this.onTracks);

  final List<Track> Function(String query) onTracks;
  final searches = <String>[];

  @override
  Future<List<Track>> searchTracks(String query, {int limit = 20}) async {
    searches.add(query);
    return onTracks(query);
  }

  @override
  Future<List<ArtistSummary>> searchArtists(
    String query, {
    int limit = 10,
  }) async => const [];

  @override
  Future<SearchSuggestions> searchSuggest(String query) async =>
      const SearchSuggestions();

  @override
  Future<ArtistDetails> artist(String id) async => ArtistDetails(
    summary: ArtistSummary(id: id, name: 'Shubh', imageUrl: ''),
    topTracks: [song('own', artist: 'Shubh', artistId: id)],
    albums: const [],
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Answers like the catalog API, or fails while [offline].
class _Adapter implements HttpClientAdapter {
  bool offline = false;
  final queries = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final call = options.queryParameters['__call'];
    queries.add('$call|${options.queryParameters['q']}');
    if (offline) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      );
    }
    final results = call == 'search.getArtistResults'
        ? [
            {'id': '1', 'name': 'Arijit Singh', 'image': ''},
          ]
        : const <Object>[];
    return ResponseBody.fromString(jsonEncode({'results': results}), 200);
  }

  @override
  void close({bool force = false}) {}
}

CloudMediaRepository _cloud(_Adapter adapter) => CloudMediaRepository(
  dio: Dio(BaseOptions(baseUrl: 'https://test.local/'))
    ..httpClientAdapter = adapter,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('failures reach the screen', () {
    // These used to return made-up songs with a stream url that cannot play,
    // so a listener offline saw them as real results, with no Retry.
    final repo = FallbackMediaRepository(primary: _FailingRepo());

    test('home feed', () {
      expect(repo.homeFeed(['hindi']), throwsException);
    });
    test('songs, artists and albums', () {
      expect(repo.searchTracks('Melofy'), throwsException);
      expect(repo.searchArtists('Melofy'), throwsException);
      expect(repo.searchAlbums('Acoustic'), throwsException);
    });
    test('artist and album pages', () {
      expect(repo.artist('1'), throwsException);
      expect(repo.album('1'), throwsException);
    });

    test('playback keeps the links it has', () async {
      final saved = [song('1')];
      expect(await repo.refreshTracks(saved), saved);
    });
  });

  group('widening a search', () {
    test('nothing found stays nothing', () async {
      final repo = FallbackMediaRepository(primary: _Repo((_) => []));
      expect(await repo.searchTracks('asdkjhqwe'), isEmpty);
    });

    test('a good answer costs one request', () async {
      final primary = _Repo((_) => [for (var i = 0; i < 14; i++) song('$i')]);
      await FallbackMediaRepository(primary: primary).searchTracks('tum hi ho');
      expect(primary.searches, ['tum hi ho']);
    });

    test('a second credited artist never gets the first one\'s id', () async {
      final repo = FallbackMediaRepository(
        primary: _Repo(
          (_) => [song('1', artist: 'Pritam, Arijit Singh', artistId: 'pritam')],
        ),
      );
      expect(await repo.searchArtists('arijit'), isEmpty);
      expect((await repo.searchArtists('pritam')).single.id, 'pritam');
    });

    test('an artist page lists only that artist', () async {
      final repo = FallbackMediaRepository(
        primary: _Repo(
          (_) => [
            song('other', artist: 'Someone Else', artistId: 'zz'),
            song('duet', artist: 'Someone Else, Shubh', artistId: 'zz'),
          ],
        ),
      );
      final details = await repo.artist('shubh1');
      expect(details.topTracks.map((t) => t.id), ['own', 'duet']);
    });
  });

  group('cloud search', () {
    test('an offline search is not remembered as "no results"', () async {
      final adapter = _Adapter()..offline = true;
      final repo = _cloud(adapter);
      await expectLater(repo.searchArtists('arijit singh'), throwsException);
      adapter.offline = false;
      expect(await repo.searchArtists('arijit singh'), isNotEmpty);
    });

    test('noise words are removed whole', () async {
      final adapter = _Adapter();
      await _cloud(adapter).searchTracks('rare gujarati songs');
      expect(adapter.queries, contains('search.getResults|rare gujarati'));
      expect(
        adapter.queries,
        isNot(contains('search.getResults|rare gujarati s')),
      );
    });
  });
}
