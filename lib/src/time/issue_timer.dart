/// One per-issue timer. Purely client-side: Redmine entries are hours, so a
/// timer is just accumulated duration waiting to become a quick log.
///
/// The one-running rule lives in the notifier; the model only knows whether
/// it is running ([runningSince] set) or paused.
class IssueTimer {
  const IssueTimer({
    required this.issueId,
    required this.projectId,
    required this.subject,
    required this.startedAt,
    this.id,
    this.connectionId,
    this.accumulated = Duration.zero,
    this.runningSince,
  });

  factory IssueTimer.fromJson(Map<String, dynamic> json) => IssueTimer(
    issueId: (json['issue_id'] as num?)?.toInt() ?? 0,
    projectId: (json['project_id'] as num?)?.toInt() ?? 0,
    subject: json['subject'] as String? ?? '',
    id: json['id'] as String?,
    connectionId: json['connection_id'] as String?,
    startedAt:
        DateTime.tryParse(json['started_at'] as String? ?? '')?.toUtc() ??
        DateTime.now().toUtc(),
    accumulated: Duration(
      seconds: (json['accumulated_s'] as num?)?.toInt() ?? 0,
    ),
    runningSince: DateTime.tryParse(json['running_since'] as String? ?? '')
        ?.toUtc(),
  );

  /// Tells this timer from an earlier or later one for the same issue. Null
  /// only for a timer written by an older version.
  final String? id;

  /// The saved connection the issue lives on. Issue numbers repeat between
  /// instances, so the number alone does not name an issue. Null only for a
  /// timer written by an older version, which did not record it.
  final String? connectionId;

  final int issueId;
  final int projectId;
  final String subject;

  /// When this timer was first started; the quick log's spent_on default.
  final DateTime startedAt;

  /// Time collected across previous running stretches.
  final Duration accumulated;

  /// Start of the current running stretch, null while paused.
  final DateTime? runningSince;

  /// Whether this timer may be shown and logged on connection [id]. A timer
  /// without a recorded connection is offered everywhere rather than lost.
  bool belongsTo(String? id) => connectionId == null || connectionId == id;

  bool get isRunning => runningSince != null;

  /// Total tracked time as of [now].
  Duration elapsed(DateTime now) {
    final since = runningSince;
    if (since == null) {
      return accumulated;
    }
    final stretch = now.difference(since);
    return accumulated + (stretch.isNegative ? Duration.zero : stretch);
  }

  IssueTimer copyWith({
    String? connectionId,
    DateTime? startedAt,
    Duration? accumulated,
    DateTime? runningSince,
    bool clearRunning = false,
  }) => IssueTimer(
    issueId: issueId,
    projectId: projectId,
    subject: subject,
    startedAt: startedAt ?? this.startedAt,
    id: id,
    connectionId: connectionId ?? this.connectionId,
    accumulated: accumulated ?? this.accumulated,
    runningSince: clearRunning ? null : (runningSince ?? this.runningSince),
  );

  Map<String, dynamic> toJson() => {
    'id': ?id,
    'connection_id': ?connectionId,
    'issue_id': issueId,
    'project_id': projectId,
    'subject': subject,
    'started_at': startedAt.toUtc().toIso8601String(),
    'accumulated_s': accumulated.inSeconds,
    if (runningSince case final DateTime since)
      'running_since': since.toUtc().toIso8601String(),
  };
}
