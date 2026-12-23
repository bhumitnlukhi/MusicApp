import 'dart:async';
import 'package:flutter/foundation.dart';

import 'player_controller.dart';

enum SleepTimerPreset {
  off('Off', null),
  min15('15 minutes', Duration(minutes: 15)),
  min30('30 minutes', Duration(minutes: 30)),
  min45('45 minutes', Duration(minutes: 45)),
  min60('60 minutes', Duration(minutes: 60)),
  endOfTrack('End of Track', null),
  custom('Custom', null);

  const SleepTimerPreset(this.label, this.duration);
  final String label;
  final Duration? duration;
}

class SleepTimerController extends ChangeNotifier {
  SleepTimerController(this._playerController) {
    _playerController.addListener(_onPlayerChanged);
  }

  final PlayerController _playerController;
  Timer? _ticker;
  Duration? _remaining;
  SleepTimerPreset _preset = SleepTimerPreset.off;
  String? _startedTrackId;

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
    _startedTrackId = _playerController.current?.id;
    _playerController.setVolumeFadeFactor(1.0);
    notifyListeners();
  }

  void cancelTimer() {
    _ticker?.cancel();
    _ticker = null;
    _remaining = null;
    _preset = SleepTimerPreset.off;
    _startedTrackId = null;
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

  void _onPlayerChanged() {
    if (_preset == SleepTimerPreset.endOfTrack) {
      final currentTrackId = _playerController.current?.id;
      if (_startedTrackId != null && currentTrackId != _startedTrackId) {
        _onTimerCompleted();
      }
    }
  }

  void _onTimerCompleted() {
    _ticker?.cancel();
    _ticker = null;
    _remaining = null;
    _preset = SleepTimerPreset.off;
    _startedTrackId = null;

    if (_playerController.isPlaying) {
      _playerController.togglePlay();
    }
    _playerController.setVolumeFadeFactor(1.0);
    notifyListeners();
  }

  @override
  void dispose() {
    _playerController.removeListener(_onPlayerChanged);
    _ticker?.cancel();
    super.dispose();
  }
}
