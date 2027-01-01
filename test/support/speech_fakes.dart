import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:music_app/voice/sherpa_decoder.dart';
import 'package:music_app/voice/speech_model.dart';
import 'package:music_app/voice/speech_platform.dart';
import 'package:music_app/voice/speech_transport.dart';

class FakeSpeechPlatform implements SpeechPlatform {
  FakeSpeechPlatform(this.folder);

  final Directory folder;
  int free = 1 << 40;
  bool allowed = true;

  /// The microphone of the newest request.
  StreamController<Uint8List>? mic;
  bool recording = false;

  @override
  Future<bool> requestMicrophone() async => allowed;
  @override
  Future<void> openSettings() async {}
  @override
  Future<String> modelDirectory() async => folder.path;
  @override
  Future<int> freeBytes() async => free;

  @override
  Stream<Uint8List> microphone() {
    final controller = StreamController<Uint8List>(
      onListen: () => recording = true,
      onCancel: () => recording = false,
    );
    mic = controller;
    return controller.stream;
  }
}

/// 50 ms of a square wave, loud enough to count as speech, or silence.
Uint8List speechChunk({required bool loud}) {
  final data = ByteData(1600);
  if (loud) {
    for (var i = 0; i < 800; i++) {
      data.setInt16(i * 2, i.isEven ? 6000 : -6000, Endian.little);
    }
  }
  return data.buffer.asUint8List();
}

class FakeDecoder implements SpeechDecoder {
  final _partials = StreamController<String>.broadcast(sync: true);
  String result = '';
  bool failToLoad = false;
  bool closed = false;

  void say(String words) => _partials.add(words);

  @override
  Stream<String> get partials => _partials.stream;
  @override
  Future<void> load() async {
    if (failToLoad) throw StateError('no');
  }

  @override
  void begin() {}
  @override
  void add(Float32List samples, {int sampleRate = 16000}) {}
  @override
  Future<String> finish() async => result;
  @override
  Future<void> close() async => closed = true;
}

/// Serves [files] by URL, and can break off or ignore a resume.
class FakeTransport implements SpeechTransport {
  FakeTransport(this.files);

  final Map<String, List<int>> files;

  /// Stop after this many bytes of the next download.
  int? cutAfter;
  bool offline = false;
  bool ignoreRange = false;
  final starts = <int>[];

  @override
  Future<SpeechDownload> open(Uri url, {int from = 0}) async {
    if (offline) throw const SocketException('offline');
    starts.add(from);
    final resumed = from > 0 && !ignoreRange;
    var bytes = files[url.toString()]!.sublist(resumed ? from : 0);
    final cut = cutAfter;
    cutAfter = null;
    if (cut != null) bytes = bytes.sublist(0, cut);
    return SpeechDownload(
      Stream.fromIterable([
        for (var i = 0; i < bytes.length; i += 100)
          bytes.sublist(i, (i + 100).clamp(0, bytes.length)),
      ]),
      resumed: resumed,
    );
  }
}

/// A 16 bit mono WAV of silence.
List<int> _clip() {
  final data = Uint8List(44 + 3200);
  ByteData.sublistView(data).setUint32(24, 16000, Endian.little);
  return data;
}

final fakeSpeechFiles = <String, List<int>>{
  'https://x/model': List.generate(1000, (i) => i % 251),
  'https://x/clip': _clip(),
};

SpeechModel fakeSpeechModel() => SpeechModel(
  id: 'fake',
  selfTestWords: 'ask what you can do',
  files: [
    for (final (name, url) in [
      ('encoder.onnx', 'https://x/model'),
      ('selftest.wav', 'https://x/clip'),
    ])
      SpeechModelFile(
        name,
        url,
        fakeSpeechFiles[url]!.length,
        sha256.convert(fakeSpeechFiles[url]!).toString(),
      ),
  ],
);
