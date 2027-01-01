@Timeout(Duration(minutes: 5))
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/voice/sherpa_decoder.dart';
import 'package:music_app/voice/sherpa_speech_engine.dart';
import 'package:music_app/voice/speech_endpoint.dart';
import 'package:music_app/voice/speech_model.dart';

/// Runs the real recognizer on this computer. Skipped unless both are set:
///   SPEECH_MODEL_DIR  the downloaded model files, with test_wavs/0.wav
///   SHERPA_LIB_DIR    a folder holding sherpa_onnx_macos/ from pub
void main() {
  final models = Platform.environment['SPEECH_MODEL_DIR'];
  final library = Platform.environment['SHERPA_LIB_DIR'];
  final skip = models == null || library == null
      ? 'no speech model on this computer'
      : false;

  test('the self-test clip is heard', () async {
    final decoder = SherpaDecoder(models!, libraryPath: library);
    await decoder.load();
    final clip = File('$models/test_wavs/0.wav').readAsBytesSync();

    decoder.begin();
    decoder.add(
      speechSamples(Uint8List.sublistView(clip, 44)),
      sampleRate: ByteData.sublistView(clip).getUint32(24, Endian.little),
    );
    final heard = await decoder.finish();
    await decoder.close();

    expect(
      speechWordsMatch(heard, krokoEnglishModel.selfTestWords),
      greaterThanOrEqualTo(0.9),
    );
  }, skip: skip);
}
