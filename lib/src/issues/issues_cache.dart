import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../api/models/bundle.dart';
import '../api/models/geojson.dart';
import '../api/models/issue_summary.dart';
import 'issues_state.dart';

/// What a cache load brings back: the state to show immediately, plus when
/// it was last known good (restored into the sync status).
class CachedIssues {
  const CachedIssues({required this.state, this.syncedAt});

  final IssuesState state;
  final DateTime? syncedAt;
}

/// The issues held on disk for one connection, so a restart — online or
/// not — starts from the last known state instead of a blank screen. The
/// change feed was built for exactly this: the file is the in-memory state
/// plus its cursor, and catching up is one feed request from that cursor.
///
/// Issues persist as the server's own JSON (summary payload + GeoJSON
/// geometry), re-parsed on load; only the small project shape is
/// hand-written. Writes are atomic (sidecar + rename), like the outbox.
class IssuesCache {
  IssuesCache(this._file);

  final File _file;

  static const _version = 1;

  /// The saved state, or null when there is none for [accountId]: the list of
  /// another account shows what this one may not see. Null stands for a session
  /// that could not read its account. A file of an earlier version of the app
  /// does not say whose it is; a sign-in deletes it, so it is taken as it is.
  Future<CachedIssues?> load({required int? accountId}) async {
    try {
      if (!await _file.exists()) {
        return null;
      }
      final json =
          jsonDecode(await _file.readAsString()) as Map<String, dynamic>;
      if (json['version'] != _version ||
          (json.containsKey('account_id') && json['account_id'] != accountId)) {
        return null;
      }
      final issues = <int, BundleIssue>{};
      for (final entry in json['issues'] as List<dynamic>? ?? const []) {
        final map = entry as Map<String, dynamic>;
        final summary = IssueSummary.fromJson(
          map['summary'] as Map<String, dynamic>,
        );
        final geometryJson = map['geometry'] as Map<String, dynamic>?;
        issues[summary.id] = BundleIssue(
          summary: summary,
          geometry: IssueGeometry.fromJson(geometryJson),
          geometryJson: geometryJson,
        );
      }
      final state = IssuesState(
        byId: issues,
        projects: _projects(json['projects']),
        projectsWithoutIssues: _projects(json['projects_without_issues']),
        loadedAt: DateTime.tryParse(json['loaded_at'] as String? ?? ''),
        cursor: json['cursor'] as String? ?? '',
      );
      if (state.cursor.isEmpty) {
        return null;
      }
      return CachedIssues(
        state: state,
        syncedAt: DateTime.tryParse(json['synced_at'] as String? ?? ''),
      );
      // A corrupt cache is not worth failing a launch over; the online path
      // rebuilds it from a fresh bundle. Catch-all on purpose: a malformed
      // shape throws TypeError (an Error, not an Exception) from the casts.
      // ignore: avoid_catches_without_on_clauses
    } catch (error) {
      debugPrint('Issues cache unreadable, ignoring: $error');
      return null;
    }
  }

  static List<BundleProject> _projects(Object? json) => [
    for (final project in json as List<dynamic>? ?? const [])
      BundleProject.fromJson(project as Map<String, dynamic>),
  ];

  Future<void> save(
    IssuesState state, {
    required DateTime syncedAt,
    required int? accountId,
  }) async {
    final json = <String, dynamic>{
      'version': _version,
      'account_id': accountId,
      'cursor': state.cursor,
      'synced_at': syncedAt.toUtc().toIso8601String(),
      'loaded_at': ?state.loadedAt?.toUtc().toIso8601String(),
      'projects': [for (final project in state.projects) project.toCacheJson()],
      'projects_without_issues': [
        for (final project in state.projectsWithoutIssues)
          project.toCacheJson(),
      ],
      'issues': [
        for (final issue in state.byId.values)
          {
            'summary': issue.summary.raw,
            if (issue.geometryJson != null) 'geometry': issue.geometryJson,
          },
      ],
    };
    final sidecar = File('${_file.path}.tmp');
    await sidecar.writeAsString(jsonEncode(json), flush: true);
    await sidecar.rename(_file.path);
  }

  /// Removes the cache and any leftover sidecar from an interrupted write:
  /// forgetting must leave no cached data behind.
  Future<void> clear() async {
    for (final file in [_file, File('${_file.path}.tmp')]) {
      if (await file.exists()) {
        await file.delete();
      }
    }
  }

  /// The file the cache uses for a connection; shared with the connection
  /// manager's forget-cleanup so the two can never disagree on the path.
  static File fileFor(Directory documents, String connectionId) =>
      File('${documents.path}/issues-$connectionId.json');
}
