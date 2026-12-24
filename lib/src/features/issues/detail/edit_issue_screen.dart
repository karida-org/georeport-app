import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../../l10n/generated/app_localizations.dart';
import '../../../api/models/geojson.dart';
import '../../../api/models/issue_document.dart';
import '../../../api/models/project_schema.dart';
import '../../../widgets/error_text.dart';
import '../../capture/capture_providers.dart';
import '../../capture/custom_field_editor.dart';
import '../../capture/location_picker_screen.dart';
import '../issue_providers.dart';
import '../issue_update.dart';

/// The fields the edit form knows how to render; the action appears when
/// the contract allows any of them, so a user who may change only, say,
/// progress still reaches the form.
const editableFormFields = {
  'subject',
  'description',
  'priority_id',
  'assigned_to_id',
  'due_date',
  'done_ratio',
  'geojson',
  'custom_field_values',
  'custom_fields',
};

/// Whether this issue offers anything the edit form can change.
bool canEditIssue(IssueDocument issue) =>
    issue.editable.fields.any(editableFormFields.contains);

/// Opens the field editor for an issue, full screen (it carries more than a
/// sheet comfortably holds).
Future<void> showEditIssueScreen(
  BuildContext context, {
  required IssueDocument issue,
}) {
  return Navigator.of(context).push(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (context) => EditIssueScreen(issue: issue),
    ),
  );
}

/// Edits what the server says this user may change on this issue:
/// subject, description, priority, assignee, due date, progress, the
/// supported custom field formats, and a point issue's location through the
/// existing picker (line/polygon redrawing needs a drawing tool and stays a
/// follow-up). Only changed fields are sent, with the loaded lock_version,
/// so stale edits surface as conflicts instead of overwriting.
class EditIssueScreen extends ConsumerStatefulWidget {
  const EditIssueScreen({required this.issue, super.key});

  final IssueDocument issue;

  @override
  ConsumerState<EditIssueScreen> createState() => _EditIssueScreenState();
}

class _EditIssueScreenState extends ConsumerState<EditIssueScreen> {
  late final TextEditingController _subject = TextEditingController(
    text: widget.issue.subject,
  );
  late final TextEditingController _description = TextEditingController(
    text: widget.issue.description ?? '',
  );
  late int? _priorityId = widget.issue.priority?.id;
  late int? _assigneeId = widget.issue.assignedTo?.id;
  late DateTime? _dueDate = widget.issue.dueDate;
  late int _doneRatio = widget.issue.doneRatio;
  late LatLng? _location = _initialLocation;
  bool _locationChanged = false;
  late final Map<int, Object?> _customValues = {
    for (final field in widget.issue.customFields)
      // By the field's definition, not by how many values it has right now:
      // a multiple-choice field with one value is still a list to its editor.
      field.id: field.multiple
          ? List<String>.of(field.values)
          : field.values.firstOrNull,
  };
  final Set<int> _customChanged = {};
  late int _lockVersion = widget.issue.lockVersion;
  bool _saving = false;

  LatLng? get _initialLocation =>
      widget.issue.geometry is PointGeometry &&
          (widget.issue.geometry! as PointGeometry).points.isNotEmpty
      ? (widget.issue.geometry! as PointGeometry).points.first
      : null;

  @override
  void dispose() {
    _subject.dispose();
    _description.dispose();
    super.dispose();
  }

  /// The issue's own contract decides. The project schema describes a new
  /// issue, for which other workflow rules can apply.
  bool _can(String field) => widget.issue.editable.fields.contains(field);

  /// The options for a reference field, always including the current value: a
  /// former member can still be the assignee.
  List<SchemaOption> _options(
    ProjectSchema schema,
    String field,
    NamedRef? current,
  ) {
    final options =
        widget.issue.editable.references[field] ??
        schema.references[field] ??
        const <SchemaOption>[];
    return [
      ...options,
      if (current != null && !options.any((option) => option.id == current.id))
        SchemaOption(id: current.id, name: current.name),
    ];
  }

