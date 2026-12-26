import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../settings/location_permission.dart';
import 'step_frame.dart';

/// Says what the location is for before the system asks. Optional: the app
/// works without it, and the settings offer it again.
class LocationStep extends ConsumerStatefulWidget {
  const LocationStep({required this.onDone, super.key});

  final VoidCallback onDone;

  @override
  ConsumerState<LocationStep> createState() => _LocationStepState();
}

class _LocationStepState extends ConsumerState<LocationStep> {
  var _asking = false;

  Future<void> _allow() async {
    setState(() => _asking = true);
    try {
      await ref.read(locationPermissionServiceProvider).request();
    } on Exception {
      // Nothing is lost: the settings show the state and offer it again.
    }
    if (!mounted) {
      return;
    }
    ref.invalidate(locationPermissionProvider);
    widget.onDone();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return StepFrame(
      title: l10n.locationStepTitle,
      actions: [
        FilledButton(
          onPressed: _asking ? null : _allow,
          child: Text(l10n.settingsPermissionAllow),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _asking ? null : widget.onDone,
          child: Text(l10n.locationStepSkip),
        ),
      ],
      children: [
        Text(l10n.locationStepBody),
        const SizedBox(height: 16),
        Text(l10n.locationStepNote),
      ],
    );
  }
}
