import '../api/transport.dart';

/// A time entry without an answer of the server yet, or one that could not
/// even be sent ([notSent]).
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
    this.server,
    this.keyed = true,
    this.accountId,
    this.timerId,
    this.timed,
    this.notSent = false,
  });

  factory UnansweredTimeEntry.fromJson(Map<String, dynamic> json) =>
      UnansweredTimeEntry(
        key: json['key'] as String,
        connectionId: json['connection_id'] as String,
        issueId: (json['issue_id'] as num).toInt(),
        projectId: (json['project_id'] as num).toInt(),
        payload: json['payload'] as Map<String, dynamic>,
        createdAt: DateTime.parse(json['created_at'] as String),
        server: json['server'] as String?,
        keyed: json['keyed'] as bool? ?? true,
        accountId: (json['account_id'] as num?)?.toInt(),
        timerId: json['timer_id'] as String?,
        timed: switch (json['timed_s']) {
          final num seconds => Duration(seconds: seconds.toInt()),
          _ => null,
        },
        notSent: json['not_sent'] as bool? ?? false,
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

  /// The address of the server it was sent to. A saved connection can move to
  /// another one, where the key and the numbers mean something else. Null for
  /// an entry of an older version.
  final String? server;

  /// Whether it was sent with its [key]. An older server does not know keys,
  /// so an entry sent there can never be repeated.
  final bool keyed;

  /// Who logged it, or null when the session could not tell: a key means
  /// nothing for another account.
  final int? accountId;

  /// The timer that was logged. Null without one, and for a timer of an older
  /// version.
  final String? timerId;

  /// What the issue's timer showed when the entry was sent; null without one.
  final Duration? timed;

  /// Whether it is certain that no attempt has left the device, so the time
  /// cannot be logged.
  final bool notSent;

  UnansweredTimeEntry withNotSent({required bool notSent}) =>
      UnansweredTimeEntry(
        key: key,
        connectionId: connectionId,
        issueId: issueId,
        projectId: projectId,
        payload: payload,
        createdAt: createdAt,
        server: server,
        keyed: keyed,
        accountId: accountId,
        timerId: timerId,
        timed: timed,
        notSent: notSent,
      );

  /// Whether it concerns the account signed in on [connectionId]. One that
  /// nobody can tell the account of is shown rather than forgotten.
  bool belongsTo(String? connectionId, int? accountId) =>
      this.connectionId == connectionId &&
      (this.accountId == null ||
          accountId == null ||
          this.accountId == accountId);

  /// Whether it was sent to [server]. The same for http and https, since a
  /// server may move to the latter.
  bool isFor(String server) => switch (this.server) {
    final own? => withHttps(own) == withHttps(server),
    null => false,
  };

  /// Whether [server] still recognizes the key, as far as the app can tell.
  bool isRepeatable({
    required String server,
    required int? accountId,
    required DateTime now,
  }) =>
      keyed &&
      now.difference(createdAt) < _keyLifetime &&
      isFor(server) &&
      this.accountId == accountId;

  Map<String, dynamic> toJson() => {
    'key': key,
    'connection_id': connectionId,
    'issue_id': issueId,
    'project_id': projectId,
    'payload': payload,
    'created_at': createdAt.toUtc().toIso8601String(),
    'server': ?server,
    if (!keyed) 'keyed': false,
    'account_id': ?accountId,
    'timer_id': ?timerId,
    'timed_s': ?timed?.inSeconds,
    if (notSent) 'not_sent': true,
  };
}
