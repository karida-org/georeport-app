import 'dart:math';

/// A time entry that was handed to the network and not answered yet.
///
/// A request without an answer says nothing about whether the time was logged.
/// The entry is therefore repeated exactly as it was first sent, with the same
/// [key], and the server logs it once. It is kept on the device until the
/// server answers, because the app can be closed before that.
class UnansweredTimeEntry {
  const UnansweredTimeEntry({
    required this.key,
    required this.connectionId,
    required this.issueId,
    required this.projectId,
    required this.payload,
    required this.createdAt,
    this.accountId,
    this.timed,
  });

  factory UnansweredTimeEntry.fromJson(Map<String, dynamic> json) =>
      UnansweredTimeEntry(
        key: json['key'] as String,
        connectionId: json['connection_id'] as String,
        issueId: (json['issue_id'] as num).toInt(),
        projectId: (json['project_id'] as num).toInt(),
        payload: json['payload'] as Map<String, dynamic>,
        createdAt: DateTime.parse(json['created_at'] as String),
        accountId: (json['account_id'] as num?)?.toInt(),
        timed: switch (json['timed_s']) {
          final num seconds => Duration(seconds: seconds.toInt()),
          _ => null,
        },
      );

  /// The server keeps a key for at least 90 days; this leaves some room.
  static const _keyLifetime = Duration(days: 80);

  /// The `Idempotency-Key`: one per entry, never used for another one.
  final String key;

  final String connectionId;
  final int issueId;
  final int projectId;
  final Map<String, dynamic> payload;
  final DateTime createdAt;

  /// Who logged it, or null when the session could not tell: a key means
  /// nothing for another account.
  final int? accountId;

  /// What the issue's timer showed when the entry was sent; null without one.
  final Duration? timed;

  /// Whether it concerns the account signed in on [connectionId]. One that
  /// nobody can tell the account of is shown rather than forgotten.
  bool belongsTo(String? connectionId, int? accountId) =>
      this.connectionId == connectionId &&
      (this.accountId == null ||
          accountId == null ||
          this.accountId == accountId);

  /// Whether the server still recognizes the key, as far as the app can tell.
  bool isRepeatable({required int? accountId, required DateTime now}) =>
      now.difference(createdAt) < _keyLifetime && this.accountId == accountId;

  Map<String, dynamic> toJson() => {
    'key': key,
    'connection_id': connectionId,
    'issue_id': issueId,
    'project_id': projectId,
    'payload': payload,
    'created_at': createdAt.toUtc().toIso8601String(),
    'account_id': ?accountId,
    'timed_s': ?timed?.inSeconds,
  };
}

final _random = Random.secure();

/// A random UUID (version 4).
String newIdempotencyKey() {
  final bytes = List.generate(16, (_) => _random.nextInt(256));
  bytes[6] = bytes[6] & 0x0f | 0x40;
  bytes[8] = bytes[8] & 0x3f | 0x80;
  final hex = [for (final byte in bytes) byte.toRadixString(16).padLeft(2, '0')]
      .join();
  return [
    hex.substring(0, 8),
    hex.substring(8, 12),
    hex.substring(12, 16),
    hex.substring(16, 20),
    hex.substring(20),
  ].join('-');
}
