import 'dart:async';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

/// One recognizer. Calls are answered in the order they are made.
abstract class SpeechDecoder {
  /// The words so far, each time they change.
  Stream<String> get partials;

  /// Loads the model. Throws when it cannot.
  Future<void> load();

  /// Forgets the last request.
  void begin();
  void add(Float32List samples, {int sampleRate = 16000});

  /// The final words of this request.
  Future<String> finish();
  Future<void> close();
}

/// Silence added at the end, or the model keeps the last words to itself.
const _tailSeconds = 1.6;

/// sherpa-onnx in its own isolate, so recognition never blocks the screen.
class SherpaDecoder implements SpeechDecoder {
  SherpaDecoder(this.folder, {this.libraryPath});

  /// Holds encoder.onnx, decoder.onnx, joiner.onnx and tokens.txt.
  final String folder;

  /// Where the native libraries are. Only tests on a computer need it.
  final String? libraryPath;

  final _partials = StreamController<String>.broadcast();
  final _loaded = Completer<void>();
  final _port = ReceivePort();
  Completer<String>? _final;
  SendPort? _worker;
  bool _dead = false;
  int _request = 0;

  @override
  Stream<String> get partials => _partials.stream;

  @override
  Future<void> load() async {
    _port.listen(_onMessage);
    await Isolate.spawn(
      _work,
      (_port.sendPort, folder, libraryPath),
      onError: _port.sendPort,
      onExit: _port.sendPort,
    );
    await _loaded.future;
  }

  void _onMessage(Object? message) {
    switch (message) {
      case SendPort port:
        _worker = port;
      case 'loaded':
        _loaded.complete();
      // Words of an earlier request can still be on the way.
      case ('partial', int request, String text):
        if (request == _request) _partials.add(text);
      case ('final', String text):
        _final?.complete(text);
        _final = null;
      // An error is a list, and exit is null.
      default:
        _fail();
    }
  }

  void _fail() {
    if (_dead) return;
    _dead = true;
    final error = StateError('speech recognizer stopped');
    if (!_loaded.isCompleted) _loaded.completeError(error);
    _final?.completeError(error);
    _final = null;
    _partials.addError(error);
    _port.close();
  }

  @override
  void begin() => _worker?.send(++_request);

  @override
  void add(Float32List samples, {int sampleRate = 16000}) =>
      _worker?.send((samples, sampleRate));

  @override
  Future<String> finish() {
    if (_dead) return Future.error(StateError('speech recognizer stopped'));
    final result = _final = Completer<String>();
    _worker?.send('finish');
    return result.future;
  }

  @override
  Future<void> close() async {
    _worker?.send('close');
    _worker = null;
    if (!_dead) {
      _dead = true;
      _port.close();
    }
    await _partials.close();
  }

  static void _work((SendPort, String, String?) start) {
    final (main, folder, libraryPath) = start;
    final inbox = ReceivePort();
    main.send(inbox.sendPort);

    sherpa.initBindings(libraryPath);
    final recognizer = sherpa.OnlineRecognizer(
      sherpa.OnlineRecognizerConfig(
        model: sherpa.OnlineModelConfig(
          transducer: sherpa.OnlineTransducerModelConfig(
            encoder: '$folder/encoder.onnx',
            decoder: '$folder/decoder.onnx',
            joiner: '$folder/joiner.onnx',
          ),
          tokens: '$folder/tokens.txt',
          numThreads: 2,
          debug: false,
        ),
        // The app decides when speech ends (SpeechEndpoint).
        enableEndpoint: false,
      ),
    );
    main.send('loaded');

    sherpa.OnlineStream? stream;
    var text = '';
    var rate = 16000;
    var request = 0;

    String decode(sherpa.OnlineStream current) {
      while (recognizer.isReady(current)) {
        recognizer.decode(current);
      }
      return recognizer.getResult(current).text.trim();
    }

    inbox.listen((message) {
      switch (message) {
        case int next:
          request = next;
          stream?.free();
          stream = recognizer.createStream();
          text = '';
        case (Float32List samples, int sampleRate):
          final current = stream;
          if (current == null) return;
          rate = sampleRate;
          current.acceptWaveform(samples: samples, sampleRate: sampleRate);
          final next = decode(current);
          if (next != text) {
            text = next;
            main.send(('partial', request, text));
          }
        case 'finish':
          final current = stream;
          if (current == null) {
            main.send(('final', ''));
            return;
          }
          current.acceptWaveform(
            samples: Float32List((rate * _tailSeconds).round()),
            sampleRate: rate,
          );
          current.inputFinished();
          main.send(('final', decode(current)));
          current.free();
          stream = null;
        case 'close':
          stream?.free();
          recognizer.free();
          inbox.close();
      }
    });
  }
}
