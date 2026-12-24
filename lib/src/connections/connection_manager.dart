import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/base_url.dart';
import '../api/client_auth.dart';
import '../api/models/capabilities.dart';
import '../api/transport.dart';
import '../auth/oauth_config.dart';
import '../auth/oauth_flow.dart';
import '../auth/oauth_tokens.dart';
import '../auth/token_endpoint.dart';
import '../auth/token_revocation.dart';
import '../storage/documents.dart';
import '../storage/serial_queue.dart';
import 'active_connection.dart';
import 'connection.dart';
import 'connection_gate.dart';
import 'connection_local_data.dart';
import 'connection_meta_cache.dart';
import 'connection_sessions.dart';
import 'connection_store.dart';
import 'http_allowed_provider.dart';

export 'active_connection.dart';

final secretStoreProvider = Provider<SecretStore>((ref) => SecureSecretStore());

final oauthFlowProvider = Provider<OAuthFlow>((ref) => OAuthFlow());

final grantRevokerProvider =
    Provider<Future<void> Function(Map<String, dynamic>? secret)>(
      (ref) => revokeGrant,
    );

final connectionManagerProvider =
    AsyncNotifierProvider<ConnectionManager, ConnectionsState>(
      ConnectionManager.new,
    );

/// Owns the connection list and the active session: onboarding (API key and
/// OAuth), switching, and removal. The sessions themselves, and the secrets
/// behind them, are the business of [ConnectionSessions].
class ConnectionManager extends AsyncNotifier<ConnectionsState> {
  late ConnectionStore _store;
  late ConnectionSessions _sessions;

  /// Each change to the stored list starts from the result of the last one.
  final _changes = SerialQueue();

  /// Counts the times the user chose what is active. Opening a session takes
  /// a few requests; only the latest choice may take effect.
  int _choice = 0;

  ConnectionGate get _gate => ref.read(connectionGateProvider);

  @override
  Future<ConnectionsState> build() async {
    _store = ConnectionStore(ref.watch(secretStoreProvider));
    _sessions = ConnectionSessions(ref, _store);
    await _dropStoredKeys();
    final connections = await _store.loadConnections();
    await _finishRemovals(connections);
    final activeId = await _store.loadActiveId();
    final saved = connections
        .where((Connection c) => c.id == activeId)
        .firstOrNull;
    if (saved == null) {
      return ConnectionsState(connections: connections);
    }
    try {
      final active = await _sessions.open(saved);
      final reached = saved.copyWith(baseUrl: active.connection.baseUrl);
      final current = ConnectionsState(connections: connections)
          .withSaved(reached);
      if (reached.baseUrl != saved.baseUrl) {
        await _store.saveConnections(current.connections);
      }
      return ConnectionsState(
        connections: current.connections,
        active: active.withConnection(reached),
      );
      // Offline, an unreachable instance, missing credentials, a malformed
      // answer (a TypeError): keep the saved list in every case, so the user
      // can retry or pick another instance instead of being locked out.
      // ignore: avoid_catches_without_on_clauses
    } catch (error) {
      debugPrint(
        'Could not reconnect to ${withoutUserInfo(saved.baseUrl)}: $error',
      );
      return ConnectionsState(connections: connections);
    }
  }

  /// Probes an instance URL without credentials, so onboarding can show what
  /// the server offers and whether OAuth sign-in is available.
  Future<Capabilities> probe(String baseUrl) =>
      ref.read(clientFactoryProvider)(baseUrl).capabilities();

  /// The address to sign in at and to save. A server that moves http to https
  /// is asked once, without credentials, so that they never travel in the
  /// clear.
  ///
  /// Where http is not allowed, a new address has to be https already, and a
  /// [saved] one is tried over https.
  Future<String> _reachedAddress(String baseUrl, {bool saved = false}) async {
    if (!isPlainHttp(baseUrl)) {
      return baseUrl;
    }
    if (!ref.read(httpAllowedProvider)) {
      return saved
          ? _sessions.overHttps(baseUrl)
          : throw const HttpsRequiredException();
    }
    final client = ref.read(clientFactoryProvider)(baseUrl);
    await client.capabilities();
    return client.baseUrl;
  }

