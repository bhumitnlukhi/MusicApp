import 'dart:async';

import 'package:flutter/widgets.dart';

import '../data/models.dart';
import '../data/music_repository.dart';
import '../recommendation/controller.dart';
import '../search/text_match.dart';
import '../state/library_controller.dart';
import '../state/local_audio_controller.dart';
import '../state/player_controller.dart';
import 'command_executor.dart';
import 'intent_parser.dart';
import 'popular_index.dart';
import 'speech_engine.dart';
import 'voice_controller.dart';

/// Runs one spoken request at a time. What was said is kept only in memory,
/// while the sheet is open. It is never logged or saved.
class AppVoiceController extends VoiceController
    with WidgetsBindingObserver {
  AppVoiceController({
    required SpeechEngine engine,
    required PlayerController player,
    required LibraryController library,
    required MusicRepository repository,
    required RecommendationController recommendation,
    LocalAudioController? localAudio,
    PopularIndex? index,
    this.findingTimeout = const Duration(seconds: 8),
    this.listeningTimeout = const Duration(seconds: 20),
    this.preparingTimeout = const Duration(seconds: 45),
    this.doneFor = const Duration(seconds: 3),
    this.choosingFor = const Duration(seconds: 10),
  }) : _engine = engine,
       _player = player,
       _library = library,
       _localAudio = localAudio,
       _index = index ?? PopularIndex(repository),
       _executor = CommandExecutor(
         player: player,
         library: library,
         repository: repository,
         recommendation: recommendation,
         localAudio: localAudio,
       ) {
    _executor.index = _index;
    WidgetsBinding.instance.addObserver(this);
    unawaited(_refreshStatus());
  }

  final Duration findingTimeout;

  /// Only a safety net: the engine ends a request itself.
  final Duration listeningTimeout;

  /// The same while the model loads and the microphone opens.
  final Duration preparingTimeout;
  final Duration doneFor;
  final Duration choosingFor;

  static const _maxHints = 150;
  static const _slow = 'That took too long. Check your internet and try again.';
  static const _noInternet = 'This needs the internet. Try again when online.';
  static const _whichOne = 'Which one?';
  static const _thisOne = 'Did you mean this?';
  static const _yes = {'yes', 'yeah', 'yes please', 'haan', 'haa', 'ha'};
  static const _notPlayed = "Couldn't play it. Check your internet connection.";
  static const _notCaught = "Sorry, I didn't get that";

  final SpeechEngine _engine;
  final PlayerController _player;
  final LibraryController _library;
  final LocalAudioController? _localAudio;
  final CommandExecutor _executor;
  final PopularIndex _index;

  SpeechEngineStatus? _engineStatus;
  double? _installProgress;
  SpeechSetupFailure? _installError;
  StreamSubscription<double>? _installing;
  Completer<void>? _installDone;

  VoicePhase _phase = VoicePhase.idle;
  String _heard = '';
  String _message = '';
  Track? _track;
  List<Track> _choices = const [];
  List<Track> _others = const [];

  /// Goes up with every new request; older work then does nothing.
  int _request = 0;
  StreamSubscription<SpeechEvent>? _listening;
  Timer? _timer;
  StreamSubscription<String>? _playErrors;
  bool _screenReader = false;

  @override
  set screenReader(bool on) {
    if (on == _screenReader) return;
    _screenReader = on;
    if (on && (_phase == VoicePhase.done || _phase == VoicePhase.choosing)) {
      _timer?.cancel();
    }
  }

  /// Closes after [time], unless a screen reader is reading the sheet.
  void _closeAfter(Duration time) {
    _timer?.cancel();
    _timer = _screenReader ? null : Timer(time, close);
  }

  /// The microphone is never used off screen.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.hidden &&
        state != AppLifecycleState.paused) {
      return;
    }
    if (_phase == VoicePhase.preparing ||
        _phase == VoicePhase.listening ||
        _phase == VoicePhase.hearing) {
      close();
    }
  }
  bool _disposed = false;

  @override
  final ValueNotifier<double> level = ValueNotifier(0);
  @override
  final ValueNotifier<VoiceDestination?> destination = ValueNotifier(null);

  @override
  bool get isSupported => _engine.isSupported;
  @override
  SpeechEngineStatus? get engineStatus => _engineStatus;
  @override
  int get downloadBytes => _engine.downloadBytes;
  @override
  double? get installProgress => _installProgress;
  @override
  SpeechSetupFailure? get installError => _installError;
  @override
  VoicePhase get phase => _phase;
  @override
  String get heard => _heard;
  @override
  String get message => _message;
  @override
  Track? get track => _track;
  @override
  List<Track> get choices => List.unmodifiable(_choices);

  @override
  void notifyListeners() {
    if (!_disposed) super.notifyListeners();
  }

  // ---- setup ---------------------------------------------------------------

  Future<void> _refreshStatus() async {
    if (!_engine.isSupported) return;
    try {
      _engineStatus = await _engine.status();
    } catch (_) {
      _engineStatus = SpeechEngineStatus.notInstalled;
    }
    notifyListeners();
  }

  @override
  Future<void> install() {
    final running = _installDone;
    if (running != null) return running.future;
    final done = _installDone = Completer<void>();
    _installProgress = 0;
    _installError = null;
    notifyListeners();
    _installing = _engine.install().listen(
      (progress) {
        _installProgress = progress.clamp(0.0, 1.0);
        notifyListeners();
      },
      onError: (Object error) {
        _installError = error is SpeechSetupError
            ? error.reason
            : SpeechSetupFailure.damagedDownload;
        unawaited(_endInstall());
      },
      onDone: () => unawaited(_endInstall()),
      cancelOnError: true,
    );
    return done.future;
  }

  Future<void> _endInstall() async {
    final done = _installDone;
    if (done == null) return;
    _installDone = null;
    _installing = null;
    await _refreshStatus();
    _installProgress = null;
    if (_engineStatus == SpeechEngineStatus.ready) _prepareNames();
    notifyListeners();
    done.complete();
  }

  @override
  void cancelInstall() {
    final running = _installing;
    if (running == null) return;
    _drop(running);
    unawaited(_endInstall());
  }

  /// Cancels a download. It may still fail while stopping, which is no
  /// longer of interest and must not count as a crash.
  void _drop(StreamSubscription<double> download) =>
      unawaited(download.cancel().catchError((Object _) {}));

  @override
  Future<void> uninstall() async {
    cancelInstall();
    close();
    await _index.clear();
    await _engine.uninstall();
    await _refreshStatus();
  }

  @override
  Future<void> openMicrophoneSettings() => _engine.openMicrophoneSettings();

  /// Gets the popular names ready, in the background. Never at app start:
  /// only after voice was set up or is being used.
  void _prepareNames() =>
      unawaited(_index.ensure(_executor.languages).catchError((Object _) {}));

  // ---- one request ---------------------------------------------------------

  /// Ends whatever the current request is doing and frees the microphone.
  int _stop() {
    _timer?.cancel();
    _timer = null;
    final listening = _listening;
    _listening = null;
    final errors = _playErrors;
    _playErrors = null;
    if (errors != null) unawaited(errors.cancel());
    if (listening != null) unawaited(listening.cancel());
    _player.setDucked(false);
    level.value = 0;
    return ++_request;
  }

  void _show(VoicePhase phase, [String message = '']) {
    _phase = phase;
    _message = message;
    notifyListeners();
  }

  @override
  Future<void> start() async {
    if (!_engine.isSupported) return;
    // "The first one" is said while the choices are still up.
    final request = _stop();
    _heard = '';
    _track = null;
    _others = const [];
    _show(VoicePhase.preparing);
    try {
      _engineStatus = await _engine.status();
      if (request != _request) return;
      if (_engineStatus != SpeechEngineStatus.ready) {
        _choices = const [];
        return _show(VoicePhase.idle);
      }
      _prepareNames();
      final allowed = await _engine.ensureMicrophone();
      if (request != _request) return;
      if (!allowed) return _show(VoicePhase.microphoneBlocked);

      _player.setDucked(true);
      _giveUpAfter(preparingTimeout);
      _listening = _engine.listen(hints: _hints()).listen(
        (event) => _onSpeech(request, event),
        onError: (Object _) => _fail(request),
        onDone: () => _fail(request),
      );
    } catch (_) {
      _fail(request);
    }
  }

  void _giveUpAfter(Duration time) {
    _timer?.cancel();
    _timer = Timer(time, () {
      _stop();
      _show(VoicePhase.notUnderstood, _notCaught);
    });
  }

  /// The first sound from the engine: the microphone is open.
  void _opened() {
    if (_phase != VoicePhase.preparing) return;
    _giveUpAfter(listeningTimeout);
    _show(VoicePhase.listening);
  }

  void _fail(int request) {
    if (request != _request) return;
    _stop();
    _show(VoicePhase.failed, 'Voice stopped working. Try again.');
  }

  void _onSpeech(int request, SpeechEvent event) {
    if (request != _request) return;
    switch (event) {
      case SpeechLevel(level: final value):
        _opened();
        level.value = value.clamp(0.0, 1.0);
      case SpeechPartial(:final text):
        _opened();
        _heard = text;
        _show(VoicePhase.hearing);
      case SpeechFinal(:final text):
        final next = _stop();
        _heard = text.trim();
        unawaited(_handle(next, _heard));
      case SpeechFailure(:final reason):
        _stop();
        switch (reason) {
          case SpeechFailureReason.microphoneBlocked:
            _show(VoicePhase.microphoneBlocked);
          case SpeechFailureReason.microphoneBusy:
            _show(VoicePhase.microphoneBusy);
          case SpeechFailureReason.engine:
            _show(VoicePhase.failed, 'Voice stopped working. Try again.');
        }
    }
  }

  Future<void> _handle(int request, String text) async {
    final intent = parseIntent(text);
    if (_choices.isNotEmpty) {
      final said = text.toLowerCase().replaceAll(RegExp(r'[^a-z ]'), '').trim();
      if (_choices.length == 1 && _yes.contains(said)) {
        return choose(_choices.single);
      }
      if (intent is ChooseIntent && intent.index < _choices.length) {
        return choose(_choices[intent.index]);
      }
      if (intent is ChooseIntent || intent is UnknownIntent) {
        return _offer(_choices);
      }
    }
    _choices = const [];
    if (text.isEmpty) {
      return _show(VoicePhase.notUnderstood, "I didn't hear anything");
    }

    _show(VoicePhase.finding);
    bool stale() => request != _request;
    try {
      final outcome = await _executor
          .run(intent, stale)
          .timeout(findingTimeout);
      if (!stale()) _finish(outcome);
    } on TimeoutException {
      if (stale()) return;
      _stop();
      _show(VoicePhase.offline, _slow);
    } catch (_) {
      // The error is not logged: it could hold what was said.
      if (stale()) return;
      _show(VoicePhase.failed, "That didn't work. Try again.");
    }
  }

  void _finish(VoiceOutcome outcome) {
    switch (outcome) {
      case VoiceDone():
        _track = outcome.track;
        _others = outcome.others;
        _show(VoicePhase.done, outcome.message);
        _closeAfter(doneFor);
        if (outcome.started) _watchPlayback();
      case VoiceChoose(:final choices):
        _offer(choices);
      case VoiceNotUnderstood(:final message):
        _show(VoicePhase.notUnderstood, message);
      case VoiceOffline():
        _show(VoicePhase.offline, _noInternet);
      case VoiceOpen(destination: final page):
        close();
        destination.value = page;
      case VoiceClose():
        close();
    }
  }

  void _offer(List<Track> songs) {
    _choices = songs;
    _track = null;
    _show(VoicePhase.choosing, songs.length == 1 ? _thisOne : _whichOne);
    _closeAfter(choosingFor);
  }

  /// "Playing X" stops being true when the song cannot be loaded.
  void _watchPlayback() {
    _playErrors = _player.errors.listen((_) {
      _stop();
      _track = null;
      _others = const [];
      _show(VoicePhase.offline, _notPlayed);
    });
  }

  @override
  Future<void> choose(Track track) async {
    _stop();
    final others = [
      for (final t in _choices)
        if (t.id != track.id) t,
    ];
    _choices = const [];
    _finish(_executor.playSong(track, others: others));
  }

  @override
  Future<void> reject() async {
    final others = _others;
    if (others.isEmpty) return start();
    _stop();
    _others = const [];
    _offer(others);
  }

  @override
  void close() {
    _stop();
    _heard = '';
    _track = null;
    _choices = const [];
    _others = const [];
    _show(VoicePhase.idle);
  }

  /// Names from the library that the engine should expect.
  List<String> _hints() {
    final own = [
      ..._library.liked,
      ..._library.recent,
      for (final p in _library.playlists) ...p.tracks,
    ];
    final names = <String>{
      for (final p in _library.playlists) p.name,
      for (final a in _library.followedArtists) a.name,
      for (final t in own) t.title,
      for (final t in own) ...creditedNames(t),
      if (_localAudio?.hasPermission ?? false)
        for (final t in _localAudio!.rawTracks) t.title,
    };
    return names.take(_maxHints).toList();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    final running = _installing;
    if (running != null) _drop(running);
    _stop();
    _index.dispose();
    _disposed = true;
    unawaited(_engine.dispose().catchError((Object _) {}));
    level.dispose();
    destination.dispose();
    super.dispose();
  }
}
