import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/state/stream_quality_controller.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('rewriteQuality swaps bitrate tags', () {
    const url = 'https://cdn.example.com/song_96.mp4';
    expect(
      StreamQualityController.rewriteQuality(url, '_320'),
      'https://cdn.example.com/song_320.mp4',
    );
    expect(
      StreamQualityController.rewriteQuality(
        'https://cdn.example.com/song_320.mp4',
        '_160',
      ),
      'https://cdn.example.com/song_160.mp4',
    );
  });

  test('fallbacksAfter steps down the ladder', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final controller = StreamQualityController(prefs);
    await controller.setQuality(StreamQuality.high);

    final fallbacks = controller.fallbacksAfter(
      'https://cdn.example.com/song_320.mp4',
    );
    expect(fallbacks, [
      'https://cdn.example.com/song_160.mp4',
      'https://cdn.example.com/song_96.mp4',
    ]);
  });

  test('quality preference persists', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final first = StreamQualityController(prefs);
    await first.setQuality(StreamQuality.saver);

    final second = StreamQualityController(prefs);
    expect(second.quality, StreamQuality.saver);
    expect(second.quality.tag, '_96');
  });
}