  Future<void> connectWithApiKey({
    required String baseUrl,
    required String apiKey,
  }) async {
    final normalized = await _reachedAddress(normalizeBaseUrl(baseUrl));
    // The probe is public, so it succeeds with any key; verify the key on an
    // authenticated call before anything is persisted.
    await _checkApiKey(normalized, apiKey);
    final connection = _newConnection(normalized, ConnectionAuthKind.apiKey);
    await _add(connection, () => _sessions.storeApiKey(connection.id, apiKey));
  }

  /// Runs the browser sign-in against an instance advertising a mobile OAuth
  /// application, then saves the connection with its tokens.
  Future<void> connectWithOAuth({
    required String baseUrl,
    required Capabilities capabilities,
  }) async {
    final normalized = await _reachedAddress(normalizeBaseUrl(baseUrl));
    final (config, tokens) = await _signIn(normalized, capabilities);
    final connection = _newConnection(normalized, ConnectionAuthKind.oauth);
    await _add(
      connection,
      () => _sessions.storeTokens(connection.id, config, tokens),
    );
  }

  /// Activates a saved connection. Failures (dead session, offline) throw
  /// to the caller and leave the saved list untouched, so the UI can offer
  /// re-authentication instead of losing state.
  Future<void> activate(String connectionId) async {
    final connection = state.value?.saved(connectionId);
    if (connection == null) {
      return;
    }
    final choice = ++_choice;
    final active = await _sessions.open(connection);
    await _changes.run(() async {
      final current = state.value;
      // Removed or renamed in the meantime: go by the list as it is now.
      final latest = current?.saved(connectionId);
      if (choice != _choice || latest == null || _gate.isClosed(connectionId)) {
        return;
      }
      await _store.saveActiveId(connectionId);
      // The session may have been led from http to https; keep that.
      final reached = latest.copyWith(baseUrl: active.connection.baseUrl);
      final next = current!.withSaved(reached);
      if (reached.baseUrl != latest.baseUrl) {
        await _store.saveConnections(next.connections);
      }
      state = AsyncData(
        ConnectionsState(
          connections: next.connections,
          active: active.withConnection(reached),
        ),
      );
    });
  }

  /// Renames a saved connection; the id, credentials, and everything else
  /// stay untouched. A connection removed in the meantime is left alone.
  Future<void> rename(String connectionId, String label) async {
    final trimmed = label.trim();
    if (trimmed.isEmpty) {
      return;
    }
    await _changeList((current) {
      final connection = current.saved(connectionId);
      return connection == null
          ? current
          : current.withSaved(connection.copyWith(label: trimmed));
    });
  }

  /// Re-runs the browser sign-in for a saved OAuth connection whose session
  /// died (revoked token, expired refresh token), writing the new tokens
  /// under the existing connection id so its identity survives.
  ///
  /// With [newAddress] the connection moves there, with its unsent reports.
  Future<void> reauthenticateOAuth(
    String connectionId, {
    String? newAddress,
  }) async {
    final connection = state.value?.saved(connectionId);
    if (connection == null) {
      return;
    }
    final address = await _reachedAddress(
      normalizeBaseUrl(newAddress ?? connection.baseUrl),
      saved: newAddress == null,
    );
    final capabilities = await probe(address);
    final (config, tokens) = await _signIn(address, capabilities);
    await _replaceCredentials(
      connectionId,
      address,
      () => _sessions.storeTokens(connectionId, config, tokens),
    );
  }

  /// Replaces a saved connection's API key in place (rotated keys), after
  /// verifying the new key against the instance. [newAddress] as in
  /// [reauthenticateOAuth].
  Future<void> reauthenticateApiKey(
    String connectionId,
    String apiKey, {
    String? newAddress,
  }) async {
    final connection = state.value?.saved(connectionId);
    if (connection == null) {
      return;
    }
    final address = await _reachedAddress(
      normalizeBaseUrl(newAddress ?? connection.baseUrl),
      saved: newAddress == null,
    );
    await _checkApiKey(address, apiKey);
    await _replaceCredentials(
      connectionId,
      address,
      () => _sessions.storeApiKey(connectionId, apiKey),
    );
  }

