import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../data/models.dart';

/// Controller for querying, searching, and organizing local offline audio
/// files directly from the user's device storage.
class LocalAudioController extends ChangeNotifier {
  LocalAudioController() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      checkAndLoad();
    });
  }

  static const _channel =
      MethodChannel('com.bestminders.music_app/local_audio');

  bool _loading = false;
  bool _hasPermission = false;
  List<Track> _tracks = [];
  String _filterQuery = '';
  String? _error;

  bool get isLoading => _loading;
  bool get hasPermission => _hasPermission;
  List<Track> get rawTracks => List.unmodifiable(_tracks);
  List<Track> get tracks => filteredTracks;
  String? get error => _error;
  int get count => filteredTracks.length;
  String get filterQuery => _filterQuery;

  List<Track> get filteredTracks {
    if (_filterQuery.isEmpty) return List.unmodifiable(_tracks);
    final q = _filterQuery.toLowerCase();
    return _tracks.where((t) {
      return t.title.toLowerCase().contains(q) ||
          t.artist.toLowerCase().contains(q) ||
          t.album.toLowerCase().contains(q);
    }).toList();
  }

  /// Groups local tracks by directory path / album for folder-based browsing.
  Map<String, List<Track>> get tracksByFolder {
    final map = <String, List<Track>>{};
    for (final track in filteredTracks) {
      final folder = track.album.isNotEmpty ? track.album : 'Device Audio';
      map.putIfAbsent(folder, () => []).add(track);
    }
    return map;
  }

  void setFilter(String query) {
    _filterQuery = query.trim();
    notifyListeners();
  }

  Future<void> checkAndLoad() async {
    try {
      final permitted =
          await _channel.invokeMethod<bool>('checkPermission') ?? false;
      _hasPermission = permitted;
      if (permitted) {
        await loadTracks();
      } else {
        notifyListeners();
      }
    } catch (e) {
      debugPrint('LocalAudio checkPermission error: $e');
    }
  }

  Future<void> requestAndLoad() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final granted =
          await _channel.invokeMethod<bool>('requestPermission') ?? false;
      _hasPermission = granted;
      if (granted) {
        await loadTracks();
      } else {
        _loading = false;
        _error = 'Audio permission is required to browse device files.';
        notifyListeners();
      }
    } catch (e) {
      _loading = false;
      _error = 'Permission request failed: $e';
      notifyListeners();
    }
  }

  Future<void> loadTracks() async {
    _loading = true;
    _error = null;
    notifyListeners();
    try {
      final rawList =
          await _channel.invokeMethod<List<dynamic>>('getLocalAudio');
      if (rawList != null) {
        _tracks = rawList
            .map((item) {
              final map = Map<String, dynamic>.from(item as Map);
              final id = map['id']?.toString() ?? UniqueKey().toString();
              final durationMs = (map['duration'] as num?)?.toInt() ?? 0;
              final title = (map['title'] as String?)?.trim();
              final artist = (map['artist'] as String?)?.trim();
              final album = (map['album'] as String?)?.trim();
              final uri = (map['uri'] as String?) ?? '';

              return Track(
                id: 'local_$id',
                title: (title != null && title.isNotEmpty)
                    ? title
                    : 'Audio $id',
                artist: (artist != null && artist.isNotEmpty)
                    ? artist
                    : 'Device Audio',
                album: (album != null && album.isNotEmpty)
                    ? album
                    : 'Local Files',
                albumId: 'device_audio',
                imageUrl: '',
                streamUrl: uri,
                duration: Duration(milliseconds: durationMs),
              );
            })
            .where((t) => t.streamUrl.isNotEmpty && t.duration.inSeconds >= 3)
            .toList();
      }
    } catch (e) {
      _error = 'Could not load local tracks: $e';
      debugPrint('LocalAudio load error: $e');
    } finally {
      _loading = false;
      notifyListeners();
    }
  }
}
