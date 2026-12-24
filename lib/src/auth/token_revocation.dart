import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../api/transport.dart';
import 'oauth_tokens.dart';
import 'token_endpoint.dart';

/// Tells the server to end the grant of a removed connection, so that no
/// live token is left behind. Best effort: the device has forgotten the
/// tokens either way, and an unreachable server must not block that.
///
/// The stored address can still be the http one of an earlier version.
Future<void> revokeGrant(
  Map<String, dynamic>? secret, {
  Dio? dio,
  bool allowHttp = httpAllowed,
}) async {
  if (secret == null || secret['kind'] != 'oauth') {
    return;
  }
  try {
    final tokens = OAuthTokens.fromJson(
      secret['tokens'] as Map<String, dynamic>? ?? const {},
    );
    final stored = secret['token_url'] as String? ?? '';
    final tokenUrl = allowHttp ? stored : withHttps(stored);
    if (tokens.accessToken.isEmpty || tokenUrl.isEmpty) {
      return;
    }
    await (dio ?? tokenEndpointDio()).post<void>(
      tokenUrl.replaceFirst(RegExp(r'/token$'), '/revoke'),
      data: {
        'token': tokens.accessToken,
        'client_id': secret['client_id'] as String? ?? '',
      },
      options: Options(contentType: Headers.formUrlEncodedContentType),
    );
    // A stored secret of an unexpected shape throws TypeError.
    // ignore: avoid_catches_without_on_clauses
  } catch (error) {
    debugPrint('Token revocation failed (ignored): $error');
  }
}