  /// Removes a connection with its credentials and everything kept on the
  /// device for it. Returns false when part of that could not be deleted;
  /// the connection is gone regardless, and the next start tries again.
  Future<bool> remove(String connectionId) async {
    if (state.value?.saved(connectionId) == null) {
      return true;
    }
    // Nothing is stored for this connection from here on; what is being
    // stored right now finishes first and is deleted below.
    await _gate.close(connectionId);
    try {
      await _markUnfinished(connectionId);
      await _changeList((current) {
        final active = current.active;
        return ConnectionsState(
          connections: [
            for (final connection in current.connections)
              if (connection.id != connectionId) connection,
          ],
          active: active?.connection.id == connectionId ? null : active,
        );
      });
    } on Object {
      _gate.reopen(connectionId);
      rethrow;
    }
    return _forget(connectionId, isLast: state.value!.connections.isEmpty);
  }

  Future<void> disconnect() async {
    _choice += 1;
    await _changeList(
      (current) => ConnectionsState(connections: current.connections),
    );
  }

  /// Applies [change] to the current state and stores the outcome.
  Future<void> _changeList(
    ConnectionsState Function(ConnectionsState current) change,
  ) => _changes.run(() async {
    // Without a state the stored list could not be loaded at startup; what
    // is stored must not be replaced by an empty one.
    final current =
        state.value ??
        ConnectionsState(connections: await _store.loadConnections());
    final next = change(current);
    // The list goes last, since saving it is what adds or removes a
    // connection.
    if (next.active?.connection.id != current.active?.connection.id ||
        next.active == null) {
      await _store.saveActiveId(next.active?.connection.id);
    }
    try {
      await _store.saveConnections(next.connections);
    } on Object {
      // Best effort: the failure to report is the first one.
      await _store
          .saveActiveId(current.active?.connection.id)
          .catchError((Object _) {});
      rethrow;
    }
    state = AsyncData(next);
  });

  Future<void> _checkApiKey(String baseUrl, String apiKey) => ref
      .read(clientFactoryProvider)(baseUrl, auth: ApiKeyAuth(apiKey))
      .validateAuth();

  Future<(OAuthConfig, OAuthTokens)> _signIn(
    String baseUrl,
    Capabilities capabilities,
  ) async {
    final config = oauthConfigFor(baseUrl, capabilities);
    if (config == null) {
      throw const OAuthFlowException(
        'This instance does not offer app sign-in.',
      );
    }
    final tokens = await ref.read(oauthFlowProvider).authorize(config);
    if (tokens.scopes.isNotEmpty) {
      return (config, tokens);
    }
    // Doorkeeper reports the granted scopes on the token response; a server
    // that omits the field granted exactly what was requested (RFC 6749).
    return (
      config,
      OAuthTokens(
        accessToken: tokens.accessToken,
        refreshToken: tokens.refreshToken,
        expiresAt: tokens.expiresAt,
        scopes: config.scopes,
      ),
    );
  }

  /// Stores the credentials of a new connection, opens it, and only then
  /// lists it. Until it is listed it counts as an unfinished removal, so
  /// that an interruption leaves no credentials behind.
  Future<void> _add(
    Connection connection,
    Future<void> Function() storeCredentials,
  ) async {
    await _markUnfinished(connection.id);
    try {
      await storeCredentials();
      final active = await _sessions.open(connection);
      _choice += 1;
      await _changeList(
        (current) => ConnectionsState(
          connections: [...current.connections, connection],
          active: active,
        ),
      );
    } on Object {
      await _gate.close(connection.id);
      await _forget(connection.id, isLast: false);
      rethrow;
    }
    await _unmarkUnfinished(connection.id);
  }

