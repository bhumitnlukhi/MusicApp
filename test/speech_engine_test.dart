import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/voice/sherpa_speech_engine.dart';
import 'package:music_app/voice/speech_engine.dart';

import 'support/speech_fakes.dart';

void main() {
  late Directory folder;
  late FakeSpeechPlatform platform;
  late FakeDecoder decoder;
  late SherpaSpeechEngine engine;

  SherpaSpeechEngine build({
    bool supported = true,
    Duration keepLoaded = const Duration(minutes: 2),
  }) => SherpaSpeechEngine(
    keepLoaded: keepLoaded,
    platform: platform,
    transport: FakeTransport(fakeSpeechFiles),
    decoder: (_) => decoder,
    model: fakeSpeechModel(),
    supported: supported,
  );

  setUp(() {
    folder = Directory.systemTemp.createTempSync('speech');
    platform = FakeSpeechPlatform(Directory('${folder.path}/voice'));
    decoder = FakeDecoder()..result = 'Ask what you can do.';
    engine = build();
  });
  tearDown(() async {
    await engine.dispose();
    folder.deleteSync(recursive: true);
  });

  /// Lets file reads and stream events happen.
  Future<void> settle() => Future.delayed(const Duration(milliseconds: 50));

  /// Starts a request and waits until the microphone records.
  Future<(List<SpeechEvent>, Future<void>, StreamSubscription<SpeechEvent>)>
  listen() async {
    final events = <SpeechEvent>[];
    final done = Completer<void>();
    final subscription = engine.listen().listen(
      events.add,
      onDone: done.complete,
    );
    await settle();
    return (events, done.future, subscription);
  }

  Future<void> install() async {
    await engine.install().drain<void>();
    decoder.result = 'next song';
  }

  test('installs and passes the self-test', () async {
    final progress = await engine.install().toList();

    expect(progress.last, 1);
    expect(await engine.status(), SpeechEngineStatus.ready);
    await engine.uninstall();
    expect(await engine.status(), SpeechEngineStatus.notInstalled);
    expect(decoder.closed, isTrue);
  });

  test('a recognizer that hears nothing fails the self-test', () async {
    decoder.result = '';

    await expectLater(
      engine.install().drain<void>(),
      throwsA(
        isA<SpeechSetupError>().having(
          (e) => e.reason,
          'reason',
          SpeechSetupFailure.selfTest,
        ),
      ),
    );
    expect(await engine.status(), SpeechEngineStatus.failedSelfTest);
  });

  test('the model is freed some time after setup', () async {
    engine = build(keepLoaded: const Duration(milliseconds: 100));
    await engine.install().drain<void>();
    expect(decoder.closed, isFalse);

    await Future<void>.delayed(const Duration(milliseconds: 200));

    expect(decoder.closed, isTrue);
  });

  test('a cancel while checking leaves no model in memory', () async {
    engine = build(keepLoaded: const Duration(milliseconds: 100));
    await install();
    await Future<void>.delayed(const Duration(milliseconds: 200));
    decoder = FakeDecoder();

    // Cancelled before the status check has answered.
    await engine.listen().listen((_) {}).cancel();
    await Future<void>.delayed(const Duration(milliseconds: 300));

    expect(platform.recording, isFalse);
    expect(platform.mic, isNull);
  });

  test('one request: levels, partial words, final words', () async {
    await install();
    final (events, done, _) = await listen();
    for (var i = 0; i < 10; i++) {
      platform.mic!.add(speechChunk(loud: true));
    }
    await settle();
    decoder.say('next');
    for (var i = 0; i < 21; i++) {
      platform.mic!.add(speechChunk(loud: false));
    }
    await done;

    expect(events.whereType<SpeechLevel>(), hasLength(greaterThan(25)));
    expect(events.whereType<SpeechPartial>().single.text, 'next');
    expect((events.last as SpeechFinal).text, 'next song');
    expect(platform.recording, isFalse);
  });

  test('cancelling frees the microphone', () async {
    await install();
    final (_, _, subscription) = await listen();
    expect(platform.recording, isTrue);

    await subscription.cancel();

    expect(platform.recording, isFalse);
  });

  test('a new request ends the one before', () async {
    await install();
    final (first, firstDone, _) = await listen();
    final (_, _, second) = await listen();
    await firstDone;

    expect((first.last as SpeechFinal).text, '');
    expect(platform.recording, isTrue);
    await second.cancel();
  });

  test('a busy microphone is reported and freed', () async {
    await install();
    final (events, done, _) = await listen();

    platform.mic!.addError(PlatformException(code: 'busy'));
    await done;

    expect(
      (events.single as SpeechFailure).reason,
      SpeechFailureReason.microphoneBusy,
    );
    expect(platform.recording, isFalse);
  });

  test('going to the background ends the request', () async {
    await install();
    final (events, done, _) = await listen();

    await platform.mic!.close();
    await done;

    expect((events.single as SpeechFinal).text, '');
  });

  test('a model that does not load is an engine failure', () async {
    await install();
    await engine.dispose();
    engine = build();
    decoder = FakeDecoder()..failToLoad = true;

    final (events, done, _) = await listen();
    await done;

    expect(
      (events.single as SpeechFailure).reason,
      SpeechFailureReason.engine,
    );
    expect(platform.recording, isFalse);
  });

  test('does nothing where voice is not supported', () async {
    engine = build(supported: false);

    expect(engine.isSupported, isFalse);
    expect(await engine.status(), SpeechEngineStatus.notInstalled);
    expect(await engine.ensureMicrophone(), isFalse);
    final (events, done, _) = await listen();
    await done;
    expect(events.single, isA<SpeechFailure>());
  });
}