  /// Fields the server sent along but marks as read-only are left out.
  bool _isWritable(SchemaCustomField field) => widget.issue.customFields.every(
    (value) => value.id != field.id || value.writable,
  );

  /// Custom fields travel under either key depending on the contract's
  /// vocabulary; the payload always writes `custom_fields`.
  bool get _canEditCustomFields =>
      _can('custom_field_values') || _can('custom_fields');

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final schema = ref.watch(projectSchemaProvider(widget.issue.project.id));
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.editIssueTitle),
        actions: [
          TextButton(
            // Nothing to save before the schema decides which fields the
            // form may even offer.
            onPressed: _saving || !schema.hasValue
                ? null
                : () => _save(context),
            child: Text(l10n.saveButton),
          ),
        ],
      ),
      body: schema.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) =>
            Center(child: Text(l10n.issuesLoadFailed(errorText(l10n, error)))),
        data: (schema) => _form(context, l10n, schema),
      ),
    );
  }

  Widget _form(
    BuildContext context,
    AppLocalizations l10n,
    ProjectSchema schema,
  ) {
    final dateFormat = DateFormat.yMMMd(l10n.localeName);
    final priorities = _options(schema, 'priority_id', widget.issue.priority);
    final assignees = _options(
      schema,
      'assigned_to_id',
      widget.issue.assignedTo,
    );
    final customFields = schema.fieldsForTracker(widget.issue.tracker.id);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (_can('subject'))
          TextField(
            controller: _subject,
            decoration: InputDecoration(
              labelText: l10n.captureSubjectLabel,
              border: const OutlineInputBorder(),
            ),
          ),
        if (_can('description')) ...[
          const SizedBox(height: 16),
          TextField(
            controller: _description,
            minLines: 3,
            maxLines: 8,
            decoration: InputDecoration(
              labelText: l10n.captureDescriptionLabel,
              border: const OutlineInputBorder(),
            ),
          ),
        ],
        if (_can('priority_id') && priorities.isNotEmpty) ...[
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
            initialValue: _priorityId,
            decoration: InputDecoration(
              labelText: l10n.issuePriorityLabel,
              border: const OutlineInputBorder(),
            ),
            items: [
              for (final option in priorities)
                DropdownMenuItem(value: option.id, child: Text(option.name)),
            ],
            onChanged: (value) => setState(() => _priorityId = value),
          ),
        ],
        if (_can('assigned_to_id') && assignees.isNotEmpty) ...[
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
            initialValue: _assigneeId,
            decoration: InputDecoration(
              labelText: l10n.issueAssigneeLabel,
              border: const OutlineInputBorder(),
            ),
            items: [
              DropdownMenuItem(value: null, child: Text(l10n.captureFieldNone)),
              for (final option in assignees)
                DropdownMenuItem(value: option.id, child: Text(option.name)),
            ],
            onChanged: (value) => setState(() => _assigneeId = value),
          ),
        ],
        if (_can('due_date')) ...[
          const SizedBox(height: 16),
          InputDecorator(
            decoration: InputDecoration(
              labelText: l10n.issueDueDateLabel,
              border: const OutlineInputBorder(),
              suffixIcon: _dueDate == null
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      tooltip: l10n.editIssueClearDue,
                      onPressed: () => setState(() => _dueDate = null),
                    ),
            ),
            child: InkWell(
              onTap: () async {
                final picked = await showDatePicker(
                  context: context,
                  initialDate: _dueDate ?? DateTime.now(),
                  firstDate: DateTime(2000),
                  lastDate: DateTime(2100),
                );
                if (picked != null) {
                  setState(() => _dueDate = picked);
                }
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  _dueDate == null
                      ? l10n.captureFieldNone
                      : dateFormat.format(_dueDate!),
                ),
              ),
            ),
          ),
        ],
        if (_can('done_ratio')) ...[
          const SizedBox(height: 16),
          InputDecorator(
            decoration: InputDecoration(
              labelText: '${l10n.issueDoneRatioLabel}: $_doneRatio%',
              border: const OutlineInputBorder(),
            ),
            child: Slider(
              value: _doneRatio.toDouble(),
              max: 100,
              divisions: 10,
              label: '$_doneRatio%',
              onChanged: (value) => setState(() => _doneRatio = value.round()),
            ),
          ),
        ],
        if (_can('geojson') && _initialLocation != null) ...[
          const SizedBox(height: 16),
          OutlinedButton.icon(
            icon: const Icon(Icons.edit_location_alt_outlined),
            label: Text(
              _locationChanged
                  ? l10n.editIssueLocationChanged
                  : l10n.editIssueAdjustLocation,
            ),
            onPressed: () async {
              final picked = await Navigator.of(context).push<LatLng>(
                MaterialPageRoute(
                  builder: (context) =>
                      LocationPickerScreen(initial: _location),
                ),
              );
              if (picked != null) {
                setState(() {
                  _location = picked;
                  _locationChanged = true;
                });
              }
            },
          ),
        ],
        if (_canEditCustomFields)
          for (final field in customFields)
            if (supportedCustomFieldFormats.contains(field.fieldFormat) &&
                _isWritable(field)) ...[
              const SizedBox(height: 16),
              CustomFieldEditor(
                field: field,
                value: _customValues[field.id],
                onChanged: (value) => setState(() {
                  _customValues[field.id] = value;
                  _customChanged.add(field.id);
                }),
              ),
            ],
        const SizedBox(height: 32),
      ],
    );
  }

  /// Only what changed goes on the wire; Redmine clears a value with ''.
  Map<String, dynamic> _changedFields() {
    final issue = widget.issue;
    final fields = <String, dynamic>{};
    final subject = _subject.text.trim();
    if (subject.isNotEmpty && subject != issue.subject) {
      fields['subject'] = subject;
    }
    final description = _description.text;
    if (description != (issue.description ?? '')) {
      fields['description'] = description;
    }
    if (_priorityId != issue.priority?.id && _priorityId != null) {
      fields['priority_id'] = _priorityId;
    }
    if (_assigneeId != issue.assignedTo?.id) {
      fields['assigned_to_id'] = _assigneeId == null ? '' : '$_assigneeId';
    }
    final originalDue = issue.dueDate;
    if (_dueDate != originalDue) {
      fields['due_date'] = _dueDate == null
          ? ''
          : DateFormat('yyyy-MM-dd').format(_dueDate!);
    }
    if (_doneRatio != issue.doneRatio) {
      fields['done_ratio'] = _doneRatio;
    }
    if (_customChanged.isNotEmpty) {
      fields['custom_fields'] = [
        for (final id in _customChanged)
          {'id': id, 'value': _customValues[id] ?? ''},
      ];
    }
    final location = _location;
    if (_locationChanged && location != null) {
      fields['geojson'] = pointFeatureJson(location);
    }
    return fields;
  }

  Future<void> _save(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final fields = _changedFields();
    if (fields.isEmpty) {
      navigator.pop();
      return;
    }
    setState(() => _saving = true);
    try {
      await ref
          .read(issueUpdaterProvider)
          .submit(
            issueId: widget.issue.id,
            lockVersion: _lockVersion,
            fields: fields,
          );
      messenger.showSnackBar(SnackBar(content: Text(l10n.editIssueSaved)));
      if (mounted) {
        navigator.pop();
      }
    } on StaleIssueException {
      // The conflict already reloaded the document; adopt its fresh lock
      // version so a retry after review can succeed.
      var refreshed = _lockVersion;
      try {
        final fresh = await ref.read(
          issueDocumentProvider(widget.issue.id).future,
        );
        refreshed = fresh.lockVersion;
        // Offline right after a conflict: keep the old version; the next
        // retry surfaces the conflict again rather than crashing here.
        // ignore: avoid_catches_without_on_clauses
      } catch (_) {}
      if (mounted) {
        setState(() => _lockVersion = refreshed);
        messenger.showSnackBar(SnackBar(content: Text(l10n.issueConflictBody)));
      }
    } on Exception catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.editIssueFailed(errorText(l10n, error)))),
      );
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }
}
