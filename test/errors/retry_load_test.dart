import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/errors/retry_load.dart';

void main() {
  final options = RequestOptions(path: '/issues/1.json');
  DioException failed(DioExceptionType type, [Object? cause]) =>
      DioException(requestOptions: options, type: type, error: cause);

  test('a short gap is bridged, but not for long', () {
    final gap = failed(
      DioExceptionType.connectionError,
      const SocketException('Connection reset'),
    );

    final waits = [for (var i = 0; i < 4; i++) retryLoad(i, gap)];

    expect(waits.take(2), everyElement(isNotNull));
    expect(waits.skip(2), everyElement(isNull));
    expect(
      waits.nonNulls.fold(Duration.zero, (sum, wait) => sum + wait),
      lessThanOrEqualTo(const Duration(milliseconds: 1500)),
    );
    expect(retryLoad(0, const FileSystemException('busy')), isNotNull);
    expect(retryLoad(0, failed(DioExceptionType.badResponse, gap)), isNotNull);
  });

  test('what would only fail again is shown at once', () {
    for (final error in [
      failed(DioExceptionType.connectionTimeout),
      failed(DioExceptionType.receiveTimeout),
      failed(
        DioExceptionType.badResponse,
        failed(DioExceptionType.connectionTimeout),
      ),
      failed(
        DioExceptionType.unknown,
        const HandshakeException('CERTIFICATE_VERIFY_FAILED'),
      ),
      failed(
        DioExceptionType.unknown,
        const HandshakeException('WRONG_VERSION_NUMBER'),
      ),
      DioException.badResponse(
        statusCode: 404,
        requestOptions: options,
        response: Response(requestOptions: options, statusCode: 404),
      ),
      const FormatException('bad'),
      StateError('bad'),
    ]) {
      expect(retryLoad(0, error), isNull, reason: '$error');
    }
  });
}
