import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Preferred stream bitrate for cloud tracks. The repository rewrites the
/// decrypted url to this tag; the player falls back to lower tags on failure.
enum StreamQuality {
  high,
  medium,
  saver;

  String get label => switch (this) {
    StreamQuality.high => '320 kbps (High)',
    StreamQuality.medium => '160 kbps (Medium)',
    StreamQuality.saver => '96 kbps (Saver)',
  };

  /// Catalog url quality marker (e.g. `_320`).
  String get tag => switch (this) {
    StreamQuality.high => '_320',
    StreamQuality.medium => '_160',
    StreamQuality.saver => '_96',
  };

  /// Prefer this quality, then step down on 404/403/load failure.
  List<String> get fallbackTags {
    final all = ['_320', '_160', '_96'];
    final start = all.indexOf(tag);
    return all.sublist(start < 0 ? 0 : start);
  }
}

class StreamQualityController extends ChangeNotifier {
  StreamQualityController(this._prefs) {
    final raw = _prefs.getString(_kQuality);
    _quality = StreamQuality.values.firstWhere(
      (q) => q.name == raw,
      orElse: () => StreamQuality.high,
    );
  }

  static Future<StreamQualityController> load() async {
    final prefs = await SharedPreferences.getInstance();
    return StreamQualityController(prefs);
  }

  static const _kQuality = 'stream_quality';

  final SharedPreferences _prefs;
  StreamQuality _quality = StreamQuality.high;

  StreamQuality get quality => _quality;

  Future<void> setQuality(StreamQuality next) async {
    if (_quality == next) return;
    _quality = next;
    await _prefs.setString(_kQuality, next.name);
    notifyListeners();
  }

  /// Rewrites a catalog stream url to [quality], leaving non-catalog urls alone.
  String apply(String streamUrl, {StreamQuality? quality}) {
    final q = quality ?? _quality;
    return rewriteQuality(streamUrl, q.tag);
  }

  /// Lower-bitrate urls to try after [streamUrl] fails to load.
  List<String> fallbacksAfter(String streamUrl) {
    final current = _detectedTag(streamUrl);
    final ladder = current == null
        ? quality.fallbackTags
        : ['_320', '_160', '_96'].skipWhile((t) => t != current).skip(1);
    return [
      for (final tag in ladder)
        rewriteQuality(streamUrl, tag),
    ].where((u) => u != streamUrl).toList();
  }

  static String rewriteQuality(String url, String tag) {
    if (url.isEmpty) return url;
    final rewritten = url
        .replaceAll('_320', tag)
        .replaceAll('_160', tag)
        .replaceAll('_96', tag);
    return rewritten;
  }

  static String? _detectedTag(String url) {
    if (url.contains('_320')) return '_320';
    if (url.contains('_160')) return '_160';
    if (url.contains('_96')) return '_96';
    return null;
  }
}
