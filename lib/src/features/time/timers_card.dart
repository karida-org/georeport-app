import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../connections/active_client.dart';
import '../../time/issue_timer.dart';
import '../../time/timers_notifier.dart';
import '../../time/unanswered_time_entry.dart';
import 'quick_log_sheet.dart';
import 'time_providers.dart';

/// The dashboard's timers card: the running timer ticking live, paused
/// timers beneath, pause/resume and log-time actions per timer, and time the
/// server has not confirmed. Renders nothing while there is none of these,
/// which is the normal state.
class TimersCard extends ConsumerWidget {
  const TimersCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final timers = ref.watch(activeTimersProvider);
    final elsewhere = ref.watch(runningElsewhereProvider);
    final unanswered = ref.watch(activeUnansweredProvider);
    if (timers.isEmpty && elsewhere == null && unanswered.isEmpty) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context);
    // Tick only while something runs; a paused card is static.
    final now = elsewhere != null || timers.any((timer) => timer.isRunning)
        ? (ref.watch(tickerProvider).value ?? DateTime.now().toUtc())
        : DateTime.now().toUtc();
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              l10n.timersCardTitle,
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final timer in timers) _TimerRow(timer: timer, now: now),
            if (elsewhere case (:final timer, :final connection))
              _ElsewhereRow(timer: timer, connection: connection, now: now),
            for (final entry in unanswered) _UnansweredRow(entry: entry),
          ],
        ),
      ),
    );
  }
}

class _TimerRow extends ConsumerWidget {
  const _TimerRow({required this.timer, required this.now});

  final IssueTimer timer;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final notifier = ref.read(timersProvider.notifier);
    final connectionId = ref.watch(activeConnectionIdProvider);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      onTap: () => context.push('/issues/${timer.issueId}'),
      title: Text(
        '#${timer.issueId} ${timer.subject}',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        formatElapsed(timer.elapsed(now)),
        style: TextStyle(
          fontFeatures: const [FontFeature.tabularFigures()],
          color: timer.isRunning ? Theme.of(context).colorScheme.primary : null,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            icon: Icon(timer.isRunning ? Icons.pause : Icons.play_arrow),
            tooltip: timer.isRunning
                ? l10n.timerPauseTooltip
                : l10n.timerStartTooltip,
            onPressed: () async {
              if (timer.isRunning) {
                await notifier.pause(connectionId, timer.issueId);
              } else {
                final paused = await notifier.start(
                  connectionId: connectionId,
                  issueId: timer.issueId,
                  projectId: timer.projectId,
                  subject: timer.subject,
                );
                if (paused != null && context.mounted) {
                  showAutoPauseUndo(context, ref, paused);
                }
              }
            },
          ),
          IconButton(
            icon: const Icon(Icons.check_circle_outline),
            tooltip: l10n.timeLogButton,
            onPressed: () => showQuickLogSheet(
              context,
              issueId: timer.issueId,
              projectId: timer.projectId,
            ),
          ),
        ],
      ),
    );
  }
}

/// Logged time without an answer. Opens the sheet, which can send it again.
class _UnansweredRow extends StatelessWidget {
  const _UnansweredRow({required this.entry});

  final UnansweredTimeEntry entry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: const Icon(Icons.sync_problem),
      title: Text(
        entry.notSent
            ? l10n.timeNotSentRow(entry.issueId, '${entry.payload['hours']}')
            : l10n.timeUnansweredRow(
                entry.issueId,
                '${entry.payload['hours']}',
              ),
      ),
      subtitle: Text(
        entry.notSent ? l10n.timeNotSentRowHint : l10n.timeUnansweredRowHint,
      ),
      onTap: () => showQuickLogSheet(
        context,
        issueId: entry.issueId,
        projectId: entry.projectId,
      ),
    );
  }
}

/// A timer running on another connection: its issue cannot be opened from
/// here, but it can be paused.
class _ElsewhereRow extends ConsumerWidget {
  const _ElsewhereRow({
    required this.timer,
    required this.connection,
    required this.now,
  });

  final IssueTimer timer;
  final String? connection;
  final DateTime now;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final elapsed = formatElapsed(timer.elapsed(now));
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(timer.subject, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(
        connection == null
            ? elapsed
            : '$elapsed\n${l10n.timerOnConnection(connection!)}',
      ),
      trailing: IconButton(
        icon: const Icon(Icons.pause),
        tooltip: l10n.timerPauseTooltip,
        onPressed: () => ref
            .read(timersProvider.notifier)
            .pause(timer.connectionId, timer.issueId),
      ),
    );
  }
}

/// h:mm:ss for a ticking timer.
String formatElapsed(Duration elapsed) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${elapsed.inHours}:${two(elapsed.inMinutes % 60)}:'
      '${two(elapsed.inSeconds % 60)}';
}

/// The one-running rule paused another timer; offer to switch back.
void showAutoPauseUndo(
  BuildContext context,
  WidgetRef ref,
  IssueTimer previous,
) {
  final l10n = AppLocalizations.of(context);
  final notifier = ref.read(timersProvider.notifier);
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(
      content: Text(l10n.timerPausedPrevious(previous.issueId)),
      action: SnackBarAction(
        label: l10n.undoButton,
        onPressed: () {
          final paused = notifier.timerFor(
            previous.connectionId,
            previous.issueId,
          );
          if (paused != null) {
            notifier.start(
              connectionId: paused.connectionId,
              issueId: paused.issueId,
              projectId: paused.projectId,
              subject: paused.subject,
            );
          }
        },
      ),
    ),
  );
}
