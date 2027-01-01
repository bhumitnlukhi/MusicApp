import 'dart:math';
import 'dart:typed_data';

/// PCM16 bytes as the -1..1 samples the recognizer reads.
Float32List speechSamples(Uint8List pcm) {
  final data = ByteData.sublistView(pcm);
  final samples = Float32List(pcm.length ~/ 2);
  for (var i = 0; i < samples.length; i++) {
    samples[i] = data.getInt16(i * 2, Endian.little) / 32768;
  }
  return samples;
}

double speechRms(Float32List samples) {
  if (samples.isEmpty) return 0;
  var sum = 0.0;
  for (final sample in samples) {
    sum += sample * sample;
  }
  return sqrt(sum / samples.length);
}

/// Loudness for the screen: -55 dB and below is 0, -10 dB and above is 1.
double speechLevel(double rms) {
  if (rms <= 0) return 0;
  return ((20 * log(rms) / ln10 + 55) / 45).clamp(0.0, 1.0);
}

/// Decides when the request is over, from loudness and from the words so far.
///
/// Time is counted in audio, not on the clock, so a slow phone cannot cut a
/// request short.
class SpeechEndpoint {
  static const _noSpeech = Duration(seconds: 6);
  static const _quietAfter = Duration(seconds: 1);
  static const _longest = Duration(seconds: 12);

  /// Ends a request in a noisy room, where it never gets quiet. The model
  /// returns words in steps of 1.3 s, so this is two steps without a new one.
  static const _sameWords = Duration(milliseconds: 2600);

  /// Loud audio this long counts as speech, so a single click does not.
  static const _speechNeeded = Duration(milliseconds: 250);

  static const _quietestSpeech = 0.012;

  Duration _elapsed = Duration.zero;
  Duration _loud = Duration.zero;
  Duration _quiet = Duration.zero;
  Duration _unchanged = Duration.zero;
  double _noise = 0.02;
  String _text = '';

  /// True when listening should stop. [text] is everything recognized so far.
  bool add(double rms, Duration length, String text) {
    _elapsed += length;
    // Follows the room: down at once, up slowly.
    _noise = min(rms, _noise * 1.01 + 0.00001);
    if (rms > max(_noise * 2.5, _quietestSpeech)) {
      _loud += length;
      _quiet = Duration.zero;
    } else {
      _quiet += length;
    }
    if (text != _text) {
      _text = text;
      _unchanged = Duration.zero;
    } else {
      _unchanged += length;
    }

    if (_elapsed >= _longest) return true;
    final spoke = _text.isNotEmpty || _loud >= _speechNeeded;
    if (!spoke) return _elapsed >= _noSpeech;
    if (_quiet >= _quietAfter) return true;
    if (_text.isNotEmpty) return _unchanged >= _sameWords;
    // Loud, but no words: noise.
    return _elapsed >= _noSpeech;
  }
}
