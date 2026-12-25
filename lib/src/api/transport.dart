import 'dart:io';

import 'package:dio/dio.dart';

/// Whether this build may talk to a server without encryption.
///
/// Only a debug build may, for a server on the developer's own machine. The
/// two values are set by the compiler for release and profile builds; there
/// is no setting, define or stored value that turns this on.
const httpAllowed =
    !bool.fromEnvironment('dart.vm.product') &&
    !bool.fromEnvironment('dart.vm.profile');

bool isPlainHttp(String url) => Uri.tryParse(url)?.isScheme('http') ?? false;

/// [url] on https at the same host and port.
String withHttps(String url) =>
    isPlainHttp(url) ? Uri.parse(url).replace(scheme: 'https').toString() : url;

/// A request would have left without encryption, which this build does not do.
class HttpsRequiredException implements Exception {
  const HttpsRequiredException();

  @override
  String toString() => 'The app connects over https only.';
}

/// A connection saved with http whose server does not offer https there.
class HttpsNotOfferedException implements Exception {
  const HttpsNotOfferedException();

  @override
  String toString() => 'The server does not offer https at this address.';
}

/// The server's certificate is not one this device trusts.
bool isCertificateError(Object? error) =>
    error is TlsException && '$error'.contains('CERTIFICATE_VERIFY_FAILED');

/// The two sides could not agree on an encrypted connection, for a reason
/// other than the certificate. A connection that just ended during the
/// handshake says nothing about the server.
bool isHandshakeRefused(Object? error) =>
    error is TlsException &&
    !isCertificateError(error) &&
    !'$error'.contains('Connection terminated during handshake');

/// Whether [error] shows that something is there but it does not speak https,
/// as opposed to a device without a network.
bool showsNoHttps(Object? error) => switch (error) {
  TlsException() => !isCertificateError(error),
  // Connection refused, on Linux (Android) and on Apple systems.
  SocketException(:final osError) => const {
    111,
    61,
  }.contains(osError?.errorCode),
  _ => false,
};

/// Refuses requests without encryption before anything is sent.
class HttpsOnly extends Interceptor {
  const HttpsOnly();

  static DioException refused(RequestOptions options) => DioException(
    requestOptions: options,
    error: const HttpsRequiredException(),
  );

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) =>
      options.uri.isScheme('https')
      ? handler.next(options)
      : handler.reject(refused(options));
}
