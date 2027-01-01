import 'dart:io';

import 'package:dio/dio.dart';

/// Bytes of one file, from the start or from where an earlier try stopped.
class SpeechDownload {
  const SpeechDownload(this.bytes, {required this.resumed});

  final Stream<List<int>> bytes;

  /// False when the server sent the whole file again.
  final bool resumed;
}

abstract class SpeechTransport {
  Future<SpeechDownload> open(Uri url, {int from = 0});
}

/// HTTPS download. Errors mean "no connection" to the caller.
class DioSpeechTransport implements SpeechTransport {
  final Dio _dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 20),
      // The longest wait for the next piece, not for the whole file.
      receiveTimeout: const Duration(seconds: 30),
    ),
  );

  @override
  Future<SpeechDownload> open(Uri url, {int from = 0}) async {
    final response = await _dio.getUri<ResponseBody>(
      url,
      options: Options(
        responseType: ResponseType.stream,
        headers: {if (from > 0) HttpHeaders.rangeHeader: 'bytes=$from-'},
      ),
    );
    return SpeechDownload(
      response.data!.stream,
      resumed: response.statusCode == HttpStatus.partialContent,
    );
  }
}
