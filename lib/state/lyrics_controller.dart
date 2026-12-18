import 'package:flutter/foundation.dart';

import '../data/lyrics_repository.dart';
import '../data/models.dart';
import 'player_controller.dart';

/// Session UI state for lyrics: per-track timing offset, translation toggle,
/// and automatic prefetch of the next queue items.
class LyricsController extends ChangeNotifier {
  LyricsController({
    required LyricsRepository repository,
    required PlayerController player,
  })  : _repo = repository,
        _player = player {
    _player.addListener(_onPlayerChanged);
    _onPlayerChanged();
  }

  final LyricsRepository _repo;
  final PlayerController _player;

  String? _trackId;
  int _offsetMs = 0;
  bool _showTranslation = true;
  Lyrics? _lyrics;
  bool _loading = false;
  Object? _error;

  int get offsetMs => _offsetMs;
  bool get showTranslation => _showTranslation;
  Lyrics? get lyrics => _lyrics;
  bool get loading => _loading;
  Object? get error => _error;
  String? get trackId => _trackId;

  Duration get offset => Duration(milliseconds: _offsetMs);

  String get offsetLabel {
    final seconds = _offsetMs / 1000;
    final sign = seconds > 0 ? '+' : '';
    return '$sign${seconds.toStringAsFixed(1)}s';
  }

  void _onPlayerChanged() {
    final track = _player.current;
    if (track == null) {
      if (_trackId != null) {
        _trackId = null;
        _lyrics = null;
        _error = null;
        _offsetMs = 0;
        notifyListeners();
      }
      return;
    }
    if (track.id != _trackId) {
      _trackId = track.id;
      _load(track);
    }
    _repo.prefetchQueue(_player.queue, _player.currentIndex);
  }

  Future<void> _load(Track track) async {
    _loading = true;
    _error = null;
    _lyrics = null;
    notifyListeners();
    try {
      _offsetMs = await _repo.offsetMsFor(track.id);
      final result = await _repo.fetch(track);
      if (_trackId != track.id) return;
      _lyrics = result;
      _loading = false;
      notifyListeners();
    } catch (e) {
      if (_trackId != track.id) return;
      _error = e;
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> reload() async {
    final track = _player.current;
    if (track == null) return;
    _repo.invalidate(track.id);
    await _load(track);
  }

  void toggleTranslation() {
    _showTranslation = !_showTranslation;
    notifyListeners();
  }

  Future<void> nudgeOffset(int deltaMs) async {
    final track = _player.current;
    if (track == null) return;
    await setOffset(_offsetMs + deltaMs);
  }

  Future<void> setOffset(int offsetMs) async {
    final track = _player.current;
    if (track == null) return;
    // Clamp to ±10s — beyond that the sync is almost certainly wrong source.
    final clamped = offsetMs.clamp(-10000, 10000);
    _offsetMs = clamped;
    notifyListeners();
    await _repo.setOffsetMs(track.id, clamped);
    final result = await _repo.fetch(track);
    if (_trackId != track.id) return;
    _lyrics = result;
    notifyListeners();
  }

  Future<void> resetOffset() => setOffset(0);

  @override
  void dispose() {
    _player.removeListener(_onPlayerChanged);
    super.dispose();
  }
}
