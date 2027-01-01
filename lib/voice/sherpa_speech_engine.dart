import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/services.dart';

import 'sherpa_decoder.dart';
import 'speech_endpoint.dart';
import 'speech_engine.dart';
import 'speech_model.dart';
import 'speech_model_store.dart';
import 'speech_platform.dart';
import 'speech_transport.dart';

/// On-device recognition with sherpa-onnx. Android only.
class SherpaSpeechEngine implements SpeechEngine {
  /// Creating one does no work. The arguments are for tests.
  SherpaSpeechEngine({
    SpeechPlatform? platform,
    SpeechTransport? transport,
    SpeechDecoder Function(String folder)? decoder,
    SpeechModel model = krokoEnglishModel,
    bool? supported,
    this.keepLoaded = const Duration(minutes: 2),
  }) : _platform = platform ?? ChannelSpeechPlatform(),
       _transport = transport,
       _newDecoder = decoder ?? SherpaDecoder.new,
       _model = model,
       isSupported = supported ?? Platform.isAndroid;

  /// The model stays in memory this long after the last use.
  final Duration keepLoaded;

  final SpeechPlatform _platform;
  final SpeechTransport? _transport;
  final SpeechDecoder Function(String folder) _newDecoder;
  final SpeechModel _model;

  late final SpeechModelStore _store = SpeechModelStore(
    _model,
    _platform,
    _transport ?? DioSpeechTransport(),
  );

  Future<SpeechDecoder>? _decoder;
  Timer? _unload;

  /// Ends the request that is running, if any.
  Future<void> Function()? _stop;

  @override
  final bool isSupported;

  @override
  int get downloadBytes => _model.bytes;

  @override
  Future<SpeechEngineStatus> status() async =>
      isSupported ? _store.status() : SpeechEngineStatus.notInstalled;

  @override
  Stream<double> install() async* {
    if (!isSupported) {
      throw const SpeechSetupError(SpeechSetupFailure.selfTest);
    }
    await _release();
    await for (final done in _store.download()) {
      yield done * 0.95;
    }
    final passed = await _selfTest();
    await _store.saveStatus(
      passed ? SpeechEngineStatus.ready : SpeechEngineStatus.failedSelfTest,
    );
    if (!passed) {
      await _release();
      throw const SpeechSetupError(SpeechSetupFailure.selfTest);
    }
    // The self-test loaded the model.
    _unloadLater();
    yield 1;
  }

