import 'dart:async';
import 'package:flutter/foundation.dart';

import 'player_controller.dart';

enum SleepTimerPreset {
  off('Off', null),
  min15('15 minutes', Duration(minutes: 15)),
  min30('30 minutes', Duration(minutes: 30)),
  min45('45 minutes', Duration(minutes: 45)),
  min60('60 minutes', Duration(minutes: 60)),
  endOfTrack('End of song', null),
  custom('Custom', null);

  const SleepTimerPreset(this.label, this.duration);
  final String label;
  final Duration? duration;
}

class SleepTimerController extends ChangeNotifier {
  SleepTimerController(this._playerController) {
    _finishedSub = _playerController.trackFinished.listen(_onTrackFinished);
  }

  /// Pause this close to the end, so the next song never starts.
  static const _endMargin = Duration(milliseconds: 300);

  final PlayerController _playerController;
  late final StreamSubscription<void> _finishedSub;
  StreamSubscription<Duration>? _positionSub;
  Timer? _ticker;
  Duration? _remaining;
  SleepTimerPreset _preset = SleepTimerPreset.off;

  SleepTimerPreset get preset => _preset;
  Duration? get remaining => _remaining;
  bool get isActive => _preset != SleepTimerPreset.off;
  bool get isEndOfTrack => _preset == SleepTimerPreset.endOfTrack;

  void startTimer(Duration duration, {SleepTimerPreset preset = SleepTimerPreset.custom}) {
    cancelTimer();
    _preset = preset;
    _remaining = duration;
    _playerController.setVolumeFadeFactor(1.0);

    notifyListeners();
    _ticker = Timer.periodic(const Duration(seconds: 1), _onTick);
  }

  void setEndOfTrack() {
    cancelTimer();
    _preset = SleepTimerPreset.endOfTrack;
    // Applies to whichever song is playing when one ends, so a manual skip
    // moves the timer to the new song.
    _positionSub = _playerController.finePositionStream().listen(_onPosition);
    _playerController.setVolumeFadeFactor(1.0);
    notifyListeners();
  }

  void cancelTimer() {
    _ticker?.cancel();
    _ticker = null;
    _remaining = null;
    _preset = SleepTimerPreset.off;
    _stopWatchingPosition();
    _playerController.setVolumeFadeFactor(1.0);
    notifyListeners();
  }

  void _onTick(Timer timer) {
    if (_remaining == null) return;
    final next = _remaining! - const Duration(seconds: 1);
    if (next.inSeconds <= 0) {
      _remaining = Duration.zero;
      notifyListeners();
      _onTimerCompleted();
      return;
    }

    _remaining = next;

    // Smooth 30-second volume fade-out loop
    if (next.inSeconds <= 30) {
      final fadeFactor = (next.inSeconds / 30.0).clamp(0.0, 1.0);
      _playerController.setVolumeFadeFactor(fadeFactor);
    } else {
      _playerController.setVolumeFadeFactor(1.0);
    }

    notifyListeners();
  }

  void _onPosition(Duration position) {
    if (!isEndOfTrack || !_playerController.isAdvancing) return;
    final length = _playerController.loadedDuration;
    if (length == null || length <= _endMargin) return;
    if (length - position > _endMargin) return;
    _finishEndOfTrack();
  }

  /// Fallback when the position updates missed the end of the song.
  void _onTrackFinished(void _) {
    if (!isEndOfTrack) return;
    final movedOn = _playerController.isPlaying;
    _finishEndOfTrack();
    // The next song has just started: put it back to its beginning.
    if (movedOn) _playerController.seek(Duration.zero);
  }

  void _finishEndOfTrack() {
    _playerController.pause();
    _onTimerCompleted();
  }

  void _stopWatchingPosition() {
    _positionSub?.cancel();
    _positionSub = null;
  }

  void _onTimerCompleted() {
    _ticker?.cancel();
    _ticker = null;
    _remaining = null;
    _preset = SleepTimerPreset.off;
    _stopWatchingPosition();

    if (_playerController.isPlaying) {
      _playerController.togglePlay();
    }
    _playerController.setVolumeFadeFactor(1.0);
    notifyListeners();
  }

  @override
  void dispose() {
    _finishedSub.cancel();
    _stopWatchingPosition();
    _ticker?.cancel();
    super.dispose();
  }
}
