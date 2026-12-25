import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'connection.dart';

/// Minimal key-value contract over the platform secure storage, so tests can
/// substitute an in-memory map.
abstract interface class SecretStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureSecretStore implements SecretStore {
  SecureSecretStore([FlutterSecureStorage? storage])
    : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;

  @override
  Future<String?> read(String key) => _guard(() => _storage.read(key: key));

  @override
  Future<void> write(String key, String value) =>
      _guard(() => _storage.write(key: key, value: value));

  @override
  Future<void> delete(String key) => _guard(() => _storage.delete(key: key));

  static Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on PlatformException catch (error) {
      throw SecretStoreException('$error');
    }
  }
}

/// The secure storage of the device refused to read or write.
class SecretStoreException implements Exception {
  const SecretStoreException(this.message);

  final String message;

  @override
  String toString() => 'Secure storage failed: $message';
}

/// Persistence for the connection list, the active selection, and the
/// per-connection secret payloads. Everything lives in secure storage: the
/// list itself is not secret, but one store keeps the two together.
///
/// On iOS the Keychain can outlive the app: reinstalling may bring back the
/// saved connections and their credentials.
class ConnectionStore {
  ConnectionStore(this._store);

  static const _listKey = 'georeport.connections';
  static const _activeKey = 'georeport.active_connection';
  static const _removalsKey = 'georeport.unfinished_removals';

  final SecretStore _store;

  Future<List<Connection>> loadConnections() async {
    final raw = await _store.read(_listKey);
    if (raw == null || raw.isEmpty) {
      return const [];
    }
    final Object? decoded;
    try {
      decoded = json.decode(raw);
    } on FormatException {
      // Corrupt storage must never block startup; the user can re-add.
      return const [];
    }
    if (decoded is! List) {
      return const [];
    }
    return decoded
        .whereType<Map<String, dynamic>>()
        .map(Connection.fromJson)
        .where((connection) => connection.id.isNotEmpty)
        .toList();
  }

  Future<void> saveConnections(List<Connection> connections) => _store.write(
    _listKey,
    json.encode([for (final connection in connections) connection.toJson()]),
  );

  Future<String?> loadActiveId() => _store.read(_activeKey);

  Future<void> saveActiveId(String? id) async {
    if (id == null) {
      await _store.delete(_activeKey);
    } else {
      await _store.write(_activeKey, id);
    }
  }

  Future<Map<String, dynamic>?> readSecret(String connectionId) async {
    final raw = await _store.read(_secretKey(connectionId));
    if (raw == null || raw.isEmpty) {
      return null;
    }
    final Object? decoded;
    try {
      decoded = json.decode(raw);
    } on FormatException {
      return null;
    }
    return decoded is Map<String, dynamic> ? decoded : null;
  }

  Future<void> writeSecret(String connectionId, Map<String, dynamic> secret) =>
      _store.write(_secretKey(connectionId), json.encode(secret));

  Future<void> deleteSecret(String connectionId) =>
      _store.delete(_secretKey(connectionId));

  /// Connections whose removal has begun but whose data may not all be gone
  /// yet, so that the next start can finish the job.
  Future<Set<String>> loadUnfinishedRemovals() async {
    final raw = await _store.read(_removalsKey);
    try {
      final decoded = raw == null ? null : json.decode(raw);
      return {if (decoded is List) ...decoded.whereType<String>()};
    } on FormatException {
      return {};
    }
  }

  Future<void> saveUnfinishedRemovals(Set<String> ids) => ids.isEmpty
      ? _store.delete(_removalsKey)
      : _store.write(_removalsKey, json.encode(ids.toList()));

  String _secretKey(String connectionId) => 'georeport.secret.$connectionId';
}
