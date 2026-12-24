import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/client_auth.dart';
import '../api/gtt_sync_client.dart';
import '../api/models/capabilities.dart';
import '../api/models/current_user.dart';
import '../api/models/gtt_style_settings.dart';
import '../api/transport.dart';
import '../auth/oauth_config.dart';
import '../auth/oauth_tokens.dart';
import '../auth/token_endpoint.dart';
import '../auth/token_manager.dart';
import '../capture/schema_cache.dart';
import '../issues/issues_cache.dart';
import '../storage/documents.dart';
import 'active_connection.dart';
import 'connection.dart';
import 'connection_gate.dart';
import 'connection_meta_cache.dart';
import 'connection_store.dart';
import 'http_allowed_provider.dart';
import 'scope_drift.dart';

/// Builds the client for an instance; a seam so tests can script the server.
typedef ClientFactory = GttSyncClient Function(
  String baseUrl, {
  ClientAuth? auth,
});

final clientFactoryProvider = Provider<ClientFactory>(
  (ref) =>
      (baseUrl, {auth}) => GttSyncClient(
        baseUrl: baseUrl,
        auth: auth,
        allowHttp: ref.watch(httpAllowedProvider),
      ),
);

/// Renews tokens at the token endpoint; a seam for tests.
final tokenRefresherProvider = Provider<TokenRefresher>((ref) => refreshTokens);

/// Turns stored credentials into live sessions, and keeps the stored ones
/// current when a session renews its tokens.
class ConnectionSessions {
  ConnectionSessions(this._ref, this._store);

  final Ref _ref;
  final ConnectionStore _store;

  /// One per OAuth connection for as long as the app runs. Opening the same
  /// connection again shares it: two managers would each spend the refresh
  /// token without knowing of the other.
  final _tokens = <String, TokenManager>{};

  /// Counts the sign-ins per connection. A session that opened with earlier
  /// credentials may not leave its account in the cache for the next one.
  final _signIns = <String, int>{};

  ConnectionGate get _gate => _ref.read(connectionGateProvider);

  Future<void> storeApiKey(String connectionId, String apiKey) =>
      _replaceSecret(connectionId, {'kind': 'api_key', 'api_key': apiKey});

  /// Stores the tokens of a sign-in. An older session of this connection can
  /// still be renewing its own; from here on it may not save them.
  Future<void> storeTokens(
    String connectionId,
    OAuthConfig config,
    OAuthTokens tokens,
  ) => _replaceSecret(
    connectionId,
    _oauthSecret(config, tokens),
    onStored: () =>
        _tokens[connectionId] = _manager(connectionId, config, tokens),
  );

  /// Stores the credentials of a sign-in, which can belong to another account
  /// than the ones before. So the cached account and what it could see go
  /// first: when they cannot be removed, this throws and the old credentials
  /// stay.
  Future<void> _replaceSecret(
    String connectionId,
    Map<String, dynamic> secret, {
    void Function()? onStored,
  }) async {
    final documents = await _ref.read(documentsDirectoryProvider.future);
    final schemas = await _ref.read(schemaCacheProvider.future);
    await _gate.write(connectionId, () async {
      await ConnectionMetaCache(documents).forgetUser(connectionId);
      await IssuesCache(IssuesCache.fileFor(documents, connectionId)).clear();
      await schemas.clear(connectionId);
      await _store.writeSecret(connectionId, secret);
      onStored?.call();
      // Only now: a session that opens before this may still have read the
      // old credentials.
      _signIns[connectionId] = _signInOf(connectionId) + 1;
    });
  }

  int _signInOf(String connectionId) => _signIns[connectionId] ?? 0;

  void forget(String connectionId) => _tokens.remove(connectionId);

  /// Opens a session with the stored credentials of [connection].
  ///
  /// An unreachable server is a normal part of field work: the session then
  /// resumes from the last known metadata and the sync status tells the
  /// story. A server that answered (4xx/5xx) is never bridged.
  ///
  /// The returned connection carries the address the server answered at,
  /// which is the one to save.
  Future<ActiveConnection> open(Connection connection) async {
    var address = connection.baseUrl;
    DioException? offline;
    if (isPlainHttp(address) && !_ref.read(httpAllowedProvider)) {
      try {
        address = await overHttps(address);
      } on DioException catch (error) {
        if (!isUnreachableError(error)) {
          rethrow;
        }
        // Resume below, with a client that knows only https.
        offline = error;
        address = withHttps(address);
      }
    }
    // Before the credentials are read, so that it is never newer than they are.
    final signIn = _signInOf(connection.id);
    final auth = await _storedAuth(connection.copyWith(baseUrl: address));
    final client = _ref.read(clientFactoryProvider)(address, auth: auth);
    final Capabilities capabilities;
    try {
      // Waiting for a second time-out would tell nothing new.
      capabilities = offline == null
          ? await client.capabilities()
          : throw offline;
    } on Exception catch (error) {
      final meta = isUnreachableError(error)
          ? await (await _metaCache()).load(connection.id)
          : null;
      if (meta == null) {
        rethrow;
      }
      debugPrint('Offline resume for ${connection.label}: $error');
      return ActiveConnection(
        connection: connection,
        client: client,
        capabilities: meta.capabilities,
        styleSettings: meta.styleSettings,
        currentUser: meta.currentUser,
      );
    }
    return _withContext(
      connection,
      client,
      capabilities,
      signIn: signIn,
      newScopes: newlyAdvertisedScopes(
        granted: auth is OAuthAuth ? auth.manager.tokens.scopes : const [],
        advertised: capabilities.oauth?.mobileClient?.scopes ?? const [],
      ),
    );
  }

