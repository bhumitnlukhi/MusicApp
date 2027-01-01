import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:just_audio/just_audio.dart';
import 'package:just_audio_background/just_audio_background.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../data/models.dart';
import '../recommendation/queue_session.dart';
import 'in_app_review_controller.dart';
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
      _player.positionDiscontinuityStream.listen(_onDiscontinuity),
      _player.processingStateStream.listen((state) {
        if (state == ProcessingState.completed) _onTrackFinished();
      }),
    ]);
    _updateWidgetState();
    unawaited(_loadVolume());
  }

  static const _kVolume = 'user_volume';

  /// The app has no volume slider, so the in-app volume never goes to silence.
  static const minUserVolume = 0.1;
  static const _duckFactor = 0.25;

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

  /// Android only. just_audio starts every effect it is given on every
  /// platform, and on iPhone that call fails and no song can play.
  final AndroidEqualizer? _equalizer =
      defaultTargetPlatform == TargetPlatform.android
      ? AndroidEqualizer()
      : null;
  late final _player = AudioPlayer(
    audioPipeline: AudioPipeline(
      androidAudioEffects: [?_equalizer],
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
  final _finished = StreamController<void>.broadcast();

  List<Track> _queue = [];
  int? _index;
  bool _shuffle = false;
  List<Track>? _unshuffledUpcoming;
  String? _lastStartedId;
  double _crossfadeDurationSeconds = 0.0;
  double _volumeFadeFactor = 1.0;
  double _userVolume = 1.0;
  bool _userVolumeSet = false;
  bool _ducked = false;
  QueueSession? _queueSession;

  /// Bumped on every [playTracks] so a slow refresh can't start the wrong song.
  int _generation = 0;

  /// While set, index events other than this one are ignored. Loading a queue
  /// briefly reports index 0 (or the previous song's index) before the song
  /// the user actually picked, which was writing the wrong track into history.
  int? _acceptedIndex;

  /// Where a removed song was, so [restoreAt] can put it back as it was.
  final _removed =
      Expando<({int generation, int userAt, int radioAt, int originalAt})>();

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
  double get userVolume => _userVolume;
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

  /// Fires when a song plays to its natural end, not on skips or new queues.
  Stream<void> get trackFinished => _finished.stream;

  /// Finer position updates than [positionStream], for end of song timing.
  /// Stops with its listener, which just_audio's own position stream does not.
  Stream<Duration> finePositionStream() => Stream.periodic(
    const Duration(milliseconds: 100),
    (_) => _player.position,
  );

  /// Length reported by the player for the loaded song, if known.
  Duration? get loadedDuration => _player.duration;

  /// True while audio is actually advancing, not loading or buffering.
  bool get isAdvancing =>
      _player.playing && _player.processingState == ProcessingState.ready;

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

  /// Pauses even after the queue has finished, so that songs appended later
  /// do not start on their own.
  void pause() => _player.pause();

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

  /// Moves by [offset], staying inside the song.
  void seekBy(Duration offset) {
    if (current == null) return;
    var target = _player.position + offset;
    if (target < Duration.zero) target = Duration.zero;
    final length = duration;
    if (length > Duration.zero && target > length) target = length;
    _player.seek(target);
  }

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
    _applyVolume();
    notifyListeners();
  }

  /// In-app volume, kept for the next start.
  Future<void> setUserVolume(double volume) async {
    _userVolume = volume.clamp(minUserVolume, 1.0);
    _userVolumeSet = true;
    _applyVolume();
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble(_kVolume, _userVolume);
  }

  /// Lowers the music while the microphone is open.
  void setDucked(bool ducked) {
    if (ducked == _ducked) return;
    _ducked = ducked;
    _applyVolume();
  }

  void _applyVolume() => _player.setVolume(
    _userVolume * _volumeFadeFactor * (_ducked ? _duckFactor : 1),
  );

  Future<void> _loadVolume() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getDouble(_kVolume);
      if (saved == null || _userVolumeSet) return;
      _userVolume = saved.clamp(minUserVolume, 1.0);
      _applyVolume();
    } catch (e) {
      debugPrint('Saved volume not read: $e');
    }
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
    setRepeat(next);
  }

  Future<void> setRepeat(LoopMode mode) => _player.setLoopMode(mode);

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
    final sess = _queueSession;
    _removed[removed] = (
      generation: _generation,
      userAt: sess?.userQueue.indexWhere((t) => t.id == removed.id) ?? -1,
      radioAt: sess?.radioTail.indexWhere((t) => t.id == removed.id) ?? -1,
      originalAt: _unshuffledUpcoming?.indexOf(removed) ?? -1,
    );
    _unshuffledUpcoming?.remove(removed);
    // Another copy still coming up keeps its place in the session.
    if (!_queue.skip((_index ?? -1) + 1).any((t) => t.id == removed.id)) {
      sess?.removeTrack(removed);
    }
    notifyListeners();
    await _player.removeAudioSourceAt(index);
  }

  /// Puts a song taken out with [removeAt] back at [index], in the same lane
  /// (user queued, radio or list). Does nothing after a new queue was started.
  Future<void> restoreAt(int index, Track track) async {
    final idx = _index;
    final was = _removed[track];
    if (idx == null || (was != null && was.generation != _generation)) return;
    _removed[track] = null;
    _queueSession?.dismissed.remove(track.id);
    final at = index.clamp(idx + 1, _queue.length).toInt();
    _queue.insert(at, track);

    void reinsert(List<Track>? lane, int? position) {
      if (lane == null || position == null || position < 0) return;
      if (lane.any((t) => t.id == track.id)) return;
      lane.insert(position.clamp(0, lane.length).toInt(), track);
    }

    reinsert(_queueSession?.userQueue, was?.userAt);
    reinsert(_queueSession?.radioTail, was?.radioAt);
    reinsert(_unshuffledUpcoming, was?.originalAt);
    notifyListeners();
    await _player.insertAudioSource(at, _source(track));
  }

  /// Moves a track within the queue (indices into [queue]).
  Future<void> move(int from, int to) async {
    if (from == to) return;
    final track = _queue.removeAt(from);
    _queue.insert(to, track);
    _keepMoveAfterShuffle(track, from, to);
    notifyListeners();
    await _player.moveAudioSource(from, to);
  }

  /// Mirrors a move of an upcoming song into the order that is restored when
  /// shuffle goes off: it goes after the song it now follows.
  void _keepMoveAfterShuffle(Track track, int from, int to) {
    final original = _unshuffledUpcoming;
    final idx = _index;
    if (original == null || idx == null || from <= idx || to <= idx) return;
    original.remove(track);
    var at = 0;
    for (var i = to - 1; i > idx; i--) {
      final found = original.indexOf(_queue[i]);
      if (found != -1) {
        at = found + 1;
        break;
      }
    }
    original.insert(at, track);
  }

  Future<void> clearUpNext() async {
    if (_index == null || _index! + 1 >= _queue.length) return;
    final start = _index! + 1;
    final end = _queue.length;
    _queueSession?.dismissed.addAll(_queue.skip(start).map((t) => t.id));
    _queue.removeRange(start, end);
    _unshuffledUpcoming = null;
    _shuffle = false;
    _queueSession?.clearUpcoming();
    notifyListeners();
    await _player.removeAudioSourceRange(start, end);
  }

  Future<void> toggleShuffle() => setShuffle(!_shuffle);

  Future<void> setShuffle(bool on) async {
    if (_index == null || on == _shuffle) return;
    final upcoming = upNext;
    final List<Track> target;
    if (on) {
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
    _shuffle = on;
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
    // The running retry loop handles its own load failures.
    if (_retryingBitrate) return;
    final track = current;
    final quality = streamQuality;
    if (track == null || quality == null || track.id.startsWith('local_')) {
      _errors.add("Couldn't play this song (${e.code})");
      return;
    }

    final nextUrls = quality.fallbacksAfter(track.streamUrl);
    if (nextUrls.isEmpty) {
      _errors.add("Couldn't play this song (${e.code})");
      return;
    }

    _retryingBitrate = true;
    final generation = _generation;
    final position = _player.position;
    try {
      for (final url in nextUrls) {
        final idx = _index;
        // The user picked something else while we were retrying.
        if (generation != _generation ||
            idx == null ||
            idx >= _queue.length ||
            _queue[idx].id != track.id) {
          return;
        }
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
        _acceptedIndex = idx;
        try {
          await _player.setAudioSources(
            _queue.map(_source).toList(),
            initialIndex: idx,
            initialPosition: position,
          );
          // play() only completes when playback stops, so do not wait for it.
          unawaited(_player.play());
          debugPrint('Bitrate fallback succeeded: $url');
          return;
        } on PlayerInterruptedException {
          return;
        } catch (retryError) {
          debugPrint('Bitrate fallback failed ($url): $retryError');
        } finally {
          if (generation == _generation) _acceptedIndex = null;
        }
      }
      _errors.add("Couldn't play this song (${e.code})");
    } finally {
      _retryingBitrate = false;
    }
  }

  void _onDiscontinuity(PositionDiscontinuity change) {
    if (change.reason != PositionDiscontinuityReason.autoAdvance) return;
    // Replacing or reordering sources can also report an auto advance, so
    // check that the song being left was really at its end.
    final before = change.previousEvent;
    if (before.processingState != ProcessingState.ready &&
        before.processingState != ProcessingState.buffering) {
      return;
    }
    final length = before.duration;
    if (length != null) {
      final elapsed = _player.playing
          ? DateTime.now().difference(before.updateTime) * _player.speed
          : Duration.zero;
      if (before.updatePosition + elapsed <
          length - const Duration(seconds: 3)) {
        return;
      }
    }
    _onTrackFinished();
  }

  void _onTrackFinished() {
    _finished.add(null);
    unawaited(InAppReviewController.recordFinishedSong());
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
    _finished.close();
    _player.dispose();
    super.dispose();
  }
}
