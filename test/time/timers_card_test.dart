import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/features/time/timers_card.dart';
import 'package:georeport/src/time/issue_timer.dart';
import 'package:georeport/src/time/timers_notifier.dart';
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
  Future<void> pause(String? connectionId, int issueId) async =>
      paused.add((connectionId, issueId));
}

void main() {
  testWidgets('a timer running on another connection can be paused', (
    tester,
  ) async {
    final timers = _Timers();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          timersProvider.overrideWith(() => timers),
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
