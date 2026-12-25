import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../api/models/bundle.dart';
import '../../api/models/project_schema.dart';
import '../../capture/capture_defaults.dart';
import '../../capture/custom_field_values.dart';
import '../../capture/device_location.dart';
import '../../capture/exif_location.dart';
import '../../capture/issue_draft.dart';
import '../../capture/photo_copies.dart';
import '../../capture/queue/upload_queue.dart';
import '../../media/mime.dart';
import '../../shell/session_guard.dart';
import '../../widgets/error_text.dart';
import '../../widgets/load_error.dart';
import '../issues/issues_store.dart';
import 'capture_providers.dart';
import 'capture_steps.dart';
import 'capture_widgets.dart';
import 'custom_field_editor.dart';
import 'location_picker_screen.dart';
import 'steps/details_step.dart';
import 'steps/project_step.dart';
import 'steps/review_step.dart';

/// Where a draft location came from, shown as context under the coordinates.

/// The capture flow: photos first, then a minimal schema-driven form.
/// Required fields surface automatically; everything optional folds away.
class CaptureScreen extends ConsumerStatefulWidget {
  const CaptureScreen({this.initialPhotoPaths = const [], super.key});

  /// Image files to attach on open: the Android share target lands here
  /// with the shared photos already copied into the cache directory.
  final List<String> initialPhotoPaths;

  @override
  ConsumerState<CaptureScreen> createState() => _CaptureScreenState();
}

class _CaptureScreenState extends ConsumerState<CaptureScreen> {
  final _picker = ImagePicker();
  final _subjectController = TextEditingController();
  final _descriptionController = TextEditingController();

