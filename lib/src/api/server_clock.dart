import 'dart:io';

import 'package:dio/dio.dart';

/// Learns how far the device clock is from the server's, from the `Date`
/// header every response carries.
///
/// Times the app compares with server timestamps have to be translated:
/// field devices are not always in sync, and a few minutes are enough to
/// look for an issue in the wrong window.
class ServerClock extends Interceptor {
  ServerClock([DateTime Function()? now]) : _now = now ?? DateTime.now;

  final DateTime Function() _now;

  Duration _offset = Duration.zero;

  /// [deviceTime] on the server's clock; unchanged until a response has been
  /// seen.
  DateTime toServerTime(DateTime deviceTime) => deviceTime.add(_offset);

  @override
  void onResponse(
    Response<dynamic> response,
    ResponseInterceptorHandler handler,
  ) {
    _learn(response);
    handler.next(response);
  }

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    _learn(err.response);
    handler.next(err);
  }

  void _learn(Response<dynamic>? response) {
    final date = response?.headers.value(HttpHeaders.dateHeader);
    if (date == null) {
      return;
    }
    try {
      _offset = HttpDate.parse(date).difference(_now());
    } on HttpException {
      // An unreadable header teaches nothing; keep what is known.
    }
  }
}
