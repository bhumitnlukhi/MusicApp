import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/voice/sherpa_speech_engine.dart';
import 'package:music_app/voice/speech_endpoint.dart';
import 'package:music_app/voice/speech_engine.dart';

import 'support/speech_fakes.dart';

const _step = Duration(milliseconds: 50);

/// Seconds until the endpoint says stop.
double _run(double Function(double at) rms, String Function(double at) words) {
  final endpoint = SpeechEndpoint();
  var at = 0.0;
  while (at < 20) {
    at += 0.05;
    if (endpoint.add(rms(at), _step, words(at))) break;
  }
  return at;
}

void main() {
  test('gives up after 6 s of silence', () {
    expect(_run((_) => 0.002, (_) => ''), closeTo(6, 0.1));
  });

  test('ends 1 s after speech stops', () {
    final end = _run(
      (at) => at > 1 && at < 2 ? 0.2 : 0.002,
      (at) => at > 2.4 ? 'next song' : '',
    );
    expect(end, closeTo(3, 0.15));
  });

  test('a click is not speech', () {
    expect(
      _run((at) => at > 1 && at < 1.15 ? 0.3 : 0.002, (_) => ''),
      closeTo(6, 0.1),
    );
  });

  test('ends when the words stop changing in a noisy room', () {
    // Music that never stops: loudness jumps all the time.
    final end = _run(
      (at) => (at * 20).round().isEven ? 0.2 : 0.05,
      (at) => at > 1.5 ? 'pause' : '',
    );
    expect(end, closeTo(4.1, 0.15));
  });

  test('never listens longer than 12 s', () {
    // Speech has short dips, which keep the noise floor low.
    final end = _run(
      (at) => (at * 20).round() % 6 == 0 ? 0.01 : 0.2,
      (at) => 'word $at',
    );
    expect(end, closeTo(12, 0.1));
  });

  test('samples and levels', () {
    final loud = speechSamples(speechChunk(loud: true));
    expect(loud, hasLength(800));
    expect(speechRms(loud), closeTo(6000 / 32768, 0.0001));
    expect(speechLevel(0), 0);
    expect(speechLevel(1), 1);
    expect(speechLevel(speechRms(loud)), inInclusiveRange(0.5, 1));
  });

  test('native errors map to the contract', () {
    SpeechFailureReason of(String code) =>
        speechFailureOf(PlatformException(code: code));
    expect(of('blocked'), SpeechFailureReason.microphoneBlocked);
    expect(of('busy'), SpeechFailureReason.microphoneBusy);
    expect(of('error'), SpeechFailureReason.engine);
    expect(speechFailureOf(StateError('x')), SpeechFailureReason.engine);
  });

  test('self-test word match', () {
    expect(speechWordsMatch('Ask what you CAN do.', 'ask what you can do'), 1);
    expect(speechWordsMatch('', 'ask what you can do'), 0);
    expect(speechWordsMatch('ask you', 'ask what you can do'), 0.4);
  });
}
