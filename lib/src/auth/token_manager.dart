import 'package:dio/dio.dart';

import 'oauth_tokens.dart';
import 'token_endpoint.dart';

/// The refresh operation, injectable for tests. The default implementation
/// posts a refresh_token grant to the token endpoint.
typedef TokenRefresher = Future<OAuthTokens> Function({
  required Dio dio,
  required String tokenUrl,
  required String clientId,
  required String refreshToken,
});

/// Owns one connection's OAuth tokens: hands out a valid access token,
/// refreshing proactively near expiry (single-flight), and persists every
/// change through [onTokensChanged].
class TokenManager {
  TokenManager({
    required this.tokenUrl,
    required this.clientId,
    required this._tokens,
    required this.onTokensChanged,
    Dio? dio,
    this.refresher = refreshTokens,
  }) : _dio = dio ?? tokenEndpointDio();

  final String tokenUrl;
  final String clientId;
  final Future<void> Function(OAuthTokens tokens) onTokensChanged;
  final Dio _dio;

  /// Injectable for tests; defaults to the real token-endpoint call.
  final TokenRefresher refresher;

  OAuthTokens _tokens;
  Future<void>? _inflight;

  OAuthTokens get tokens => _tokens;

  /// A valid access token, refreshed first when close to expiry.
  Future<String> accessToken() async {
    if (_tokens.isExpiring() && _tokens.refreshToken != null) {
      await _refresh();
    }
    return _tokens.accessToken;
  }

  /// Forces a refresh (the 401 retry path). Returns false when there is no
  /// refresh token or the refresh fails; the caller then surfaces re-auth.
  ///
  /// [rejected] is the access token the server refused. When another request
  /// has renewed it in the meantime there is nothing left to refresh.
  Future<bool> forceRefresh({String? rejected}) async {
    if (rejected != null && rejected != _tokens.accessToken) {
      return true;
    }
    if (_tokens.refreshToken == null) {
      return false;
    }
    try {
      await _refresh();
      return true;
    } on Exception {
      return false;
    }
  }

  /// One refresh at a time, saving included: a second one started before the
  /// first is stored would send a refresh token that is already used up.
  Future<void> _refresh() =>
      _inflight ??= _refreshAndSave().whenComplete(() => _inflight = null);

  Future<void> _refreshAndSave() async {
    var fresh = await refresher(
      dio: _dio,
      tokenUrl: tokenUrl,
      clientId: clientId,
      refreshToken: _tokens.refreshToken!,
    );
    // Doorkeeper rotates refresh tokens only when configured to; keep the
    // old one when the response omits it. Same for the scope field: per
    // RFC 6749 an omitted scope on refresh means "unchanged".
    if (fresh.refreshToken == null || fresh.scopes.isEmpty) {
      fresh = OAuthTokens(
        accessToken: fresh.accessToken,
        refreshToken: fresh.refreshToken ?? _tokens.refreshToken,
        expiresAt: fresh.expiresAt,
        scopes: fresh.scopes.isEmpty ? _tokens.scopes : fresh.scopes,
      );
    }
    // Saved before use, so memory and storage never disagree. Doorkeeper
    // keeps the old refresh token valid until the new access token is first
    // used, so after a failed save the next request can simply try again.
    await onTokensChanged(fresh);
    _tokens = fresh;
  }
}
