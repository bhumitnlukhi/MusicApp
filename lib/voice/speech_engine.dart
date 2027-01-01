/// Turns speech into text on the phone. Audio never leaves the device and is
/// never written to disk.
abstract class SpeechEngine {
  /// False where there is no voice engine (iPhone for now). The app then shows
  /// no microphone button at all.
  bool get isSupported;

  /// Size of the one-time download in bytes, for the setup screen.
  int get downloadBytes;

  Future<SpeechEngineStatus> status();

  /// Downloads the speech model, checks it, and runs the self-test. Emits
  /// 0..1. Ends normally when voice is ready, or with a [SpeechSetupError].
  /// Cancelling the subscription stops the download.
  Stream<double> install();

  /// Removes the downloaded model.
  Future<void> uninstall();

  /// Asks for the microphone when needed. False when it is not allowed.
  Future<bool> ensureMicrophone();

  /// Opens the system page where the microphone can be allowed again.
  Future<void> openMicrophoneSettings();

  /// Listens to one request. [hints] are names worth recognizing, such as
  /// songs in the library. The stream ends after one [SpeechFinal] or
  /// [SpeechFailure]. Cancelling it frees the microphone at once.
  Stream<SpeechEvent> listen({List<String> hints = const []});

  Future<void> dispose();
}

enum SpeechEngineStatus {
  /// The model is not on this phone yet.
  notInstalled,
  ready,

  /// The self-test gave no usable answer on this phone.
  failedSelfTest,
}

sealed class SpeechEvent {
  const SpeechEvent();
}

/// Loudness 0..1, about 20 times a second, for the ribbon.
class SpeechLevel extends SpeechEvent {
  const SpeechLevel(this.level);
  final double level;
}

/// Text so far. The last words can still change.
class SpeechPartial extends SpeechEvent {
  const SpeechPartial(this.text);
  final String text;
}

/// What was said. Empty when nobody spoke.
class SpeechFinal extends SpeechEvent {
  const SpeechFinal(this.text);
  final String text;
}

class SpeechFailure extends SpeechEvent {
  const SpeechFailure(this.reason);
  final SpeechFailureReason reason;
}

enum SpeechFailureReason {
  microphoneBlocked,

  /// A call or another app is using the microphone.
  microphoneBusy,
  engine,
}

class SpeechSetupError implements Exception {
  const SpeechSetupError(this.reason);
  final SpeechSetupFailure reason;
}

enum SpeechSetupFailure { noInternet, noSpace, damagedDownload, selfTest }
