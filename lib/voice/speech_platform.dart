import 'package:flutter/services.dart';

/// What the engine needs from Android (see VoiceMicrophone.kt).
abstract class SpeechPlatform {
  Future<bool> requestMicrophone();
  Future<void> openSettings();

  /// A private folder that Android never backs up.
  Future<String> modelDirectory();
  Future<int> freeBytes();

  /// 16 kHz mono PCM16, 50 ms a piece. Listening records, cancelling stops.
  /// Errors are [PlatformException]s with code blocked, busy or error.
  Stream<Uint8List> microphone();
}

class ChannelSpeechPlatform implements SpeechPlatform {
  static const _control = MethodChannel('melofy/voice/control');
  static const _events = EventChannel('melofy/voice/events');

  @override
  Future<bool> requestMicrophone() async =>
      await _control.invokeMethod<bool>('requestPermission') ?? false;

  @override
  Future<void> openSettings() => _control.invokeMethod('openSettings');

  @override
  Future<String> modelDirectory() async =>
      (await _control.invokeMethod<String>('modelDirectory'))!;

  @override
  Future<int> freeBytes() async =>
      (await _control.invokeMethod<int>('freeBytes'))!;

  @override
  Stream<Uint8List> microphone() =>
      _events.receiveBroadcastStream().map((chunk) => chunk as Uint8List);
}
