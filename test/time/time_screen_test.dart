import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/features/time/time_screen.dart';
import 'package:georeport/src/time/issue_timer.dart';
import 'package:georeport/src/time/timers_notifier.dart';
import 'package:georeport/src/time/unanswered_time_entry_store.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_connection_manager.dart';
import '../helpers/scripted_adapter.dart';

const _notOffered = 'This server does not offer time tracking for the app.';
const _noTimers = 'No timers yet. You can start one from an issue.';

class _Timers extends TimersNotifier {
  _Timers(this.timers);

  final List<IssueTimer> timers;

  @override
  Future<List<IssueTimer>> build() async => timers;
}

void main() {
  Future<ScriptedAdapter> open(
    WidgetTester tester, {
    Map<String, Object> features = const {},
    List<ScriptedReply> replies = const [],
    List<IssueTimer> timers = const [],
    FakeConnectionManager? manager,
  }) async {
    final session = scriptedSession('a', replies, features: features);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          timersProvider.overrideWith(() => _Timers(timers)),
          unansweredTimeEntriesProvider.overrideWith((ref) async => const []),
          connectionManagerProvider.overrideWith(
            () => manager ?? FakeConnectionManager(session.connection),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: TimeScreen()),
        ),
      ),
    );
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    return session.adapter;
  }

  testWidgets('says so when the server offers no time tracking', (
    tester,
  ) async {
    await open(tester);
    expect(find.text(_notOffered), findsOneWidget);
  });

  testWidgets('says where to start a timer', (tester) async {
    await open(tester, features: {'time_entry_create': true});
    expect(find.text(_noTimers), findsOneWidget);
  });

  testWidgets('says nothing next to a timer', (tester) async {
    await open(
      tester,
      timers: [
        IssueTimer(
          connectionId: 'a',
          issueId: 7,
          projectId: 1,
          subject: 'Fence',
          startedAt: DateTime.utc(2026, 12, 25),
        ),
      ],
    );
    expect(find.text('#7 Fence'), findsOneWidget);
    expect(find.text(_notOffered), findsNothing);
    expect(find.text(_noTimers), findsNothing);
  });

  testWidgets('says why the hours are missing, and loads them again', (
    tester,
  ) async {
    const hours = ScriptedReply(200, {
      'time_entries': <Object>[],
      'total_hours': 2,
    });
    final adapter = await open(
      tester,
      features: {'time_entries': true},
      replies: const [ScriptedReply(503, {}), hours, hours],
    );
    expect(find.text('My time'), findsOneWidget);
    expect(find.textContaining('503'), findsOneWidget);
    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(find.text(_noTimers), findsNothing);

    await tester.tap(find.byIcon(Icons.refresh));
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(find.text('Today 2 h · This week 2 h'), findsOneWidget);
    expect(adapter.requests, hasLength(3));
  });

  testWidgets('does not show the hours of the server before', (tester) async {
    const features = {'time_entries': true};
    const hours = ScriptedReply(200, {
      'time_entries': <Object>[],
      'total_hours': 2,
    });
    final manager = FakeConnectionManager(
      scriptedSession('a', const [hours, hours], features: features).connection,
    );
    await open(tester, manager: manager);
    expect(find.text('Today 2 h · This week 2 h'), findsOneWidget);

    manager.switchTo(
      scriptedSession('b', const [
        ScriptedReply(503, {}),
      ], features: features).connection,
    );
    await tester.pump();
    expect(find.textContaining('Today 2 h'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 10));
    }
    expect(find.textContaining('503'), findsOneWidget);
  });
}
