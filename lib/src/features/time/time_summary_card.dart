import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../connections/active_client.dart';
import '../../widgets/error_text.dart';
import 'time_providers.dart';

/// Today's and this week's logged hours, from the contract's own-entries
/// index. Hidden on servers without the time-entry contract; says why when the
/// hours cannot be loaded, for example offline.
class TimeSummaryCard extends ConsumerWidget {
  const TimeSummaryCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!ref.watch(timeCapabilitiesProvider).canList) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    final hoursOf = myTimeSummaryProvider(ref.watch(activeClientProvider));
    final summary = ref.watch(hoursOf);
    final data = summary.value;
    String hours(double value) => value == value.roundToDouble()
        ? value.toStringAsFixed(0)
        : value.toStringAsFixed(2);
    return Card(
      child: ListTile(
        leading: const Icon(Icons.schedule),
        title: Text(l10n.timeSummaryTitle),
        subtitle: switch (summary) {
          _ when data != null => Text(
            l10n.timeSummaryLine(hours(data.today), hours(data.week)),
          ),
          AsyncValue(:final error?) => Text(errorText(l10n, error)),
          _ => const LinearProgressIndicator(),
        },
        trailing: IconButton(
          icon: const Icon(Icons.refresh),
          tooltip: l10n.issuesRefreshTooltip,
          onPressed: () => ref.invalidate(hoursOf),
        ),
      ),
    );
  }
}
