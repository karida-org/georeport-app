import 'package:dio/dio.dart';

import '../api/transport.dart';
import 'oauth_tokens.dart';

/// Why a sign-in in the browser did not work, as far as the user can act on it.
enum SignInProblem {
  notOffered,
  notOpened,
  timedOut,
  declined,

  /// The server says itself what is wrong, in the message.
  saidByServer,

  /// Anything else that is wrong with the answer from the browser.
  incomplete,
}

class OAuthFlowException implements Exception {
  const OAuthFlowException(
    this.message, {
    this.problem = SignInProblem.incomplete,
  });

  /// For developers, except when the server said it, see [problem].
  final String message;
  final SignInProblem problem;

  @override
  String toString() => message;
}

/// The token endpoint answered with something that holds no tokens.
class UnusableTokenAnswerException extends OAuthFlowException {
  const UnusableTokenAnswerException(super.message);
}

/// The HTTP client for the token endpoint. Bounded, because a refresh holds
/// up every request that waits for it, and without redirects, because the
/// request body carries the grant.
Dio tokenEndpointDio({bool allowHttp = httpAllowed}) {
  final dio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      sendTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
      followRedirects: false,
    ),
  );
  if (!allowHttp) {
    dio.interceptors.add(const HttpsOnly());
  }
  return dio;
}

/// Exchanges a refresh token for a fresh token set. Shared by the token
/// manager; kept top-level so it has no flow/browser dependencies.
Future<OAuthTokens> refreshTokens({
  required Dio dio,
  required String tokenUrl,
  required String clientId,
  required String refreshToken,
}) async {
  final response = await dio.post<dynamic>(
    tokenUrl,
    data: {
      'grant_type': 'refresh_token',
      'refresh_token': refreshToken,
      'client_id': clientId,
    },
    options: Options(contentType: Headers.formUrlEncodedContentType),
  );
  return tokensFromResponseBody(response.data);
}

/// The token endpoint's body as tokens, tolerating a non-map body (wrong
/// content type, HTML error page) by failing with a typed exception instead
/// of a TypeError that would bypass Exception-based handling.
OAuthTokens tokensFromResponseBody(Object? body) {
  if (body is! Map<String, dynamic>) {
    throw const UnusableTokenAnswerException(
      'The server returned an unexpected token response.',
    );
  }
  // Not the same as a missing one: the server may have replaced the old one,
  // which would then fail at the next renewal.
  final refreshToken = body['refresh_token'];
  if (refreshToken != null && (refreshToken is! String || refreshToken == '')) {
    throw const UnusableTokenAnswerException(
      'The server returned an unusable refresh token.',
    );
  }
  final tokens = OAuthTokens.fromTokenResponse(body);
  if (tokens.accessToken.isEmpty) {
    throw const UnusableTokenAnswerException(
      'The server returned no access token.',
    );
  }
  return tokens;
}
