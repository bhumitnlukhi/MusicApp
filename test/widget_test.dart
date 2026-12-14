import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/catalog.dart';
import 'package:music_app/data/models.dart';
import 'package:music_app/data/music_repository.dart';
import 'package:music_app/state/library_controller.dart';
import 'package:music_app/ui/widgets/common.dart';
import 'package:shared_preferences/shared_preferences.dart';

Track _t(String id, String title, String artist) => Track(
  id: id,
  title: title,
  artist: artist,
  album: '',
  albumId: '',
  imageUrl: '',
  streamUrl: 'https://example.com/$id.mp4',
  duration: const Duration(minutes: 3),
);

class _FakeRepo implements MusicRepository {
  _FakeRepo(this.results);

  final Map<String, List<Track>?> results;

  @override
  Future<List<Track>> searchTracks(String query, {int limit = 20}) async {
    final r = results[query];
    if (r == null) throw Exception('offline');
    return r.take(limit).toList();
  }

  @override
  Future<List<Track>> refreshTracks(List<Track> tracks) async => tracks;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  group('mixTracks', () {
    test('interleaves query results and drops duplicate songs', () async {
      final repo = _FakeRepo({
        'a': [_t('1', 'One', 'A'), _t('2', 'Two', 'A')],
        'b': [_t('3', 'Three', 'B'), _t('9', 'one', 'A')], // dup of "One"
      });
      const mix = Mix(id: 'm', title: 'M', queries: ['a', 'b']);

      final tracks = await repo.mixTracks(mix);

      expect(tracks.map((t) => t.id), ['1', '3', '2']);
    });

    test('tolerates one failing query', () async {
      final repo = _FakeRepo({
        'a': [_t('1', 'One', 'A')],
        'b': null,
      });
      const mix = Mix(id: 'm', title: 'M', queries: ['a', 'b']);

      expect((await repo.mixTracks(mix)).single.id, '1');
    });

    test('throws when every query fails', () {
      final repo = _FakeRepo({'a': null});
      const mix = Mix(id: 'm', title: 'M', queries: ['a']);

      expect(repo.mixTracks(mix), throwsException);
    });
  });

  test('Track survives a JSON round trip', () {
    final t = _t('1', 'One', 'A');
    final back = Track.fromJson(t.toJson());
    expect(back.id, t.id);
    expect(back.duration, t.duration);
    expect(back.fetchedAt, isNull);
  });

  test('saved cloud songs need a fresh stream url, local files do not', () {
    final saved = _t('1', 'One', 'A');
    expect(saved.needsFreshUrl, isTrue);

    final fresh = Track(
      id: saved.id,
      title: saved.title,
      artist: saved.artist,
      album: saved.album,
      albumId: saved.albumId,
      imageUrl: saved.imageUrl,
      streamUrl: saved.streamUrl,
      duration: saved.duration,
      fetchedAt: DateTime.now(),
    );
    expect(fresh.needsFreshUrl, isFalse);
    expect(Track.fromJson(fresh.toJson()).fetchedAt, isNotNull);

    final local = Track(
      id: 'local_4',
      title: 'Voice memo',
      artist: 'Device Audio',
      album: 'Local Files',
      albumId: 'device_audio',
      imageUrl: '',
      streamUrl: 'content://media/external/audio/4',
      duration: const Duration(minutes: 1),
    );
    expect(local.needsFreshUrl, isFalse);
  });

  test(
    'recent history keeps the latest song first without duplicates',
    () async {
      SharedPreferences.setMockInitialValues({});
      final library = await LibraryController.load();
      library.addRecent(_t('1', 'One', 'A'));
      library.addRecent(_t('2', 'Two', 'B'));
      library.addRecent(_t('1', 'One', 'A'));
      expect(library.recent.map((t) => t.id), ['1', '2']);
    },
  );

  test('formatters', () {
    expect(formatDuration(const Duration(seconds: 251)), '4:11');
    expect(formatCount(3243364), '3.2M');
    expect(formatCount(1280000000), '1.3B');
    expect(formatCount(950), '950');
  });
}
