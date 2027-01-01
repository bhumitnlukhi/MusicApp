import 'package:flutter/foundation.dart';

import '../data/models.dart';
import 'speech_engine.dart';

/// What the voice sheet shows.
enum VoicePhase {
  /// Closed.
  idle,

  /// A request is starting and the microphone is not open yet.
  preparing,

  /// Microphone open, nothing heard yet.
  listening,

  /// Words are coming in, see [VoiceController.heard].
  hearing,

  /// Looking for the song, artist or playlist.
  finding,

  /// The request was carried out, see [VoiceController.message].
  done,

  /// Several songs fit, see [VoiceController.choices].
  choosing,
  notUnderstood,

  /// The request needs the internet and there is none.
  offline,
  microphoneBlocked,
  microphoneBusy,

  /// The engine failed while listening.
  failed,
}

/// Runs one spoken request at a time: listen, understand, act. The UI only
/// reads this state and calls these methods.
abstract class VoiceController extends ChangeNotifier {
  bool get isSupported;

  /// Null until the first check is finished.
  SpeechEngineStatus? get engineStatus;
  int get downloadBytes;

  /// 0..1 while the model downloads, otherwise null.
  double? get installProgress;
  SpeechSetupFailure? get installError;
  Future<void> install();
  void cancelInstall();
  Future<void> uninstall();

  VoicePhase get phase;

  /// What was heard so far.
  String get heard;

  /// Loudness 0..1. Separate from the controller, so the ribbon can move
  /// without rebuilding the sheet.
  ValueListenable<double> get level;

  /// One short sentence about what was done, for example "Playing Kesariya".
  String get message;

  /// The song that was started from its spoken name, if any. "Not this one"
  /// applies to it.
  Track? get track;

  /// Songs to choose from in [VoicePhase.choosing], best first.
  List<Track> get choices;

  /// Starts listening. Also used for "Say it again". Lowers the music until
  /// the request ends.
  Future<void> start();
  Future<void> choose(Track track);

  /// "Not this one": shows the other matches, or listens again.
  Future<void> reject();

  /// Closes the sheet and frees the microphone.
  void close();

  /// Set while a screen reader is in use: nothing closes by itself then.
  set screenReader(bool on);

  /// Screens the request wants to open ("open my library"). The UI clears it
  /// after navigating.
  ValueNotifier<VoiceDestination?> get destination;

  Future<void> openMicrophoneSettings();
}

/// Where a spoken request can take the listener.
sealed class VoiceDestination {
  const VoiceDestination();
}

class OpenHome extends VoiceDestination {
  const OpenHome();
}

class OpenLibrary extends VoiceDestination {
  const OpenLibrary();
}

class OpenLiked extends VoiceDestination {
  const OpenLiked();
}

class OpenPlayer extends VoiceDestination {
  const OpenPlayer();
}

class OpenLyrics extends VoiceDestination {
  const OpenLyrics();
}

class OpenQueue extends VoiceDestination {
  const OpenQueue();
}

class OpenSettings extends VoiceDestination {
  const OpenSettings();
}

class OpenSearch extends VoiceDestination {
  const OpenSearch(this.query);

  /// Empty opens the search page only.
  final String query;
}
