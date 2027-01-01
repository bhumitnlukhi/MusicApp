import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/data/music_repository.dart';
import 'package:music_app/voice/popular_index.dart';

Track _song(
  String id,
  String title,
  String artist, {
  String language = 'hindi',
  int plays = 1000,
}) => Track(
  id: id,
  title: title,
  artist: artist,
  album: 'Album',
  albumId: 'a',
  imageUrl: '',
  streamUrl: 'http://stream/$id.mp4',
  duration: const Duration(minutes: 3),
  language: language,
  playCount: plays,
);

class _Catalog implements MusicRepository {
  var requests = 0;
  var offline = false;

  /// Requests that work before the connection drops.
  var until = 1 << 30;
  final byList = <String, List<Track>>{
    'chart': [
      _song('k', 'Kesariya (From "Brahmastra")', 'Arijit Singh', plays: 900000),
      _song('t', 'Tum Hi Ho', 'Arijit Singh'),
      _song('e', 'Perfect', 'Ed Sheeran', language: 'english'),
    ],
    'remixes': [_song('r', 'Remixed Thing', 'Some DJ')],
  };

  PlaylistSummary _list(String id, String title) =>
      PlaylistSummary(id: id, title: title, imageUrl: '');

  void _count() {
    requests++;
    if (offline || requests > until) throw const SocketException('offline');
  }

  @override
  Future<HomeFeed> homeFeed(List<String> languages) async {
    _count();
    return HomeFeed(
      languages: languages,
      fetchedAt: DateTime.now(),
      charts: [_list('chart', 'Top 50')],
    );
  }

  @override
  Future<List<PlaylistSummary>> searchPlaylists(
    String query, {
    List<String>? languages,
    int limit = 20,
  }) async {
    _count();
    return [_list('chart', 'Top 50'), _list('remixes', 'Remix Hits')];
  }

  @override
  Future<PlaylistDetails> catalogPlaylist(
    String id, {
    List<String>? languages,
  }) async {
    _count();
    return PlaylistDetails(summary: _list(id, id), tracks: byList[id]!);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory dir;
  late _Catalog catalog;

  setUp(() {
    dir = Directory.systemTemp.createTempSync('voice_names');
    catalog = _Catalog();
  });
  tearDown(() => dir.deleteSync(recursive: true));

  PopularIndex index() => PopularIndex(
    catalog,
    file: () async => File('${dir.path}/names.json'),
    pause: Duration.zero,
  );

  List<String> titles(PopularIndex i, String heard) => [
    for (final hit in i.songs(heard, atLeast: 0.7)) hit.track.id,
  ];

  test('collects songs of the chosen languages from playlists', () async {
    final names = index();
    await names.build(['hindi']);
    // The English song is left out, and remix playlists are not read.
    expect(names.songCount, 2);
    expect(titles(names, 'case ria'), ['k']);
    expect(titles(names, 'perfect'), isEmpty);
  });

  test('finds singers by sound', () async {
    final names = index();
    await names.build(['hindi']);
    final hits = names.artists('arjit sing', atLeast: 0.8);
    expect(hits.first.name, 'Arijit Singh');
  });

  test('is read back from the phone without a request', () async {
    await index().build(['hindi']);
    final before = catalog.requests;

    final next = index();
    await next.ensure(['hindi']);
    expect(next.songCount, 2);
    expect(catalog.requests, before);
  });

  test('another language builds it again', () async {
    final names = index();
    await names.build(['hindi']);
    final next = index();
    await next.ensure(['hindi', 'english']);
    await next.build(['hindi', 'english']);
    expect(next.songCount, 3);
  });

  test('offline keeps the saved names', () async {
    await index().build(['hindi']);
    catalog.offline = true;
    final names = index();
    await names.ensure(['hindi']);
    await names.build(['hindi']);
    expect(names.songCount, 2);
  });

  test('a build that loses the connection keeps the full names', () async {
    await index().build(['hindi']);
    final file = File('${dir.path}/names.json');
    final saved = file.readAsStringSync();

    catalog.byList['chart'] = [_song('new', 'Other Song', 'Somebody')];
    catalog
      ..requests = 0
      ..until = 3;
    final names = index();
    await names.ensure(['hindi', 'english']);
    await names.build(['hindi', 'english']);

    expect(names.songCount, 2);
    expect(file.readAsStringSync(), saved);
    // It stops asking once the connection is clearly gone.
    expect(catalog.requests, lessThan(12));
  });

  test('a first build cut short is used but built again', () async {
    catalog.until = 3;
    await index().build(['hindi']);
    catalog
      ..requests = 0
      ..until = 1 << 30;

    final next = index();
    await next.ensure(['hindi']);
    await next.build(['hindi']);
    expect(catalog.requests, greaterThan(0));
  });

  test('clearing removes the names and the file', () async {
    final names = index();
    await names.build(['hindi']);
    await names.clear();
    expect(names.isEmpty, isTrue);
    expect(File('${dir.path}/names.json').existsSync(), isFalse);
  });

  test('nothing is read or asked before it is needed', () {
    index();
    expect(catalog.requests, 0);
  });
}
