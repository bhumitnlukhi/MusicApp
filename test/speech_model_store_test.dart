import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/voice/speech_engine.dart';
import 'package:music_app/voice/speech_model.dart';
import 'package:music_app/voice/speech_model_store.dart';

import 'support/speech_fakes.dart';

void main() {
  late Directory folder;
  late FakeSpeechPlatform platform;
  late FakeTransport transport;
  late SpeechModelStore store;

  setUp(() {
    folder = Directory.systemTemp.createTempSync('speech');
    platform = FakeSpeechPlatform(folder);
    transport = FakeTransport(Map.of(fakeSpeechFiles));
    store = SpeechModelStore(fakeSpeechModel(), platform, transport);
  });
  tearDown(() => folder.deleteSync(recursive: true));

  Matcher setupError(SpeechSetupFailure reason) => throwsA(
    isA<SpeechSetupError>().having((e) => e.reason, 'reason', reason),
  );

  File file(String name) => File('${folder.path}/fake/$name');

  test('downloads, checks and reports progress up to 1', () async {
    final progress = await store.download().toList();

    expect(progress.last, 1);
    expect(progress, orderedEquals([...progress]..sort()));
    expect(file('encoder.onnx').lengthSync(), 1000);
    expect(file('encoder.onnx.part').existsSync(), isFalse);
    expect(await store.status(), SpeechEngineStatus.notInstalled);
    await store.saveStatus(SpeechEngineStatus.ready);
    expect(await store.status(), SpeechEngineStatus.ready);
  });

  test('continues a download that broke off', () async {
    transport.cutAfter = 300;
    await expectLater(
      store.download().drain<void>(),
      setupError(SpeechSetupFailure.noInternet),
    );
    expect(file('encoder.onnx.part').lengthSync(), 300);

    await store.download().drain<void>();

    expect(transport.starts[1], 300);
    expect(file('encoder.onnx').lengthSync(), 1000);
  });

  test('starts again when the server sends the whole file', () async {
    transport.cutAfter = 300;
    await expectLater(store.download().drain<void>(), throwsException);
    transport.ignoreRange = true;

    await store.download().drain<void>();

    expect(file('encoder.onnx').lengthSync(), 1000);
  });

  test('throws away a file with the wrong checksum', () async {
    transport.files['https://x/model'] = List.filled(1000, 7);

    await expectLater(
      store.download().drain<void>(),
      setupError(SpeechSetupFailure.damagedDownload),
    );
    expect(file('encoder.onnx').existsSync(), isFalse);
    expect(file('encoder.onnx.part').existsSync(), isFalse);
  });

  test('says when there is no connection', () async {
    transport.offline = true;
    await expectLater(
      store.download().drain<void>(),
      setupError(SpeechSetupFailure.noInternet),
    );
  });

  test('checks free space before downloading', () async {
    platform.free = 1000;
    await expectLater(
      store.download().drain<void>(),
      setupError(SpeechSetupFailure.noSpace),
    );
    expect(transport.starts, isEmpty);
  });

  test('a changed file is not ready, and delete removes all', () async {
    await store.download().drain<void>();
    await store.saveStatus(SpeechEngineStatus.ready);
    file('encoder.onnx').writeAsStringSync('short');
    expect(await store.status(), SpeechEngineStatus.notInstalled);

    await store.delete();
    expect(folder.existsSync(), isFalse);
    folder.createSync();
  });

  test('the shipped manifest is pinned and complete', () {
    expect(krokoEnglishModel.bytes, 71237822);
    for (final file in krokoEnglishModel.files) {
      expect(file.url, contains('/resolve/572aaf4e'));
      expect(file.sha256, hasLength(64));
    }
  });
}
