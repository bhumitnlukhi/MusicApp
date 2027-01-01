import 'dart:io';

import 'package:crypto/crypto.dart';

import 'speech_engine.dart';
import 'speech_model.dart';
import 'speech_platform.dart';
import 'speech_transport.dart';

/// Kept free on top of the model.
const _spareBytes = 20 * 1024 * 1024;

/// ENOSPC on Android and on a Mac.
const _diskFull = 28;

/// The model files on the phone.
class SpeechModelStore {
  SpeechModelStore(this.model, this._platform, this._transport);

  final SpeechModel model;
  final SpeechPlatform _platform;
  final SpeechTransport _transport;

  Future<Directory> directory() async =>
      Directory('${await _platform.modelDirectory()}/${model.id}');

  Future<SpeechEngineStatus> status() async {
    final folder = await directory();
    final marker = File('${folder.path}/status');
    if (!marker.existsSync()) return SpeechEngineStatus.notInstalled;
    for (final file in model.files) {
      final local = File('${folder.path}/${file.name}');
      if (!local.existsSync() || local.lengthSync() != file.bytes) {
        return SpeechEngineStatus.notInstalled;
      }
    }
    return marker.readAsStringSync() == SpeechEngineStatus.ready.name
        ? SpeechEngineStatus.ready
        : SpeechEngineStatus.failedSelfTest;
  }

  Future<void> saveStatus(SpeechEngineStatus status) async {
    final folder = await directory();
    await File(
      '${folder.path}/status',
    ).writeAsString(status.name, flush: true);
  }

  /// Removes this model and any older one.
  Future<void> delete() async {
    final root = Directory(await _platform.modelDirectory());
    if (root.existsSync()) await root.delete(recursive: true);
  }

  /// Fetches every missing file and checks it. Emits the share of bytes that
  /// are on the phone, 0..1. Half a file is kept and continued next time.
  Stream<double> download() async* {
    try {
      final folder = await directory();
      await folder.create(recursive: true);
      await _removeOtherModels(folder);

      var done = 0;
      var missing = 0;
      for (final file in model.files) {
        final local = File('${folder.path}/${file.name}');
        if (local.existsSync() && local.lengthSync() == file.bytes) continue;
        final part = File('${local.path}.part');
        missing += file.bytes - (part.existsSync() ? part.lengthSync() : 0);
      }
      if (missing > 0 && await _platform.freeBytes() < missing + _spareBytes) {
        throw const SpeechSetupError(SpeechSetupFailure.noSpace);
      }

      var reported = -1.0;
      for (final file in model.files) {
        final local = File('${folder.path}/${file.name}');
        if (!local.existsSync() || local.lengthSync() != file.bytes) {
          await for (final have in _fetch(file, local)) {
            final progress = (done + have) / model.bytes;
            if (progress - reported >= 0.005) {
              reported = progress;
              yield progress;
            }
          }
        }
        done += file.bytes;
      }
      yield 1;
    } on FileSystemException catch (error) {
      throw SpeechSetupError(
        error.osError?.errorCode == _diskFull
            ? SpeechSetupFailure.noSpace
            : SpeechSetupFailure.damagedDownload,
      );
    }
  }

  /// Downloads into `name.part`, and renames it only when it checks out.
  Stream<int> _fetch(SpeechModelFile file, File local) async* {
    final part = File('${local.path}.part');
    var have = part.existsSync() ? part.lengthSync() : 0;
    if (have > file.bytes) {
      await part.delete();
      have = 0;
    }

    if (have < file.bytes) {
      IOSink? sink;
      try {
        final download = await _transport.open(
          Uri.parse(file.url),
          from: have,
        );
        if (!download.resumed) have = 0;
        sink = part.openWrite(
          mode: download.resumed ? FileMode.append : FileMode.write,
        );
        // addStream reports a full disk here, and waits for each write.
        await for (final bytes in download.bytes) {
          have += bytes.length;
          if (have > file.bytes) break;
          sink.add(bytes);
          await sink.flush();
          yield have;
        }
      } on FileSystemException {
        rethrow;
      } catch (_) {
        throw const SpeechSetupError(SpeechSetupFailure.noInternet);
      } finally {
        await sink?.close();
      }
      // The connection closed early. The part stays for next time.
      if (have < file.bytes) {
        throw const SpeechSetupError(SpeechSetupFailure.noInternet);
      }
    }

    final digest = await sha256.bind(part.openRead()).first;
    if (have != file.bytes || digest.toString() != file.sha256) {
      await part.delete();
      throw const SpeechSetupError(SpeechSetupFailure.damagedDownload);
    }
    await part.rename(local.path);
  }

  Future<void> _removeOtherModels(Directory current) async {
    await for (final entry in current.parent.list()) {
      if (entry is Directory && entry.path != current.path) {
        await entry.delete(recursive: true);
      }
    }
  }
}
