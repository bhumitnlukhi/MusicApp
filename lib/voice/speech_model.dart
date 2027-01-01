/// One file of the speech model.
class SpeechModelFile {
  const SpeechModelFile(this.name, this.url, this.bytes, this.sha256);

  /// Name on the phone.
  final String name;
  final String url;
  final int bytes;
  final String sha256;
}

/// Everything downloaded at voice setup.
class SpeechModel {
  const SpeechModel({
    required this.id,
    required this.files,
    required this.selfTestWords,
  });

  /// Also the folder name, so a new model never mixes with an old one.
  final String id;
  final List<SpeechModelFile> files;

  /// What is said in `selftest.wav`.
  final String selfTestWords;

  int get bytes => files.fold(0, (sum, file) => sum + file.bytes);
}

// Pinned to one revision, so the checksums stay true.
const _base =
    'https://huggingface.co/csukuangfj/'
    'sherpa-onnx-streaming-zipformer-en-kroko-2025-08-06/resolve/'
    '572aaf4e2e0c603c3fc2a574d096e755a178faa1';

/// Kroko English community model, CC-BY-SA, from Banafo
/// (https://huggingface.co/Banafo/Kroko-ASR). The app must credit it.
const krokoEnglishModel = SpeechModel(
  id: 'kroko-en-2025-08-06',
  selfTestWords:
      'ask not what your country can do for you '
      'ask what you can do for your country',
  files: [
    SpeechModelFile(
      'encoder.onnx',
      '$_base/encoder.onnx',
      70092599,
      'd4881c57449d581e0770fd53fa66c2fdc6cd167d92ece7c715e603defc96d9d4',
    ),
    SpeechModelFile(
      'decoder.onnx',
      '$_base/decoder.onnx',
      617488,
      '455ba38466fce8d5a57e7db68a323b684079ca4d9e1dd93a740d9b2429aae3b1',
    ),
    SpeechModelFile(
      'joiner.onnx',
      '$_base/joiner.onnx',
      336817,
      'd406f616736350e2a7df3e39398b78eb2fc1a2ca6973a19d3853fa3227e25b52',
    ),
    SpeechModelFile(
      'tokens.txt',
      '$_base/tokens.txt',
      6310,
      '396dbeb5f4858875690716084f54e90d339679d0ba3e6b5b584f3d7589254d2d',
    ),
    SpeechModelFile(
      'selftest.wav',
      '$_base/test_wavs/0.wav',
      184608,
      '148b936b43ce7c546a866e64da059f0458aee2d65e617f16e9d94f06e8d99ed6',
    ),
  ],
);
