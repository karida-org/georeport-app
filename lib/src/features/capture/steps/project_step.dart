import 'package:material_ui/material_ui.dart';

import '../../../../l10n/generated/app_localizations.dart';
import '../../../api/models/bundle.dart';
import '../../../api/models/project_schema.dart';

/// Why there is no tracker to choose: the project has none, or the user may
/// not create issues with any of them.
String noTrackerText(AppLocalizations l10n, ProjectSchema schema) =>
    schema.trackers.isEmpty ? l10n.captureNoTrackers : l10n.captureNotAllowed;

/// Step 3: which project, and which tracker within it.
///
/// Changing either clears the custom-field values the caller holds, because
/// the fields themselves change: a value entered for one tracker's field
/// means nothing under another.
class CaptureProjectStep extends StatelessWidget {
  const CaptureProjectStep({
    required this.projects,
    required this.projectId,
    required this.schema,
    required this.trackerId,
    required this.onProjectChanged,
    required this.onTrackerChanged,
    this.enabled = true,
    super.key,
  });

  final List<BundleProject> projects;
  final int projectId;
  final ProjectSchema schema;
  final int? trackerId;
  final ValueChanged<int?> onProjectChanged;
  final ValueChanged<int?> onTrackerChanged;

  /// False while a submission is in flight, so the draft cannot be re-aimed
  /// at another project mid-send.
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<int>(
          // The user can lose access to the project while writing.
          initialValue: projects.any((project) => project.id == projectId)
              ? projectId
              : null,
          decoration: InputDecoration(
            labelText: l10n.issueProjectLabel,
            border: const OutlineInputBorder(),
          ),
          items: [
            for (final project in projects)
              DropdownMenuItem(value: project.id, child: Text(project.name)),
          ],
          onChanged: enabled ? onProjectChanged : null,
        ),
        const SizedBox(height: 16),
        if (schema.trackersForNewIssue.isEmpty)
          Text(noTrackerText(l10n, schema))
        else
          DropdownButtonFormField<int>(
            initialValue: trackerId,
            decoration: InputDecoration(
              labelText: l10n.captureTrackerLabel,
              border: const OutlineInputBorder(),
            ),
            items: [
              for (final tracker in schema.trackersForNewIssue)
                DropdownMenuItem(value: tracker.id, child: Text(tracker.name)),
            ],
            onChanged: enabled ? onTrackerChanged : null,
          ),
      ],
    );
  }
}
