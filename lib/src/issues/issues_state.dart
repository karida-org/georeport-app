import '../api/models/bundle.dart';
import '../api/models/changes_page.dart';

/// The issues held in memory for the active connection, keyed by id, plus
/// the change-feed cursor that keeps them fresh. Pure data: applying a feed
/// page returns a new state, which keeps the sync logic unit-testable.
class IssuesState {
  const IssuesState({
    required this.byId,
    required this.projects,
    required this.cursor,
    this.projectsWithoutIssues = const [],
    this.loadedAt,
  });

  IssuesState.fromBundle(
    Bundle bundle, {
    required this.cursor,
    required DateTime this.loadedAt,
  }) : byId = {for (final issue in bundle.issues) issue.summary.id: issue},
       projects = bundle.projects,
       projectsWithoutIssues = bundle.projectsWithoutIssues;

  /// The feed names issues only, so what it cannot tell (new projects without
  /// issues, permissions, names) is loaded again after this time.
  static const fullLoadInterval = Duration(days: 1);

  final Map<int, BundleIssue> byId;
  final List<BundleProject> projects;
  final List<BundleProject> projectsWithoutIssues;
  final String cursor;

  /// When everything was last loaded, rather than brought up to date; null
  /// for a list saved by an earlier version of the app.
  final DateTime? loadedAt;

  List<BundleProject> get allProjects => [
    ...projects,
    ...projectsWithoutIssues,
  ];

  /// Where a new issue can go, projects with issues first. The [chosen] one
  /// stays, so that a report is not moved while it is being written.
  List<BundleProject> projectsForNewIssue({int? chosen}) => [
    for (final project in allProjects)
      if (project.canAddIssues != false || project.id == chosen) project,
  ];

  /// Whether the last full load is too long ago. In both directions, since
  /// the clock of the device can have been corrected.
  bool needsFullLoad(DateTime now) =>
      loadedAt == null || now.difference(loadedAt!).abs() >= fullLoadInterval;

  /// Due date first (undated last), newest id as the tiebreaker.
  List<BundleIssue> get sorted {
    final issues = byId.values.toList();
    issues.sort((a, b) {
      final aDue = a.summary.dueDate;
      final bDue = b.summary.dueDate;
      if (aDue != null && bDue != null && !aDue.isAtSameMomentAs(bDue)) {
        return aDue.compareTo(bDue);
      }
      if ((aDue == null) != (bDue == null)) {
        return aDue == null ? 1 : -1;
      }
      return b.summary.id.compareTo(a.summary.id);
    });
    return issues;
  }

  /// Whether [page] says that issues held here are gone.
  bool wouldRemove(ChangesPage page) {
    final known = page.knownIds;
    return known != null && holdsOther(known);
  }

  /// Whether issues are held here that are not in [ids].
  bool holdsOther(Set<int> ids) => byId.keys.any((id) => !ids.contains(id));

  /// Whether issues are held whose project is not listed. The feed brings
  /// issues of new projects, but not the projects.
  bool get lacksProject {
    final listed = {for (final project in allProjects) project.id};
    return byId.values.any(
      (issue) => !listed.contains(issue.summary.projectId),
    );
  }

  /// Upserts the page's issues, reconciles deletions when the page carries
  /// the known-id set, and advances the cursor.
  IssuesState applyPage(ChangesPage page) {
    final next = Map<int, BundleIssue>.of(byId);
    for (final issue in page.issues) {
      next[issue.summary.id] = issue;
    }
    final known = page.knownIds;
    if (known != null) {
      next.removeWhere((id, _) => !known.contains(id));
    }
    return IssuesState(
      byId: next,
      projects: projects,
      projectsWithoutIssues: projectsWithoutIssues,
      loadedAt: loadedAt,
      cursor: page.nextSince.isEmpty ? cursor : page.nextSince,
    );
  }
}