  /// The https address of a server that was saved with http, if it has one by
  /// now. Asked without credentials, and never over http. This is how such a
  /// connection comes back to life, with its unsent reports.
  Future<String> overHttps(String baseUrl) async {
    final client = _ref.read(clientFactoryProvider)(withHttps(baseUrl));
    try {
      await client.capabilities();
    } on DioException catch (error) {
      if (showsNoHttps(error.error)) {
        throw const HttpsNotOfferedException();
      }
      rethrow;
    }
    return client.baseUrl;
  }

  Future<ClientAuth> _storedAuth(Connection connection) async {
    final live = _tokens[connection.id];
    if (live != null) {
      return OAuthAuth(live);
    }
    final secret = await _store.readSecret(connection.id);
    if (secret == null) {
      throw MissingCredentialsException(connection.label);
    }
    if (secret['kind'] != 'oauth') {
      final apiKey = secret['api_key'];
      if (apiKey is! String || apiKey.isEmpty) {
        throw MissingCredentialsException(connection.label);
      }
      return ApiKeyAuth(apiKey);
    }
    final config = OAuthConfig(
      authorizeUrl: '',
      tokenUrl: _onHttps(secret['token_url'] as String? ?? '', connection),
      clientId: secret['client_id'] as String? ?? '',
      redirectUri: '',
      scopes: const [],
    );
    final tokens = OAuthTokens.fromJson(
      secret['tokens'] as Map<String, dynamic>? ?? const {},
    );
    return OAuthAuth(
      _tokens.putIfAbsent(
        connection.id,
        () => _manager(connection.id, config, tokens),
      ),
    );
  }

  /// The token endpoint saved while [connection] was still using http.
  static String _onHttps(String tokenUrl, Connection connection) {
    final base = Uri.parse(connection.baseUrl);
    final url = Uri.tryParse(tokenUrl);
    return base.isScheme('https') &&
            url != null &&
            url.isScheme('http') &&
            url.host == base.host
        ? url.replace(scheme: 'https', port: base.port).toString()
        : tokenUrl;
  }

  TokenManager _manager(
    String connectionId,
    OAuthConfig config,
    OAuthTokens tokens,
  ) {
    late final TokenManager manager;
    return manager = TokenManager(
      tokenUrl: config.tokenUrl,
      clientId: config.clientId,
      tokens: tokens,
      refresher: _ref.read(tokenRefresherProvider),
      onTokensChanged: (fresh) => _gate.write(connectionId, () async {
        if (!identical(_tokens[connectionId], manager)) {
          throw const SessionReplacedException();
        }
        await _store.writeSecret(connectionId, _oauthSecret(config, fresh));
      }),
    );
  }

  static Map<String, dynamic> _oauthSecret(
    OAuthConfig config,
    OAuthTokens tokens,
  ) => {
    'kind': 'oauth',
    'token_url': config.tokenUrl,
    'client_id': config.clientId,
    'tokens': tokens.toJson(),
  };

  Future<ConnectionMetaCache> _metaCache() async =>
      ConnectionMetaCache(await _ref.read(documentsDirectoryProvider.future));

  /// Completes a session with optional per-instance context: styling and the
  /// signed-in account. Both are decoration; failures degrade to defaults.
  Future<ActiveConnection> _withContext(
    Connection connection,
    GttSyncClient client,
    Capabilities capabilities, {
    required int signIn,
    required List<String> newScopes,
  }) async {
    GttStyleSettings style = const GttStyleSettings();
    CurrentUser? user;
    try {
      style = await client.styleSettings();
    } on Exception catch (error) {
      debugPrint('Style settings unavailable: $error');
    }
    try {
      final fetched = await client.currentUser();
      user = fetched.displayName.isEmpty ? null : fetched;
    } on Exception catch (error) {
      debugPrint('Current user unavailable: $error');
    }
    // The offline-resume snapshot; failures are ignored because a session
    // that cannot be cached is still a working session.
    try {
      final cache = await _metaCache();
      await _gate.write(connection.id, () async {
        if (signIn != _signInOf(connection.id)) {
          return;
        }
        await cache.save(
          connection.id,
          capabilities: capabilities,
          styleSettings: style,
          currentUser: user,
        );
      });
    } on Exception catch (error) {
      debugPrint('Connection meta cache write failed (ignored): $error');
    }
    return ActiveConnection(
      connection: connection.copyWith(baseUrl: client.baseUrl),
      client: client,
      capabilities: capabilities,
      styleSettings: style,
      currentUser: user,
      newScopes: newScopes,
    );
  }
}

/// The connection is listed, but its credentials are gone or unreadable;
/// signing in again puts them back.
class MissingCredentialsException implements Exception {
  const MissingCredentialsException(this.label);

  final String label;

  @override
  String toString() => 'No stored credentials for $label.';
}

/// The user signed in again while an older session was renewing its tokens.
class SessionReplacedException implements Exception {
  const SessionReplacedException();

  @override
  String toString() => 'This session was replaced by a newer sign-in.';
}
