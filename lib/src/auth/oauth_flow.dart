import 'dart:async';
import 'dart:math';

import 'package:app_links/app_links.dart';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import 'oauth_config.dart';
import 'oauth_tokens.dart';
import 'pkce.dart';
import 'token_endpoint.dart';

/// Opens [uri] outside the app, returning false when nothing could handle it.
///
/// A seam, so the flow's own logic (state matching, the error parameter, the
/// timeout) can be exercised without a browser. Defaults to the system
/// browser, which is where the grant has to happen.
typedef UrlOpener = Future<bool> Function(Uri uri);

/// The deep links arriving back into the app.
///
/// A function rather than a stream because it is subscribed to per attempt,
/// matching how the underlying platform stream is consumed.
typedef CallbackLinks = Stream<Uri> Function();

/// Runs the OAuth2 authorization-code + PKCE flow: opens the system browser
/// on the authorize URL, waits for the custom-scheme redirect back into the
/// app, and exchanges the code at the token endpoint.
///
/// The grant happens in the browser on purpose: the app never sees the user's
/// password, only the resulting tokens.
class OAuthFlow {
  OAuthFlow({
    Dio? dio,
    UrlOpener? openUrl,
    CallbackLinks? callbackLinks,
    AppLinks? appLinks,
  }) : _dio = dio ?? tokenEndpointDio(),
       _openUrl = openUrl ?? _openInSystemBrowser,
       // Lazily: constructing AppLinks touches a platform channel, which a
       // test supplying its own stream must not have to stand up.
       _callbackLinks = callbackLinks ?? _linksFrom(appLinks);

  final Dio _dio;
  final UrlOpener _openUrl;
  final CallbackLinks _callbackLinks;

  static CallbackLinks _linksFrom(AppLinks? provided) {
    final links = provided ?? AppLinks();
    return () => links.uriLinkStream;
  }

  static Future<bool> _openInSystemBrowser(Uri uri) async {
    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } on PlatformException catch (error) {
      debugPrint('Could not open the browser: $error');
      return false;
    }
  }

  /// How long the browser sign-in may take before the flow gives up.
  ///
  /// This one waits on a person, not on a server, so it is far longer than
  /// any network bound. Anything wrapping [authorize] in an outer timeout has
  /// to sit above this, or it will cut off sign-ins that are going fine.
  static const browserTimeout = Duration(minutes: 5);

  Future<OAuthTokens> authorize(
    OAuthConfig config, {
    Duration timeout = browserTimeout,
  }) async {
    final pkce = PkcePair.generate();
    final state = _randomState();
    final baseAuthorizeUri = Uri.parse(config.authorizeUrl);
    final authorizeUri = baseAuthorizeUri.replace(
      queryParameters: {
        // Anything already carried by the advertised URL stays.
        ...baseAuthorizeUri.queryParameters,
        'response_type': 'code',
        'client_id': config.clientId,
        'redirect_uri': config.redirectUri,
        'scope': config.scopes.join(' '),
        'state': state,
        'code_challenge': pkce.challenge,
        'code_challenge_method': 'S256',
      },
    );

    // Subscribe before launching so a fast redirect cannot be missed, and
    // always cancel the subscription: a timeout or a failed exchange must
    // not leave a listener that swallows a later attempt's callback.
    final expected = Uri.parse(config.redirectUri);
    final completer = Completer<Uri>();
    final subscription = _callbackLinks().listen((uri) {
      final matches =
          uri.scheme == expected.scheme &&
          uri.host == expected.host &&
          uri.path == expected.path;
      if (matches && !completer.isCompleted) {
        completer.complete(uri);
      }
    });

    final Uri callback;
    try {
      final launched = await _openUrl(authorizeUri);
      if (!launched) {
        throw const OAuthFlowException(
          'Could not open the sign-in page.',
          problem: SignInProblem.notOpened,
        );
      }
      callback = await completer.future.timeout(
        timeout,
        onTimeout: () => throw const OAuthFlowException(
          'Sign-in timed out.',
          problem: SignInProblem.timedOut,
        ),
      );
    } finally {
      await subscription.cancel();
    }
    final params = callback.queryParameters;
    // First of all: without the state this is not an answer to our request,
    // and any text in it is not from the server.
    if (params['state'] != state) {
      throw const OAuthFlowException('Sign-in was rejected: state mismatch.');
    }
    if (params['error'] case final String code) {
      throw _refused(code, params['error_description']);
    }
    final code = params['code'];
    if (code == null || code.isEmpty) {
      throw const OAuthFlowException('Sign-in returned no code.');
    }

    return _exchangeCode(config, code: code, verifier: pkce.verifier);
  }

  Future<OAuthTokens> _exchangeCode(
    OAuthConfig config, {
    required String code,
    required String verifier,
  }) async {
    final Response<dynamic> response;
    try {
      response = await _dio.post<dynamic>(
        config.tokenUrl,
        data: {
          'grant_type': 'authorization_code',
          'code': code,
          'redirect_uri': config.redirectUri,
          'client_id': config.clientId,
          'code_verifier': verifier,
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );
    } on DioException catch (error) {
      if (error.response?.data case {'error': final String code}) {
        final description = (error.response!.data as Map)['error_description'];
        throw _refused(code, description is String ? description : null);
      }
      rethrow;
    }
    return tokensFromResponseBody(response.data);
  }

  /// An error as OAuth defines it: [code] is for programs, [description] is
  /// for people but optional.
  static OAuthFlowException _refused(String code, String? description) {
    final hasDescription = description != null && description.isNotEmpty;
    return OAuthFlowException(
      hasDescription ? description : code,
      problem: code == 'access_denied'
          ? SignInProblem.declined
          : hasDescription
          ? SignInProblem.saidByServer
          : SignInProblem.incomplete,
    );
  }

  String _randomState() {
    final rng = Random.secure();
    return List.generate(32, (_) => rng.nextInt(16).toRadixString(16)).join();
  }
}