  /// Some chips load the model and then hear nothing (sherpa-onnx issue
  /// 3845), so a known clip must come back with most of its words.
  Future<bool> _selfTest() async {
    try {
      final folder = await _store.directory();
      final clip = await File('${folder.path}/selftest.wav').readAsBytes();
      // A plain 16 bit mono WAV with the usual 44 byte header.
      final rate = ByteData.sublistView(clip).getUint32(24, Endian.little);
      final decoder = await _loaded();
      decoder.begin();
      decoder.add(
        speechSamples(Uint8List.sublistView(clip, 44)),
        sampleRate: rate,
      );
      final heard = await decoder.finish().timeout(const Duration(seconds: 30));
      return speechWordsMatch(heard, _model.selfTestWords) >= 0.7;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<void> uninstall() async {
    await _stop?.call();
    await _release();
    if (isSupported) await _store.delete();
  }

  @override
  Future<bool> ensureMicrophone() async {
    if (!isSupported) return false;
    try {
      return await _platform.requestMicrophone();
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> openMicrophoneSettings() async {
    if (!isSupported) return;
    try {
      await _platform.openSettings();
    } on PlatformException {
      // No settings page to show.
    }
  }

  /// [hints] are not used: biasing gained nothing with this model in tests,
  /// and lost some song names in noise.
  @override
  Stream<SpeechEvent> listen({List<String> hints = const []}) {
    final events = StreamController<SpeechEvent>();
    final endpoint = SpeechEndpoint();
    SpeechDecoder? decoder;
    StreamSubscription<Uint8List>? microphone;
    StreamSubscription<String>? partials;
    var text = '';
    var over = false;

    // Frees the microphone first, whatever else happens.
    Future<void> stop() async {
      over = true;
      final recording = microphone;
      microphone = null;
      await recording?.cancel();
      await partials?.cancel();
      partials = null;
    }

    Future<void> end(SpeechEvent last) async {
      if (over) return;
      await stop();
      if (!events.isClosed) {
        events.add(last);
        unawaited(events.close());
      }
      _unloadLater();
    }

    Future<void> finish() async {
      if (over) return;
      over = true;
      final recording = microphone;
      microphone = null;
      await recording?.cancel();
      SpeechEvent result;
      try {
        result = SpeechFinal(
          await decoder!.finish().timeout(const Duration(seconds: 10)),
        );
      } catch (_) {
        unawaited(_release());
        result = const SpeechFailure(SpeechFailureReason.engine);
      }
      // Cancelled while the last words were being worked out.
      if (events.isClosed) return;
      await partials?.cancel();
      events.add(result);
      unawaited(events.close());
      _unloadLater();
    }

    Future<void> start() async {
      // One request at a time: the new one ends the old one.
      final previous = _stop;
      _stop = () => end(const SpeechFinal(''));
      await previous?.call();
      if (over) return;
      try {
        if (await status() != SpeechEngineStatus.ready) {
          return await end(const SpeechFailure(SpeechFailureReason.engine));
        }
        // Cancelled while checking: do not load the model for nothing.
        if (over) return;
        decoder = await _loaded();
      } catch (_) {
        unawaited(_release());
        return end(const SpeechFailure(SpeechFailureReason.engine));
      }
      // Cancelled while loading. Loading stopped the unload timer.
      if (over) return _unloadLater();

      decoder!.begin();
      partials = decoder!.partials.listen(
        (words) {
          text = words;
          if (!over && words.isNotEmpty) events.add(SpeechPartial(words));
        },
        onError: (Object _) {
          unawaited(_release());
          end(const SpeechFailure(SpeechFailureReason.engine));
        },
      );
      microphone = _platform.microphone().listen(
        (chunk) {
          if (over) return;
          final samples = speechSamples(chunk);
          final rms = speechRms(samples);
          events.add(SpeechLevel(speechLevel(rms)));
          decoder!.add(samples);
          final length = Duration(
            microseconds: samples.length * 1000000 ~/ 16000,
          );
          if (endpoint.add(rms, length, text)) finish();
        },
        onError: (Object error) => end(SpeechFailure(speechFailureOf(error))),
        // Android stopped recording because the app left the screen.
        onDone: () => end(const SpeechFinal('')),
      );
    }

    events.onListen = start;
    events.onCancel = () async {
      await stop();
      _unloadLater();
    };
    return events.stream;
  }

  Future<SpeechDecoder> _loaded() async {
    _unload?.cancel();
    return _decoder ??= () async {
      final folder = await _store.directory();
      final decoder = _newDecoder(folder.path);
      try {
        await decoder.load().timeout(const Duration(seconds: 30));
      } catch (_) {
        await decoder.close();
        rethrow;
      }
      return decoder;
    }();
  }

  void _unloadLater() {
    _unload?.cancel();
    _unload = Timer(keepLoaded, _release);
  }

  Future<void> _release() async {
    _unload?.cancel();
    final loading = _decoder;
    _decoder = null;
    if (loading == null) return;
    try {
      await (await loading).close();
    } catch (_) {
      // It never loaded.
    }
  }

  @override
  Future<void> dispose() async {
    await _stop?.call();
    await _release();
  }
}

SpeechFailureReason speechFailureOf(Object error) =>
    switch (error is PlatformException ? error.code : null) {
      'blocked' => SpeechFailureReason.microphoneBlocked,
      'busy' => SpeechFailureReason.microphoneBusy,
      _ => SpeechFailureReason.engine,
    };

/// Share of [expected] words found in [heard], 0..1.
double speechWordsMatch(String heard, String expected) {
  List<String> words(String text) => text
      .toLowerCase()
      .split(RegExp('[^a-z]+'))
      .where((word) => word.isNotEmpty)
      .toList();
  final said = words(heard);
  final wanted = words(expected);
  if (wanted.isEmpty) return 0;
  var found = 0;
  for (final word in wanted) {
    if (said.remove(word)) found++;
  }
  return found / wanted.length;
}