  /// Moves a connection to [address] with the credentials that [store]
  /// writes. Those it had belong to the old address, so they go first when
  /// the server changes: whatever fails after that, the new one never sees
  /// them, and the user is asked to sign in again.
  Future<void> _replaceCredentials(
    String connectionId,
    String address,
    Future<void> Function() store,
  ) async {
    try {
      final previous = state.value?.saved(connectionId)?.baseUrl;
      if (previous != address) {
        if (previous != null && withHttps(previous) != withHttps(address)) {
          _sessions.forget(connectionId);
          await _store.deleteSecret(connectionId);
        }
        await _changeList((current) {
          final connection = current.saved(connectionId);
          return connection == null
              ? current
              : current.withSaved(connection.copyWith(baseUrl: address));
        });
      }
      await _sessions.forgetUser(connectionId);
      await store();
    } on ConnectionRemovedException {
      // Signing in takes long enough for the user to remove the connection.
      return;
    }
    await activate(connectionId);
  }

  Connection _newConnection(String baseUrl, ConnectionAuthKind kind) {
    final host = Uri.tryParse(baseUrl)?.host;
    return Connection(
      id: DateTime.now().microsecondsSinceEpoch.toString(),
      label: (host == null || host.isEmpty) ? baseUrl : host,
      baseUrl: baseUrl,
      authKind: kind,
    );
  }

  /// Deletes the credentials and the local data of a connection that is not
  /// listed (any more). Returns whether nothing is left.
  Future<bool> _forget(String connectionId, {required bool isLast}) async {
    Map<String, dynamic>? secret;
    var complete = true;
    try {
      // Only to revoke the grant; one that cannot be read has to go as well.
      secret = await _store.readSecret(connectionId);
      // ignore: avoid_catches_without_on_clauses
    } catch (error) {
      debugPrint('Could not read the credentials of a connection: $error');
    }
    try {
      await _store.deleteSecret(connectionId);
      // The platform's own failures and ours alike: keep going, try again at
      // the next start.
      // ignore: avoid_catches_without_on_clauses
    } catch (error) {
      debugPrint('Could not delete the credentials of a connection: $error');
      complete = false;
    }
    _sessions.forget(connectionId);
    try {
      await ref
          .read(connectionLocalDataProvider)
          .clear(connectionId, isLast: isLast);
      // Already logged, part by part.
      // ignore: avoid_catches_without_on_clauses
    } catch (_) {
      complete = false;
    }
    if (complete) {
      await _unmarkUnfinished(connectionId);
    }
    unawaited(ref.read(grantRevokerProvider)(secret));
    return complete;
  }

  /// Completes removals that were interrupted or could not delete everything.
  Future<void> _finishRemovals(List<Connection> connections) async {
    try {
      for (final id in await _store.loadUnfinishedRemovals()) {
        if (connections.any((connection) => connection.id == id)) {
          // Interrupted before it was unlisted, or after it was newly added:
          // either way nothing of it has been deleted.
          await _unmarkUnfinished(id);
        } else {
          await _gate.close(id);
          await _forget(id, isLast: connections.isEmpty);
        }
      }
      // Must never keep the app from starting.
      // ignore: avoid_catches_without_on_clauses
    } catch (error) {
      debugPrint('Could not finish removing a connection: $error');
    }
  }

  Future<void> _markUnfinished(String connectionId) => _changes.run(
    () async => _store.saveUnfinishedRemovals({
      ...await _store.loadUnfinishedRemovals(),
      connectionId,
    }),
  );

  /// A mark that stays by mistake is harmless: the next start clears it.
  Future<void> _unmarkUnfinished(String connectionId) => _changes.run(() async {
    try {
      final ids = await _store.loadUnfinishedRemovals();
      if (ids.remove(connectionId)) {
        await _store.saveUnfinishedRemovals(ids);
      }
      // ignore: avoid_catches_without_on_clauses
    } catch (error) {
      debugPrint('Could not update the unfinished removals: $error');
    }
  });

  Future<void> _dropStoredKeys() async {
    try {
      final documents = await ref.read(documentsDirectoryProvider.future);
      await ConnectionMetaCache(documents).dropStoredKeys();
      // Must never keep the app from starting.
      // ignore: avoid_catches_without_on_clauses
    } catch (error) {
      debugPrint('Could not clean the session caches: $error');
    }
  }
}
