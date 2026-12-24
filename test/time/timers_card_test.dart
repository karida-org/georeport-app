import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/src/api/models/current_user.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/features/time/timers_card.dart';
import 'package:georeport/src/time/issue_timer.dart';
import 'package:georeport/src/time/timers_notifier.dart';
import 'package:georeport/src/time/unanswered_time_entry.dart';
import 'package:georeport/src/time/unanswered_time_entry_store.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_connection_manager.dart';

class _Timers extends TimersNotifier {
  final paused = <(String?, int)>[];

  @override
  Future<List<IssueTimer>> build() async => [
    IssueTimer(
      connectionId: 'b',
      issueId: 7,
      projectId: 1,
      subject: 'Fence',
      startedAt: DateTime.now().toUtc(),
      runningSince: DateTime.now().toUtc(),
    ),
  ];

  @override
  Future<void> pause(
    String? connectionId,
    int issueId, {
    DateTime? stretch,
  }) async => paused.add((connectionId, issueId));
}

class _Paused extends TimersNotifier {
  @override
  Future<List<IssueTimer>> build() async => const [];
}

void main() {
  testWidgets('shows the time the server has not confirmed', (tester) async {
    UnansweredTimeEntry entry(
      String connectionId,
      int issueId, {
      int? account,
      bool notSent = false,
    }) => UnansweredTimeEntry(
      key: '$issueId',
      connectionId: connectionId,
      issueId: issueId,
      projectId: 1,
      payload: const {'hours': 1.5},
      createdAt: DateTime.utc(2026, 12, 24),
      accountId: account,
      notSent: notSent,
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          timersProvider.overrideWith(_Paused.new),
          unansweredTimeEntriesProvider.overrideWith(
            (ref) async => [
              entry('a', 7, account: 5),
              entry('b', 8),
              entry('a', 10, account: 5, notSent: true),
              entry('a', 9, account: 6),
            ],
          ),
          connectionManagerProvider.overrideWith(
            () => FakeConnectionManager(
              scriptedSession(
                'a',
                [],
                currentUser: const CurrentUser(id: 5, displayName: 'Aoi Mori'),
              ).connection,
            ),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: TimersCard()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('#7: 1.5 h, not confirmed'), findsOneWidget);
    expect(find.text('#10: 1.5 h, not sent'), findsOneWidget);
    expect(find.textContaining('#8'), findsNothing);
    expect(find.textContaining('#9'), findsNothing);
  });

  testWidgets('a timer running on another connection can be paused', (
    tester,
  ) async {
    final timers = _Timers();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          timersProvider.overrideWith(() => timers),
          unansweredTimeEntriesProvider.overrideWith((ref) async => const []),
          connectionManagerProvider.overrideWith(
            () => FakeConnectionManager(scriptedSession('a', []).connection),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: TimersCard()),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.text('Fence'), findsOneWidget);
    expect(find.byTooltip('Log time'), findsNothing);
    await tester.tap(find.byTooltip('Pause timer'));

    expect(timers.paused, [('b', 7)]);
    await tester.pumpWidget(const SizedBox());
  });
}
