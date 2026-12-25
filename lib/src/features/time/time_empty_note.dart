import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../connections/connection_manager.dart';
import '../../time/timers_notifier.dart';
import '../../time/unanswered_time_entry_store.dart';
import 'time_providers.dart';

/// Says why the Time tab is empty: the server has no hours to show and there
/// is no timer either. Renders nothing while another card has something, or
/// while it is not known yet whether one has.
class TimeEmptyNote extends ConsumerWidget {
  const TimeEmptyNote({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connected =
        ref.watch(connectionManagerProvider).value?.active != null;
    final offered = ref.watch(timeCapabilitiesProvider);
    final settled =
        !ref.watch(timersProvider).isLoading &&
        !ref.watch(unansweredTimeEntriesProvider).isLoading;
    if (!connected ||
        !settled ||
        offered.canList ||
        ref.watch(activeTimersProvider).isNotEmpty ||
        ref.watch(runningElsewhereProvider) != null ||
        ref.watch(activeUnansweredProvider).isNotEmpty) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    return Padding(
      padding: const EdgeInsets.all(24),
      child: Text(
        offered.canCreate ? l10n.timeNoTimers : l10n.timeNotOffered,
        textAlign: TextAlign.center,
      ),
    );
  }
}
