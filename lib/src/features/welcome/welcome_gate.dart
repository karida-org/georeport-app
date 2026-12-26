import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../brand/georeport_colors.dart';
import '../../terms/terms_acceptance.dart';
import '../settings/location_permission.dart';
import 'location_step.dart';
import 'terms_step.dart';

/// Covers the app until the current terms are accepted, then offers the
/// location permission once if it has not been decided.
///
/// Sits above the router, so no link, shared photo or notification gets
/// around it. The app below stays in place but still and out of reach.
class WelcomeGate extends ConsumerStatefulWidget {
  const WelcomeGate({required this.child, super.key});

  final Widget child;

  @override
  ConsumerState<WelcomeGate> createState() => _WelcomeGateState();
}

class _WelcomeGateState extends ConsumerState<WelcomeGate> {
  /// Set only right after accepting, so nobody else sees the location step.
  var _offerLocation = false;

  Future<void> _accept() async {
    var askable = false;
    try {
      final status = await ref.read(locationPermissionServiceProvider).status();
      askable = status == LocationPermissionState.askable;
    } on Exception {
      // Cannot be asked here; the app asks when it needs the location.
    }
    if (!mounted) {
      return;
    }
    setState(() => _offerLocation = askable);
    await ref.read(termsAcceptedProvider.notifier).accept();
  }

  @override
  Widget build(BuildContext context) {
    final accepted = ref.watch(termsAcceptedProvider).value;
    final cover = switch (accepted) {
      // The color of the system start screen, for the moment of reading.
      null => const ColoredBox(color: GeoreportColors.pine),
      false => TermsStep(onAccept: _accept),
      true when _offerLocation => LocationStep(
        onDone: () => setState(() => _offerLocation = false),
      ),
      true => null,
    };
    final covered = cover != null;
    return Stack(
      fit: StackFit.expand,
      children: [
        TickerMode(
          enabled: !covered,
          child: ExcludeFocus(
            excluding: covered,
            child: Offstage(offstage: covered, child: widget.child),
          ),
        ),
        ?cover,
      ],
    );
  }
}