  final List<DraftPhoto> _photos = [];
  int? _projectId;
  int? _trackerId;
  LatLng? _location;
  CaptureLocationSource _locationSource = CaptureLocationSource.manual;
  bool _locating = false;
  bool _showOptionalFields = false;
  final Map<int, Object> _customFieldValues = {};
  CaptureStep _step = CaptureStep.photos;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialPhotoPaths.isNotEmpty) {
      unawaited(_loadSharedPhotos(widget.initialPhotoPaths));
    }
  }

  @override
  void dispose() {
    _subjectController.dispose();
    _descriptionController.dispose();
    super.dispose();
  }

  /// Attaches images handed over by the share target. Unreadable files are
  /// skipped; the user still lands on a working capture form.
  Future<void> _loadSharedPhotos(List<String> paths) async {
    final photos = <DraftPhoto>[];
    for (final path in paths) {
      try {
        final name = path.split('/').last;
        photos.add(
          DraftPhoto(
            filename: name,
            bytes: await takePhotoCopy(path),
            contentType: mimeForFilename(name),
          ),
        );
      } on Exception {
        continue;
      }
    }
    if (mounted) {
      await _ingestPhotos(photos);
    }
  }

  Future<void> _addPhoto(ImageSource source) async {
    final l10n = AppLocalizations.of(context);
    try {
      final images = source == ImageSource.gallery
          ? await _picker.pickMultiImage()
          : [await _picker.pickImage(source: source)].nonNulls.toList();
      final photos = <DraftPhoto>[];
      for (final image in images) {
        photos.add(
          DraftPhoto(
            filename: image.name,
            bytes: await takePickedPhoto(image),
            contentType: image.mimeType ?? mimeForFilename(image.name),
          ),
        );
      }
      if (mounted) {
        await _ingestPhotos(photos);
      }
      // Camera unavailable, permission denied, unreadable file: platform
      // exceptions here are user-visible situations, not programming errors.
      // ignore: avoid_catches_without_on_clauses
    } catch (error) {
      if (mounted) {
        setState(
          () =>
              _error = l10n.capturePhotoAddFailed(photoErrorText(l10n, error)),
        );
      }
    }
  }

  /// The shared intake path for picked and shared photos: attach them, then
  /// suggest a location from the first geotagged photo, falling back to the
  /// device position when permission is already granted; a permission
  /// dialog must never interrupt the photo flow uninvited.
  Future<void> _ingestPhotos(List<DraftPhoto> photos) async {
    for (final photo in photos) {
      if (!mounted) {
        return;
      }
      setState(() => _photos.add(photo));
      // First geotagged photo wins the location suggestion; the user can
      // still adjust or clear it.
      if (_location == null) {
        final suggested = await exifLocationOf(photo.bytes);
        if (suggested != null && mounted) {
          setState(() {
            _location = suggested;
            _locationSource = CaptureLocationSource.exif;
          });
        }
      }
    }
    if (photos.isNotEmpty && _location == null && mounted) {
      final fallback = await currentDeviceLocation();
      if (fallback != null && mounted && _location == null) {
        setState(() {
          _location = fallback;
          _locationSource = CaptureLocationSource.device;
        });
      }
    }
  }

  Future<void> _useCurrentLocation() async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _locating = true);
    final position = await currentDeviceLocation(requestPermission: true);
    if (!mounted) {
      return;
    }
    setState(() {
      _locating = false;
      if (position != null) {
        _location = position;
        _locationSource = CaptureLocationSource.device;
      }
    });
    if (position == null) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.captureLocationFailed)),
      );
    }
  }

  Future<void> _editLocation() async {
    final picked = await Navigator.push<LatLng>(
      context,
      MaterialPageRoute<LatLng>(
        builder: (context) => LocationPickerScreen(initial: _location),
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _location = picked;
        _locationSource = CaptureLocationSource.manual;
      });
    }
  }

  Future<void> _submit(
    ProjectSchema schema,
    int projectId,
    int trackerId,
  ) async {
    final l10n = AppLocalizations.of(context);
    final fields = schema
        .fieldsForTracker(trackerId)
        .where(
          (field) => supportedCustomFieldFormats.contains(field.fieldFormat),
        )
        .toList();
    if (_subjectController.text.trim().isEmpty) {
      setState(() => _error = l10n.captureSubjectRequired);
      return;
    }
    final values = normalizeCustomFieldValues(
      fields: fields,
      entered: _customFieldValues,
    );
    final missing = missingRequiredFields(fields: fields, values: values);
    if (missing.isNotEmpty) {
      setState(() => _error = l10n.captureFieldsRequired(missing.join(', ')));
      return;
    }
    final notNumeric = nonNumericFields(fields: fields, values: values);
    if (notNumeric.isNotEmpty) {
      setState(() => _error = l10n.captureFieldsNumeric(notNumeric.join(', ')));
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    final queue = ref.read(uploadQueueProvider.notifier);
    try {
      final draft = IssueDraft(
        projectId: projectId,
        trackerId: trackerId,
        subject: _subjectController.text.trim(),
        description: _descriptionController.text.trim(),
        location: _location,
        photos: List.of(_photos),
        customFieldValues: values,
      );
      final defaults = ref.read(captureDefaultsProvider);
      // The queue persists the draft before trying, so from here on nothing
      // the user entered can be lost, online or not.
      final issueId = await queue.submit(draft);
      // Next capture starts from what was just used.
      try {
        await defaults.remember(projectId: projectId, trackerId: trackerId);
        // A convenience; the report is saved, and an error here would invite
        // the user to send it again.
        // ignore: avoid_catches_without_on_clauses
      } catch (error) {
        debugPrint('Could not remember the last project: $error');
      }
      if (mounted) {
        ref
          ..invalidate(lastProjectProvider)
          ..invalidate(lastTrackerProvider(projectId));
        final messenger = ScaffoldMessenger.of(context);
        if (issueId != null) {
          messenger.showSnackBar(
            SnackBar(content: Text(l10n.captureCreated(issueId))),
          );
          context.pushReplacement('/issues/$issueId');
        } else {
          messenger.showSnackBar(
            SnackBar(content: Text(l10n.captureQueuedOffline)),
          );
          context.go('/home');
        }
      }
    } on QueueSubmitException catch (rejection) {
      // The server said no. This form still holds everything, so the copy in
      // the outbox goes; if the user has left, that copy is what remains.
      // A form on its way out is still mounted, but no longer on top.
      if (mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
        await queue.discard(rejection.draftId);
      }
      if (mounted) {
        setState(
          () => _error = l10n.captureSubmitFailed(
            reportFailureText(l10n, rejection.failure),
          ),
        );
      }
    } on StateError {
      // The queue refuses to enqueue without an active session; the guard
      // in build() is about to redirect, so keep the message readable.
      if (mounted) {
        setState(() => _error = l10n.captureNotConnected);
      }
      // The draft survives any failure; only success leaves the screen.
      // ignore: avoid_catches_without_on_clauses
    } catch (error) {
      if (mounted) {
        setState(
          () => _error = l10n.captureSubmitFailed(errorText(l10n, error)),
        );
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // Guard: this screen needs a session; state-driven like the rest of the
    // navigation.
    watchSessionEnd(ref, context);
    final issues = ref.watch(currentIssuesProvider);
    final projects =
        issues?.projectsForNewIssue(chosen: _projectId) ?? const [];
    // Effective selections: defaults are derived, never written during
    // build; state only changes on explicit user action. The last-used
    // project wins over the list head once known.
    final remembered = ref.watch(lastProjectProvider).value;
    final projectId =
        _projectId ??
        (projects.any((project) => project.id == remembered)
            ? remembered
            : (projects.isNotEmpty ? projects.first.id : null));

    if (projectId == null) {
      return Scaffold(
        appBar: AppBar(title: Text(l10n.captureTitle)),
        body: Center(child: Text(l10n.captureNoProjects)),
      );
    }

    // Watched once and shared by the body and the controls: two watches of
    // the same provider in one build is duplicated subscription work.
    final schemaState = ref.watch(projectSchemaProvider(projectId));

    return Scaffold(
      appBar: AppBar(title: Text(l10n.captureTitle)),
      body: Column(
        children: [
          CaptureStepHeader(step: _step),
          Expanded(
            child: schemaState.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => LoadError(
                error,
                retrying: schemaState.isLoading,
                onRetry: () => ref.invalidate(projectSchemaProvider(projectId)),
              ),
              data: (schema) => _buildStep(l10n, schema, projectId, projects),
            ),
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ),
          schemaState.maybeWhen(
            data: (schema) => _controls(l10n, schema, projectId),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
    );
  }

  /// The tracker in effect: explicit choice, then the one last used in this
  /// project, then the first; always one the user may create issues with.
  int? _effectiveTrackerId(ProjectSchema schema, int projectId) {
    final remembered = ref.watch(lastTrackerProvider(projectId)).value;
    return schema.trackerForNewIssue([_trackerId, remembered]);
  }

  Widget _buildStep(
    AppLocalizations l10n,
    ProjectSchema schema,
    int projectId,
    List<BundleProject> projects,
  ) {
    final trackerId = _effectiveTrackerId(schema, projectId);
    final body = switch (_step) {
      CaptureStep.photos => _photosStep(l10n),
      CaptureStep.location => _locationStep(),
      CaptureStep.project => _projectStep(schema, projects, projectId),
      CaptureStep.details =>
        trackerId == null
            ? Text(noTrackerText(l10n, schema))
            : _detailsStep(schema, trackerId),
      CaptureStep.review => _reviewStep(schema, projects, projectId),
    };
    return ListView(padding: const EdgeInsets.all(16), children: [body]);
  }

  Widget _photosStep(AppLocalizations l10n) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.captureStepPhotosHint),
        const SizedBox(height: 16),
        CapturePhotoStrip(
          photos: _photos,
          onCamera: _submitting ? null : () => _addPhoto(ImageSource.camera),
          onGallery: _submitting ? null : () => _addPhoto(ImageSource.gallery),
          onRemove: _submitting
              ? null
              : (index) => setState(() => _photos.removeAt(index)),
        ),
      ],
    );
  }

  Widget _locationStep() {
    return CaptureLocationCard(
      location: _location,
      source: _locationSource,
      locating: _locating,
      onEdit: _submitting ? null : _editLocation,
      onUseCurrent: _location != null || _submitting || _locating
          ? null
          : _useCurrentLocation,
      onClear: _location == null || _submitting
          ? null
          : () => setState(() {
              _location = null;
              _locationSource = CaptureLocationSource.manual;
            }),
    );
  }

  Widget _projectStep(
    ProjectSchema schema,
    List<BundleProject> projects,
    int projectId,
  ) {
    return CaptureProjectStep(
      projects: projects,
      projectId: projectId,
      schema: schema,
      trackerId: _effectiveTrackerId(schema, projectId),
      enabled: !_submitting,
      onProjectChanged: (value) => setState(() {
        _projectId = value;
        _trackerId = null;
        _customFieldValues.clear();
      }),
      onTrackerChanged: (value) => setState(() {
        // A tracker is chosen for this project, so that is a choice as well.
        _projectId = projectId;
        _trackerId = value;
        _customFieldValues.clear();
      }),
    );
  }

  Widget _reviewStep(
    ProjectSchema schema,
    List<BundleProject> projects,
    int projectId,
  ) {
    final trackerId = _effectiveTrackerId(schema, projectId);
    return CaptureReviewStep(
      photos: _photos,
      subject: _subjectController.text.trim(),
      projectName: projects
          .where((candidate) => candidate.id == projectId)
          .map((candidate) => candidate.name)
          .firstOrNull,
      trackerName: schema.trackers
          .where((candidate) => candidate.id == trackerId)
          .map((candidate) => candidate.name)
          .firstOrNull,
      location: _location,
      description: _descriptionController.text.trim(),
    );
  }

  /// Forward moves a step, or submits on the last one. Nothing blocks
  /// moving on: a step with nothing in it is a legitimate answer (no photo,
  /// no location), and the real validation still runs at submit.
  Widget _controls(AppLocalizations l10n, ProjectSchema schema, int projectId) {
    final isLast = _step == CaptureStep.review;
    return CaptureStepControls(
      busy: _submitting,
      onBack: _step == CaptureStep.photos
          ? null
          : () => setState(() {
              _error = null;
              _step = CaptureStep.values[CaptureStep.values.indexOf(_step) - 1];
            }),
      nextLabel: isLast ? l10n.captureSubmitButton : l10n.captureStepNext,
      onNext: () {
        if (!isLast) {
          setState(() {
            _error = null;
            // Seen and accepted, so it is a choice from here on: the default
            // can change when the projects are loaded again.
            if (_step == CaptureStep.project) {
              _projectId = projectId;
            }
            _step = CaptureStep.values[CaptureStep.values.indexOf(_step) + 1];
          });
          return;
        }
        final trackerId = _effectiveTrackerId(schema, projectId);
        if (trackerId == null) {
          // A project without a usable tracker cannot receive an issue; saying so
          // beats a Create button that silently does nothing.
          setState(() => _error = noTrackerText(l10n, schema));
          return;
        }
        _submit(schema, projectId, trackerId);
      },
    );
  }

  Widget _detailsStep(ProjectSchema schema, int trackerId) {
    return CaptureDetailsStep(
      subjectController: _subjectController,
      descriptionController: _descriptionController,
      fields: schema
          .fieldsForTracker(trackerId)
          .where(
            (field) => supportedCustomFieldFormats.contains(field.fieldFormat),
          )
          .toList(),
      values: _customFieldValues,
      enabled: !_submitting,
      showOptional: _showOptionalFields,
      onToggleOptional: () =>
          setState(() => _showOptionalFields = !_showOptionalFields),
      onFieldChanged: (fieldId, value) => setState(() {
        value == null
            ? _customFieldValues.remove(fieldId)
            : _customFieldValues[fieldId] = value;
      }),
    );
  }
}
