import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/lyrics/lrc_parser.dart';
import 'package:music_app/data/lyrics/lyrics_cache.dart';
import 'package:music_app/data/lyrics_repository.dart';
import 'package:music_app/data/models.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _CachedBothForms extends LyricsCache {
  @override
  Future<CachedLyrics?> get(String trackId) async => const CachedLyrics(
        trackId: 't',
        syncedLrc: '[00:01.00]One\n[00:02.00]Two',
        plainText: 'One\nTwo',
        source: LyricsSource.lrclib,
        offsetMs: 0,
      );
}

void main() {
  group('LrcParser', () {
    test('parses standard LRC timestamps', () {
      const lrc = '''
[ti:Test]
[00:12.00]First line
[00:15.50]Second line
[01:02.125]Third line
''';
      final lines = LrcParser.parse(lrc);
      expect(lines, hasLength(3));
      expect(lines[0].text, 'First line');
      expect(lines[0].time, const Duration(seconds: 12));
      expect(lines[1].time, const Duration(milliseconds: 15500));
      expect(lines[2].time, const Duration(milliseconds: 62125));
    });

    test('parses enhanced word-level LRC', () {
      const lrc =
          '[00:10.00]<00:10.00>Hello <00:10.40>world <00:10.80>again';
      final lines = LrcParser.parse(lrc);
      expect(lines, hasLength(1));
      expect(lines.first.hasWords, isTrue);
      expect(lines.first.words.map((w) => w.text).toList(), [
        'Hello',
        'world',
        'again',
      ]);
      expect(lines.first.words[1].time, const Duration(milliseconds: 10400));
    });

    test('applies file offset meta tag', () {
      const lrc = '''
[offset:500]
[00:01.00]Line
''';
      final lines = LrcParser.parse(lrc);
      expect(lines.single.time, const Duration(milliseconds: 1500));
    });

    test('attaches translation lines', () {
      const lrc = '''
[00:01.00]नमस्ते
[00:02.00]दुनिया
''';
      final lines = LrcParser.attachTranslation(
        LrcParser.parse(lrc),
        'Namaste\nDuniya',
      );
      expect(lines[0].translation, 'Namaste');
      expect(lines[1].translation, 'Duniya');
    });

    test('snippetFor highlights matching lyric line', () {
      const body = '''
[00:01.00]I see the light
[00:05.00]Walking through the fire
[00:09.00]Never looking back
''';
      final snip = LrcParser.snippetFor(body, 'through the fire');
      expect(snip.matchLine.toLowerCase(), contains('through the fire'));
      expect(snip.snippet.toLowerCase(), contains('looking back'));
    });

    test('withOffset shifts line and word times', () {
      final lyrics = Lyrics([
        LyricLine(
          const Duration(seconds: 1),
          'Hi',
          words: const [
            LyricWord(time: Duration(seconds: 1), text: 'Hi'),
          ],
        ),
      ]);
      final shifted = lyrics.withOffset(const Duration(milliseconds: 250));
      expect(shifted.lines.first.time, const Duration(milliseconds: 1250));
      expect(
        shifted.lines.first.words.first.time,
        const Duration(milliseconds: 1250),
      );
    });

    test('parsePlain skips empty rows', () {
      final lines = LrcParser.parsePlain('a\n\n  \nb\n');
      expect(lines.map((l) => l.text).toList(), ['a', 'b']);
      expect(lines.every((l) => l.time == null), isTrue);
    });
  });

  test('cached lyrics do not repeat each line as a translation', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    SharedPreferences.setMockInitialValues({});
    final repo = LyricsRepository(cache: _CachedBothForms());
    final lyrics = await repo.fetch(
      const Track(
        id: 't',
        title: 'T',
        artist: 'A',
        album: '',
        albumId: '',
        imageUrl: '',
        streamUrl: '',
        duration: Duration(seconds: 10),
      ),
    );
    expect(lyrics!.hasTranslation, isFalse);
    expect(lyrics.lines.map((l) => l.translation), everyElement(isNull));
  });
}
