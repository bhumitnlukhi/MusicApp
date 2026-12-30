import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';

import '../data/models.dart';
import '../recommendation/queue_session.dart';
import 'stream_quality_controller.dart';

/// Owns the single [AudioPlayer] and the play queue.
///
/// [queue] always mirrors the player's audio sources in play order, so the
/// Queue screen can show and reorder it directly. Shuffle is implemented by
/// physically reordering the upcoming tracks (and restoring them on toggle
/// off) rather than just_audio's shuffle mode, so there's one source of truth.
class PlayerController extends ChangeNotifier with WidgetsBindingObserver {
  PlayerController({
    this.onTrackStarted,
    this.refreshTracks,
    this.streamQuality,
  }) {
    WidgetsBinding.instance.addObserver(this);
    _subs.addAll([
      _player.currentIndexStream.listen(_onIndexChanged),
      _player.playerStateStream.listen((_) {
        _updateWidgetState();
        notifyListeners();
      }),
      _player.loopModeStream.listen((_) => notifyListeners()),
      _player.errorStream.listen(_onPlayerError),
    ]);
    _updateWidgetState();
  }

  static const _widgetChannel = MethodChannel(
    'com.bestminders.music_app/widget',
  );

  void _updateWidgetState() {
    _widgetChannel
        .invokeMethod('updateWidgetState', {'isPlaying': isPlaying})
        .catchError((_) {});
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.detached) {
      _updateWidgetState();
      if (!isPlaying) {
        _player.stop();
      }
    } else if (state == AppLifecycleState.resumed) {
      _updateWidgetState();
    }
  }

  final void Function(Track track)? onTrackStarted;

  /// Re-issues expired stream urls before playback. Null plays tracks as-is.
  final Future<List<Track>> Function(List<Track> tracks)? refreshTracks;

  /// Optional bitrate ladder. When a stream fails, lower tags are tried.
  final StreamQualityController? streamQuality;

  /// Prevents recursive bitrate retries for the same track/url.
  bool _retryingBitrate = false;

  final _equalizer = AndroidEqualizer();
  late final _player = AudioPlayer(
    audioPipeline: AudioPipeline(
      androidAudioEffects: [_equalizer],
    ),
    audioLoadConfiguration: const AudioLoadConfiguration(
      androidLoadControl: AndroidLoadControl(
        minBufferDuration: Duration(seconds: 5),
        maxBufferDuration: Duration(seconds: 40),
        bufferForPlaybackDuration: Duration(milliseconds: 1000),
        bufferForPlaybackAfterRebufferDuration: Duration(seconds: 3),
      ),
    ),
  );
  final _subs = <StreamSubscription<Object?>>[];
  final _errors = StreamController<String>.broadcast();

  List<Track> _queue = [];
  int? _index;
  bool _shuffle = false;
  List<Track>? _unshuffledUpcoming;
  String? _lastStartedId;
  double _crossfadeDurationSeconds = 0.0;
  double _volumeFadeFactor = 1.0;
  QueueSession? _queueSession;

  /// Bumped on every [playTracks] so a slow refresh can't start the wrong song.
  int _generation = 0;

  /// While set, index events other than this one are ignored. Loading a queue
  /// briefly reports index 0 (or the previous song's index) before the song
  /// the user actually picked, which was writing the wrong track into history.
  int? _acceptedIndex;

  // ---- read state ----------------------------------------------------------

  QueueSession? get session => _queueSession;

  void initSession(Track anchor, {bool radioMode = false}) {
    _queueSession = QueueSession(anchor: anchor, radioMode: radioMode);
    notifyListeners();
  }

  /// Marks the current session as search / seed radio after [playTracks].
  void markRadioSession() {
    final sess = _queueSession;
    if (sess == null) return;
    sess.radioMode = true;
    notifyListeners();
  }

  void _syncSessionLanes() {
    final sess = _queueSession;
    final idx = _index;
    if (sess == null || idx == null || _queue.isEmpty) return;
    sess.syncUpcoming({
      for (var i = idx + 1; i < _queue.length; i++) _queue[i].id,
    });
  }
  AndroidEqualizer? get androidEqualizer => _equalizer;
  double get speed => _player.speed;
  double get volumeFadeFactor => _volumeFadeFactor;
  double get crossfadeDurationSeconds => _crossfadeDurationSeconds;

  List<Track> get queue => List.unmodifiable(_queue);
  int? get currentIndex => _index;
  Track? get current =>
      _index != null && _index! < _queue.length ? _queue[_index!] : null;
  List<Track> get upNext =>
      _index == null ? const [] : _queue.sublist(_index! + 1);

  bool get isPlaying =>
      _player.playing && _player.processingState != ProcessingState.completed;
  bool get isBuffering =>
      _player.processingState == ProcessingState.loading ||
      _player.processingState == ProcessingState.buffering;
  bool get shuffleEnabled => _shuffle;
  LoopMode get loopMode => _player.loopMode;

  Stream<Duration> get positionStream => _player.positionStream;
  Duration get position => _player.position;
  Duration get duration =>
      _player.duration ?? current?.duration ?? Duration.zero;

  /// User-facing playback errors, shown as snackbars by the shell.
  Stream<String> get errors => _errors.stream;

  // ---- playback ------------------------------------------------------------

  Future<void> playTracks(List<Track> tracks, {int index = 0}) async {
    if (tracks.isEmpty) return;
    final generation = ++_generation;
    final start = index.clamp(0, tracks.length - 1).toInt();
    // Show the pick immediately. History is recorded only after the player
    // actually loads this index, so a stale index event can't sneak in.
    _acceptedIndex = start;
    _queue = List.of(tracks);
    _index = start;
    _queueSession = QueueSession(anchor: tracks[start]);
    _shuffle = false;
    _unshuffledUpcoming = null;
    _lastStartedId = null;
    notifyListeners();

    var list = _queue;
    final refresh = refreshTracks;
    if (refresh != null && list.any((t) => t.needsFreshUrl)) {
      try {
        final fresh = await refresh(list).timeout(const Duration(seconds: 6));
        if (generation != _generation) return;
        if (fresh.isNotEmpty) {
          list = fresh;
          _queue = List.of(fresh);
          _index = start.clamp(0, fresh.length - 1).toInt();
          _acceptedIndex = _index;
          notifyListeners();
        }
      } catch (e) {
        debugPrint('Stream refresh failed, using saved urls: $e');
      }
    }
    if (generation != _generation || _queue.isEmpty) return;

    try {
      await _player.setAudioSources(
        _queue.map(_source).toList(),
        initialIndex: _index,
      );
      if (generation != _generation) return;
      _commitHistory();
      unawaited(_player.play());
    } on PlayerInterruptedException {
      // A newer playTracks call replaced this one.
    } catch (e) {
      _errors.add("Couldn't start playback");
      debugPrint('playTracks failed: $e');
    } finally {
      if (generation == _generation) _acceptedIndex = null;
    }
  }

  Future<void> shufflePlay(List<Track> tracks) async {
    if (tracks.isEmpty) return;
    await playTracks(List.of(tracks)..shuffle());
  }

  void togglePlay() {
    if (current == null) return;
    if (_player.processingState == ProcessingState.completed) {
      _player.seek(Duration.zero, index: 0);
      _player.play();
    } else if (_player.playing) {
      _player.pause();
    } else {
      _player.play();
    }
  }

  void next() {
    if (_player.hasNext) _player.seekToNext();
  }

  void previous() {
    if (_player.position > const Duration(seconds: 3) || !_player.hasPrevious) {
      _player.seek(Duration.zero);
    } else {
      _player.seekToPrevious();
    }
  }

  void seek(Duration position) => _player.seek(position);

  void jumpTo(int index) {
    _player.seek(Duration.zero, index: index);
    _player.play();
  }

  Future<void> setSpeed(double speed) async {
    final clamped = speed.clamp(0.5, 2.0);
    await _player.setSpeed(clamped);
    notifyListeners();
  }

  void setVolumeFadeFactor(double factor) {
    _volumeFadeFactor = factor.clamp(0.0, 1.0);
    _player.setVolume(_volumeFadeFactor);
    notifyListeners();
  }

  void setCrossfadeDurationSeconds(double seconds) {
    _crossfadeDurationSeconds = seconds.clamp(0.0, 12.0);
    notifyListeners();
  }

  void cycleRepeat() {
    final next = switch (_player.loopMode) {
      LoopMode.off => LoopMode.all,
      LoopMode.all => LoopMode.one,
      LoopMode.one => LoopMode.off,
    };
    _player.setLoopMode(next);
  }

  // ---- queue editing -------------------------------------------------------

  Future<void> replaceRadioTail(List<Track> newRadioTail) async {
    final idx = _index ?? 0;
    final sess = _queueSession;
    final oldRadioIds = {
      if (sess != null) for (final track in sess.radioTail) track.id,
    };
    if (sess != null) {
      sess.replaceRadioTail(newRadioTail);
    }

    // Drop unplayed radio songs by id so shuffle / mixed lanes cannot wipe
    // Play-next tracks or the rest of an album list.
    if (oldRadioIds.isNotEmpty) {
      for (var i = _queue.length - 1; i > idx; i--) {
        if (!oldRadioIds.contains(_queue[i].id)) continue;
        _queue.removeAt(i);
        await _player.removeAudioSourceAt(i);
      }
    } else if (sess == null && idx + 1 < _queue.length) {
      final startIdx = idx + 1;
      final endIdx = _queue.length;
      _queue.removeRange(startIdx, endIdx);
      await _player.removeAudioSourceRange(startIdx, endIdx);
    }

    final queued = {for (final track in _queue) track.id};
    for (final track in newRadioTail) {
      if (track.id.isEmpty || !queued.add(track.id)) continue;
      _queue.add(track);
      await _player.addAudioSource(_source(track));
    }
    notifyListeners();
  }

  /// Appends radio songs after the current list without removing album /
  /// playlist tracks that are still upcoming.
  Future<void> appendRadioTail(List<Track> extra) async {
    if (extra.isEmpty) return;
    final sess = _queueSession;
    final queued = {for (final t in _queue) t.id};
    final fresh = [
      for (final track in extra)
        if (track.id.isNotEmpty && queued.add(track.id)) track,
    ];
    if (fresh.isEmpty) return;
    sess?.appendRadioTail(fresh);
    for (final track in fresh) {
      _queue.add(track);
      await _player.addAudioSource(_source(track));
    }
    notifyListeners();
  }

  Future<void> playNext(Track track) async {
    if (current == null) return playTracks([track]);
    _queueSession?.addUserTrack(track, playNext: true);
    final at = _index! + 1;
    _queue.insert(at, track);
    notifyListeners();
    await _player.insertAudioSource(at, _source(track));
  }

  Future<void> addToQueue(Track track) async {
    if (current == null) return playTracks([track]);
    _queueSession?.addUserTrack(track, playNext: false);
    final userIds = {
      for (final queued in _queueSession?.userQueue ?? const <Track>[])
        queued.id,
    };
    var insertAt = _index! + 1;
    for (var i = _index! + 1; i < _queue.length; i++) {
      if (userIds.contains(_queue[i].id) && _queue[i].id != track.id) {
        insertAt = i + 1;
      }
    }
    _queue.insert(insertAt, track);
    _unshuffledUpcoming?.add(track);
    notifyListeners();
    await _player.insertAudioSource(insertAt, _source(track));
  }

  Future<void> removeAt(int index) async {
    if (index == _index || index < 0 || index >= _queue.length) return;
    final removed = _queue.removeAt(index);
    _unshuffledUpcoming?.remove(removed);
    _queueSession?.removeTrack(removed);
    notifyListeners();
    await _player.removeAudioSourceAt(index);
  }

  /// Moves a track within the queue (indices into [queue]).
  Future<void> move(int from, int to) async {
    if (from == to) return;
    _queue.insert(to, _queue.removeAt(from));
    notifyListeners();
    await _player.moveAudioSource(from, to);
  }

  Future<void> clearUpNext() async {
    if (_index == null || _index! + 1 >= _queue.length) return;
    final start = _index! + 1;
    final end = _queue.length;
    _queue.removeRange(start, end);
    _unshuffledUpcoming = null;
    _shuffle = false;
    _queueSession?.clearUpcoming();
    notifyListeners();
    await _player.removeAudioSourceRange(start, end);
  }

  Future<void> toggleShuffle() async {
    if (_index == null) return;
    final upcoming = upNext;
    final List<Track> target;
    if (!_shuffle) {
      _unshuffledUpcoming = List.of(upcoming);
      target = List.of(upcoming)..shuffle();
    } else {
      // Restore the original order; tracks added while shuffled go last.
      final original = _unshuffledUpcoming ?? const <Track>[];
      target = [
        ...original.where(upcoming.contains),
        ...upcoming.where((t) => !original.contains(t)),
      ];
      _unshuffledUpcoming = null;
    }
    _shuffle = !_shuffle;
    notifyListeners();
    await _reorderUpcoming(target);
  }

  /// Applies [target] as the new upcoming order via the minimum player moves.
  Future<void> _reorderUpcoming(List<Track> target) async {
    final start = _index! + 1;
    for (var i = 0; i < target.length; i++) {
      final want = start + i;
      final from = _queue.indexOf(target[i], want);
      if (from == -1 || from == want) continue;
      _queue.insert(want, _queue.removeAt(from));
      await _player.moveAudioSource(from, want);
    }
    notifyListeners();
  }

  // ---- internals -----------------------------------------------------------

  Future<void> _onPlayerError(PlayerException e) async {
    final track = current;
    final quality = streamQuality;
    if (track == null ||
        quality == null ||
        _retryingBitrate ||
        track.id.startsWith('local_')) {
      _errors.add("Couldn't play this song (${e.code})");
      return;
    }

    final nextUrls = quality.fallbacksAfter(track.streamUrl);
    if (nextUrls.isEmpty) {
      _errors.add("Couldn't play this song (${e.code})");
      return;
    }

    _retryingBitrate = true;
    try {
      for (final url in nextUrls) {
        final idx = _index;
        if (idx == null || idx >= _queue.length) break;
        final updated = Track(
          id: track.id,
          title: track.title,
          artist: track.artist,
          album: track.album,
          albumId: track.albumId,
          imageUrl: track.imageUrl,
          streamUrl: url,
          duration: track.duration,
          artistId: track.artistId,
          playCount: track.playCount,
          fetchedAt: DateTime.now(),
          language: track.language,
          year: track.year,
          music: track.music,
        );
        _queue[idx] = updated;
        try {
          await _player.setAudioSources(
            _queue.map(_source).toList(),
            initialIndex: idx,
          );
          await _player.play();
          debugPrint('Bitrate fallback succeeded: $url');
          return;
        } catch (retryError) {
          debugPrint('Bitrate fallback failed ($url): $retryError');
        }
      }
      _errors.add("Couldn't play this song (${e.code})");
    } finally {
      _retryingBitrate = false;
    }
  }

  void _onIndexChanged(int? index) {
    final armed = _acceptedIndex;
    // Drop the index the player emits while it is still loading the queue.
    if (armed != null && index != armed) return;
    final leaving = current;
    _index = index;
    final sess = _queueSession;
    if (leaving != null &&
        sess != null &&
        sess.radioTail.any((t) => t.id == leaving.id)) {
      sess.completedRadioCount++;
    }
    _syncSessionLanes();
    // User-started plays are recorded once setAudioSources succeeds. This
    // path is auto-advance and skip, after the load has settled.
    if (armed == null) _commitHistory();
    notifyListeners();
  }

  void _commitHistory() {
    final track = current;
    if (track == null || track.id == _lastStartedId) return;
    _lastStartedId = track.id;
    onTrackStarted?.call(track);
  }

  AudioSource _source(Track t) => AudioSource.uri(
    Uri.parse(t.streamUrl),
    // Shown in the notification / lock screen by just_audio_background.
    tag: MediaItem(
      id: t.id,
      title: t.title,
      artist: t.artist,
      album: t.album,
      duration: t.duration,
      artUri: t.imageUrl.isEmpty ? null : Uri.parse(t.imageUrl),
    ),
  );

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    for (final s in _subs) {
      s.cancel();
    }
    _errors.close();
    _player.dispose();
    super.dispose();
  }
}
