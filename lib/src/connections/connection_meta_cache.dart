import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../api/models/capabilities.dart';
import '../api/models/current_user.dart';
import '../api/models/gtt_style_settings.dart';

/// What an offline resume needs to enter a session without the server:
/// the last known capabilities, styling, and identity.
class ConnectionMeta {
  const ConnectionMeta({
    required this.capabilities,
    required this.styleSettings,
    this.currentUser,
    this.lastAccountId,
  });

  final Capabilities capabilities;
  final GttStyleSettings styleSettings;
  final CurrentUser? currentUser;

  /// The account these credentials had earlier, while [currentUser] is not
  /// known. It only tells whose lists are on this device.
  final int? lastAccountId;

  int? get listOwnerId => currentUser?.id ?? lastAccountId;
}

/// Per-connection session metadata on disk, written after every successful
/// activation and read when the instance cannot be reached. Capabilities and
/// styling are the server's payloads, re-parsed on load. Of the account only
/// its id and name are kept: the server's answer carries the API key, and
/// credentials belong in the platform secure storage alone.
class ConnectionMetaCache {
  ConnectionMetaCache(this._directory);

  final Directory _directory;

  /// Version 1 held the account payload as the server sent it, API key
  /// included; see [dropStoredKeys].
  static const _version = 2;

  File _file(String connectionId) =>
      File('${_directory.path}/connection-meta-$connectionId.json');

  Future<void> save(
    String connectionId, {
    required Capabilities capabilities,
    required GttStyleSettings styleSettings,
    CurrentUser? currentUser,
    int? lastAccountId,
  }) async {
    final file = _file(connectionId);
    final sidecar = File('${file.path}.tmp');
    await sidecar.writeAsString(
      jsonEncode({
        'version': _version,
        'capabilities': capabilities.raw,
        'style': styleSettings.raw,
        // A fallback identity (no name) is not worth caching.
        if (currentUser != null && currentUser.displayName.isNotEmpty)
          'user': currentUser.toCacheJson(),
        'last_account': ?lastAccountId,
      }),
      flush: true,
    );
    await sidecar.rename(file.path);
  }

  Future<ConnectionMeta?> load(String connectionId) async {
    try {
      final file = _file(connectionId);
      if (!await file.exists()) {
        return null;
      }
      final json =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      if (json['version'] != _version) {
        return null;
      }
      final capabilities = json['capabilities'];
      if (capabilities is! Map<String, dynamic>) {
        return null;
      }
      final style = json['style'];
      final user = json['user'];
      final lastAccount = json['last_account'];
      final parsedUser = user is Map<String, dynamic>
          ? CurrentUser.fromJson(user)
          : null;
      return ConnectionMeta(
        capabilities: Capabilities.fromJson(capabilities),
        styleSettings: style is Map<String, dynamic>
            ? GttStyleSettings.fromJson(style)
            : const GttStyleSettings(),
        // The parser's fallback (no usable identity) reads as no user, the
        // same rule the live activation applies.
        currentUser: (parsedUser?.displayName.isEmpty ?? true)
            ? null
            : parsedUser,
        lastAccountId: lastAccount is int ? lastAccount : null,
      );
      // Catch-all on purpose: malformed shapes throw TypeError (an Error,
      // not an Exception) from the casts, and a corrupt cache must read as
      // absent instead of failing the resume.
      // ignore: avoid_catches_without_on_clauses
    } catch (error) {
      debugPrint('Connection meta cache unreadable, ignoring: $error');
      return null;
    }
  }

  /// Drops the account, for a connection that may get another one: an offline
  /// resume must not take the new credentials for those of the old account.
  ///
  /// A snapshot that cannot be read or rewritten goes as a whole. Throws when
  /// that fails too, since the account is then still there.
  Future<void> forgetUser(String connectionId) async {
    if (!await _file(connectionId).exists()) {
      return;
    }
    final meta = await load(connectionId);
    if (meta == null) {
      return clear(connectionId);
    }
    if (meta.listOwnerId == null) {
      return;
    }
    try {
      await save(
        connectionId,
        capabilities: meta.capabilities,
        styleSettings: meta.styleSettings,
      );
    } on FileSystemException {
      await clear(connectionId);
    }
  }

  /// Removes the snapshot and any leftover sidecar from an interrupted
  /// write: forgetting must leave no session metadata behind.
  Future<void> clear(String connectionId) async {
    final file = _file(connectionId);
    for (final target in [file, File('${file.path}.tmp')]) {
      if (await target.exists()) {
        await target.delete();
      }
    }
  }

  /// Rewrites the snapshots of older versions without the API key they hold,
  /// for every connection there ever was: an old removal may have left one
  /// behind. What cannot be read is deleted. Run it at startup, before
  /// anything is saved.
  Future<void> dropStoredKeys() async {
    if (!await _directory.exists()) {
      return;
    }
    await for (final entity in _directory.list()) {
      final name = entity.uri.pathSegments.last;
      if (entity is! File || !name.startsWith('connection-meta-')) {
        continue;
      }
      try {
        if (name.endsWith('.json')) {
          await _dropStoredKey(entity);
        } else {
          await entity.delete();
        }
      } on FileSystemException catch (error) {
        // The others still have to go; the next start tries this one again.
        debugPrint('Could not clean a session cache: $error');
      }
    }
  }

  Future<void> _dropStoredKey(File file) async {
    try {
      final json =
          jsonDecode(await file.readAsString()) as Map<String, dynamic>;
      if (json['version'] == _version) {
        return;
      }
      final user = json['user'];
      if (json['version'] == 1 && user is Map<String, dynamic>) {
        json['user'] = CurrentUser.fromJson(user).toCacheJson();
      } else {
        json.remove('user');
      }
      json['version'] = _version;
      final sidecar = File('${file.path}.tmp');
      await sidecar.writeAsString(jsonEncode(json), flush: true);
      await sidecar.rename(file.path);
      // Malformed shapes throw TypeError from the casts.
      // ignore: avoid_catches_without_on_clauses
    } catch (_) {
      await file.delete();
    }
  }
}

/// True for failures that mean "the server could not be reached" — the ones
/// an offline resume may bridge. Anything the server actually said (4xx,
/// 5xx) is not bridged: a real answer must win over cached state.
bool isUnreachableError(Object error) {
  if (error is DioException) {
    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.sendTimeout ||
      DioExceptionType.receiveTimeout ||
      DioExceptionType.connectionError => true,
      DioExceptionType.unknown => error.error is SocketException,
      _ => false,
    };
  }
  return error is SocketException;
}
