import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/gtt_sync_client.dart';
import '../../connections/active_client.dart';
import '../../connections/connection_manager.dart';
import '../../time/issue_timer.dart';
import '../../time/timers_notifier.dart';
import '../../time/unanswered_time_entry.dart';
import '../../time/unanswered_time_entry_store.dart';

/// What the connected server offers for time tracking, so every entry point
/// degrades cleanly against servers without the contract.
final timeCapabilitiesProvider =
    Provider.autoDispose<({bool canList, bool canCreate})>((ref) {
      final capabilities = ref
          .watch(connectionManagerProvider)
          .value
          ?.active
          ?.capabilities;
      return (
        canList: capabilities?.supports('time_entries') ?? false,
        canCreate: capabilities?.supports('time_entry_create') ?? false,
      );
    });

/// The timers of the active connection. Another connection's timers keep
/// their time, but they name issues this one does not have.
final activeTimersProvider = Provider.autoDispose<List<IssueTimer>>((ref) {
  final connectionId = ref.watch(activeConnectionIdProvider);
  return [
    for (final timer in ref.watch(timersProvider).value ?? const <IssueTimer>[])
      if (timer.belongsTo(connectionId)) timer,
  ];
});

/// Time of the account on the active connection that the server has not confirmed.
final activeUnansweredProvider =
    Provider.autoDispose<List<UnansweredTimeEntry>>((ref) {
      final session = ref.watch(connectionManagerProvider).value?.active;
      return [
        for (final entry
            in ref.watch(unansweredTimeEntriesProvider).value ??
                const <UnansweredTimeEntry>[])
          if (entry.belongsTo(session?.connection.id, session?.currentUser?.id))
            entry,
      ];
    });

/// The running timer when it belongs to another saved connection, with that
/// connection's name. It keeps counting, so the user has to be able to see
/// and pause it here.
final runningElsewhereProvider =
    Provider.autoDispose<({IssueTimer timer, String? connection})?>((ref) {
      final connectionId = ref.watch(activeConnectionIdProvider);
      final running = (ref.watch(timersProvider).value ?? const <IssueTimer>[])
          .where((timer) => timer.isRunning && !timer.belongsTo(connectionId))
          .firstOrNull;
      if (running == null) {
        return null;
      }
      final owner = ref
          .watch(connectionManagerProvider)
          .value
          ?.connections
          .where((connection) => connection.id == running.connectionId)
          .firstOrNull;
      return (timer: running, connection: owner?.label);
    });

/// One tick per second while watched; drives the running timer display.
final tickerProvider = StreamProvider.autoDispose<DateTime>(
  (ref) => Stream<DateTime>.periodic(
    const Duration(seconds: 1),
    (_) => DateTime.now().toUtc(),
  ),
);

/// Hours logged today and this week (Monday start), from the contract's
/// own-entries index. Invalidated after every successful quick log. Kept per
/// client, so that hours from one server or account never stand in for
/// another's.
final myTimeSummaryProvider = FutureProvider.autoDispose
    .family<({double today, double week}), GttSyncClient>((ref, client) async {
      final now = DateTime.now();
      final today = DateTime(now.year, now.month, now.day);
      final weekStart = today.subtract(Duration(days: today.weekday - 1));
      final todayPage = await client.timeEntries(from: today, to: today);
      final weekPage = await client.timeEntries(from: weekStart, to: today);
      return (today: todayPage.totalHours, week: weekPage.totalHours);
    });
