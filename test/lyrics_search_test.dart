import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:music_app/data/lyrics_repository.dart';

class _Server implements HttpClientAdapter {
  _Server(this.status, this.body);

  final int status;
  final String body;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => ResponseBody.fromString(
    body,
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}

LyricsRepository _repo(int status, String body) => LyricsRepository(
  dio: Dio(BaseOptions(baseUrl: 'https://lyrics.test'))
    ..httpClientAdapter = _Server(status, body),
);

void main() {
  test('a failed lyric search throws instead of looking empty', () async {
    await expectLater(
      _repo(500, '{}').search('hello'),
      throwsA(isA<DioException>()),
    );
  });

  test('a lyric search with no matches returns an empty list', () async {
    expect(await _repo(200, '[]').search('hello'), isEmpty);
  });
}
