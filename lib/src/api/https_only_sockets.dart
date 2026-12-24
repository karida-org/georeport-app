import 'dart:io';

import 'transport.dart';

/// Refuses unencrypted connections below every HTTP client in the app,
/// redirects included.
///
/// The network settings of Android and iOS cover the map and other native
/// code, but not Dart, which opens its own sockets. This is the same rule
/// for Dart, in case a request ever gets past the checks above it.
class HttpsOnlySockets extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      super.createHttpClient(context)
        ..connectionFactory = (uri, proxyHost, proxyPort) async {
          if (!uri.isScheme('https')) {
            throw const HttpsRequiredException();
          }
          // What the client does by itself; a proxy gets a plain socket, in
          // which the client then opens an encrypted tunnel.
          return proxyHost == null
              ? SecureSocket.startConnect(uri.host, uri.port, context: context)
              : Socket.startConnect(proxyHost, proxyPort!);
        };
}
