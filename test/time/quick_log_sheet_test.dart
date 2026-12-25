import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/src/api/models/current_user.dart';
import 'package:georeport/src/api/models/project_schema.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/features/capture/capture_providers.dart';
import 'package:georeport/src/features/time/quick_log_sheet.dart';
import 'package:georeport/src/time/issue_timer.dart';
import 'package:georeport/src/time/time_entry_logger.dart';
import 'package:georeport/src/time/timers_notifier.dart';
import 'package:georeport/src/time/unanswered_time_entry.dart';
import 'package:georeport/src/time/unanswered_time_entry_store.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_connection_manager.dart';
import '../helpers/in_memory_unanswered_store.dart';
import '../helpers/scripted_adapter.dart';

/// Keeps what a test puts on it; nothing is stored.
class _FakeTimers extends TimersNotifier {
  Duration tracked = Duration.zero;
  String id = 'first';
  bool full = false;

  @override
  Future<List<IssueTimer>> build() async => const [];

  @override
  IssueTimer? timerFor(String? connectionId, int issueId) =>
      tracked == Duration.zero
      ? null
      : IssueTimer(
          id: id,
          connectionId: connectionId,
          issueId: issueId,
          projectId: 4,
          subject: 'Fence',
          startedAt: DateTime.now().toUtc(),
          accumulated: tracked,
        );

  @override
  Future<void> takeOff(
    String? connectionId,
    int issueId,
    Duration logged, {
    required String? timerId,
    DateTime? stretch,
  }) async {
    if (full) {
      throw const FileSystemException('full');
    }
  }

  @override
  Future<Duration?> stop(String? connectionId, int issueId) async => null;

  @override
  Future<void> pause(
    String? connectionId,
    int issueId, {
    DateTime? stretch,
  }) async {}
}

String _isMissing(AppLocalizations l10n) => l10n.timeUnansweredIsMissing;

void main() {
  late AppLocalizations l10n;
  late InMemoryUnansweredStore store;
  late _FakeTimers timers;

  setUp(() async {
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
    store = InMemoryUnansweredStore();
  });

  Future<ScriptedAdapter> open(
    WidgetTester tester,
    List<ScriptedReply> replies, {
    bool keyed = true,
    bool schema = true,
    Duration tracked = Duration.zero,
    String? baseUrl,
    CurrentUser? user,
  }) async {
    final server = scriptedSession(
      'a',
      replies,
      baseUrl: baseUrl,
      features: {TimeEntryLogger.capability: keyed},
      currentUser: user,
    );
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          connectionManagerProvider.overrideWith(
            () => FakeConnectionManager(server.connection),
          ),
          timersProvider.overrideWith(
            () => timers = _FakeTimers()..tracked = tracked,
          ),
          unansweredTimeEntryStoreProvider.overrideWith((ref) async => store),
          projectSchemaProvider.overrideWith(
            (ref, id) async => !schema
                ? throw StateError('not a member any more')
                : ProjectSchema.fromJson(const {
                    'time_entry': {
                      'can_log_time': true,
                      'activities': [
                        {'id': 9, 'name': 'Inspection'},
                      ],
                    },
                  }),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Consumer(
            builder: (context, ref, _) {
              ref.watch(connectionManagerProvider);
              return Scaffold(
                body: TextButton(
                  onPressed: () =>
                      showQuickLogSheet(context, issueId: 1, projectId: 4),
                  child: const Text('open'),
                ),
              );
            },
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    return server.adapter;
  }

  Finder hours() => find.widgetWithText(TextField, l10n.timeHoursLabel);
  Finder button(String label) => find.widgetWithText(FilledButton, label);

  Future<void> submit(WidgetTester tester, String label) async {
    await tester.tap(button(label));
    await tester.pumpAndSettle();
  }

  final lost = ScriptedReply.failing(
    (options) => DioException.connectionError(
      requestOptions: options,
      reason: 'connection lost',
    ),
  );

  testWidgets('an unconfirmed entry comes back as it was sent', (tester) async {
    final first = await open(tester, [lost]);
    await tester.enterText(hours(), '1.5');
    await submit(tester, l10n.timeLogButton);

    expect(find.text(l10n.timeUnanswered), findsOneWidget);
    expect(find.text(l10n.errorConnection), findsOneWidget);
    expect(find.textContaining('DioException'), findsNothing);
    expect(tester.widget<TextField>(hours()).enabled, isFalse);

    // Another start of the app, another time the sheet is opened.
    final second = await open(tester, [
      const ScriptedReply(200, {'id': 31}),
    ]);
    expect(tester.widget<TextField>(hours()).controller!.text, '1.5');
    await submit(tester, l10n.timeSendAgainButton);

    expect(find.text(l10n.timeLogged), findsOneWidget);
    expect(second.requests.single.body, first.requests.single.body);
    expect(
      second.requests.single.headers['Idempotency-Key'],
      first.requests.single.headers['Idempotency-Key'],
    );
    expect(store.entries, isEmpty);
  });

  final offline = ScriptedReply.failing(
    (options) => DioException.connectionError(
      requestOptions: options,
      reason: 'no network',
      error: const SocketException('no network'),
    ),
  );

  testWidgets('says that an entry was not sent, and lets it change', (
    tester,
  ) async {
    await open(tester, [offline]);
    await tester.enterText(hours(), '1.5');
    await submit(tester, l10n.timeLogButton);

    expect(find.text(l10n.timeNotSent), findsOneWidget);
    expect(find.text(l10n.timeUnanswered), findsNothing);
    expect(find.text(l10n.timeUnansweredIsThere), findsNothing);
    expect(button(l10n.timeSendAgainButton), findsOneWidget);

    // The same after another start of the app.
    final second = await open(tester, [
      const ScriptedReply(201, {'id': 31}),
    ]);
    expect(find.text(l10n.timeNotSent), findsOneWidget);
    await tester.tap(find.text(l10n.timeNotSentChange));
    await tester.pumpAndSettle();
    await tester.enterText(hours(), '2');
    await submit(tester, l10n.timeLogButton);

    expect((second.requests.single.body! as Map)['hours'], 2);
    expect(store.entries, isEmpty);
  });

  testWidgets('does not say so any more while the entry is being sent', (
    tester,
  ) async {
    await open(tester, [offline]);
    await tester.enterText(hours(), '1.5');
    await submit(tester, l10n.timeLogButton);

    final answer = Completer<void>();
    await open(tester, [
      ScriptedReply.after(() => answer.future, 201, const {'id': 31}),
    ]);
    await tester.tap(button(l10n.timeSendAgainButton));
    await tester.pump();
    await tester.pump();
    expect(find.text(l10n.timeNotSent), findsNothing);

    answer.complete();
    await tester.pumpAndSettle();
    expect(find.text(l10n.timeLogged), findsOneWidget);
  });

  testWidgets('says why a repeat was refused without the project', (
    tester,
  ) async {
    await open(tester, [offline]);
    await tester.enterText(hours(), '1.5');
    await submit(tester, l10n.timeLogButton);
    await open(tester, [
      const ScriptedReply(403, {'error': 'No longer allowed'}),
    ], schema: false);
    await submit(tester, l10n.timeSendAgainButton);

    expect(find.textContaining('No longer allowed'), findsOneWidget);
    expect(store.entries, isEmpty);
  });

  testWidgets('an entry that was not sent can be deleted without the project', (
    tester,
  ) async {
    await open(tester, [offline]);
    await tester.enterText(hours(), '1.5');
    await submit(tester, l10n.timeLogButton);
    await open(tester, [], schema: false, keyed: false);

    expect(find.text(l10n.timeNotSentChanged), findsOneWidget);
    await tester.tap(find.text(l10n.timeNotSentDelete));
    await tester.pumpAndSettle();
    expect(store.entries, isEmpty);
  });

  testWidgets('says when the server cannot take time now', (tester) async {
    await open(tester, [const ScriptedReply(503)]);
    await tester.enterText(hours(), '2');
    await submit(tester, l10n.timeLogButton);

    expect(find.text(l10n.timeServerNotReady), findsOneWidget);
    expect(button(l10n.timeSendAgainButton), findsOneWidget);
  });

  testWidgets('says when the entry was logged and is gone', (tester) async {
    await open(tester, [lost, const ScriptedReply(410)]);
    await tester.enterText(hours(), '2');
    await submit(tester, l10n.timeLogButton);
    await submit(tester, l10n.timeSendAgainButton);

    expect(find.text(l10n.timeLoggedButGone), findsOneWidget);
  });

  testWidgets('says when the timer still includes the time', (tester) async {
    await open(tester, [
      const ScriptedReply(201, {'id': 31}),
    ], tracked: const Duration(hours: 1));
    timers.full = true;
    await submit(tester, l10n.timeLogButton);

    expect(
      find.text('${l10n.timeLogged}\n${l10n.timeTimerKept(1)}'),
      findsOneWidget,
    );
    expect(hours(), findsNothing);
  });

  testWidgets('says so once when the sheet was opened again', (tester) async {
    final answer = Completer<void>();
    await open(tester, [
      ScriptedReply.after(() => answer.future, 201, const {'id': 31}),
    ], tracked: const Duration(hours: 1));
    timers.full = true;
    await tester.tap(button(l10n.timeLogButton));
    await tester.pump();
    tester.state<NavigatorState>(find.byType(Navigator)).pop();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('open'));
    await tester.pump(const Duration(seconds: 1));
    answer.complete();
    await tester.pumpAndSettle();

    final message = find.textContaining(l10n.timeTimerKept(1));
    expect(message, findsOneWidget);
    // Nor is it waiting behind the first one.
    await tester.pump(const Duration(seconds: 13));
    await tester.pumpAndSettle();
    expect(message, findsNothing);
  });

  testWidgets('says so also for an entry found on the server', (tester) async {
    await open(tester, [lost], tracked: const Duration(hours: 1));
    await submit(tester, l10n.timeLogButton);
    timers.full = true;
    await tester.tap(find.text(l10n.timeUnansweredIsThere));
    await tester.pumpAndSettle();

    expect(find.text(l10n.timeTimerKept(1)), findsOneWidget);
  });

  testWidgets('a refused entry can be corrected', (tester) async {
    await open(tester, [
      const ScriptedReply(422, {
        'errors': ['Hours is invalid'],
      }),
    ]);
    await tester.enterText(hours(), '2000');
    await submit(tester, l10n.timeLogButton);

    expect(find.textContaining('Hours is invalid'), findsOneWidget);
    expect(tester.widget<TextField>(hours()).enabled, isTrue);
    expect(button(l10n.timeLogButton), findsOneWidget);
  });

  testWidgets('waits for the same answer when it is opened again', (
    tester,
  ) async {
    final answer = Completer<void>();
    final server = await open(tester, [
      ScriptedReply.after(() => answer.future, 201, const {'id': 31}),
    ]);
    await tester.enterText(hours(), '2');
    await tester.tap(button(l10n.timeLogButton));
    await tester.pump();
    Navigator.of(tester.element(hours())).pop();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    final isMissing = find.widgetWithText(
      TextButton,
      l10n.timeUnansweredIsMissing,
    );
    expect(tester.widget<TextButton>(isMissing).onPressed, isNull);

    answer.complete();
    await tester.pumpAndSettle();
    expect(find.text(l10n.timeLogged), findsOneWidget);
    expect(server.requests, hasLength(1));
  });

  testWidgets('a correction refused in between can be corrected', (
    tester,
  ) async {
    // Of an older version, which did not keep the account.
    store.entries.add(
      UnansweredTimeEntry(
        key: 'first',
        connectionId: 'a',
        issueId: 1,
        projectId: 4,
        payload: const {'hours': 2},
        createdAt: DateTime.now().toUtc(),
      ),
    );
    final answer = Completer<void>();
    await open(tester, [
      ScriptedReply.after(() => answer.future, 422, const {}),
      const ScriptedReply(201, {'id': 31}),
    ], user: const CurrentUser(id: 5, displayName: 'Sora Field'));
    await tester.tap(find.text(l10n.timeUnansweredIsMissing));
    await tester.pumpAndSettle();
    await tester.enterText(hours(), '200');
    await tester.tap(button(l10n.timeLogButton));
    await tester.pump();
    Navigator.of(tester.element(hours())).pop();
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    answer.complete();
    await tester.pumpAndSettle();
    expect(store.entries, isEmpty);
    expect(tester.widget<TextField>(hours()).controller!.text, '200.0');

    await tester.enterText(hours(), '3');
    await tester.ensureVisible(button(l10n.timeLogButton));
    await submit(tester, l10n.timeLogButton);
    expect(find.text(l10n.timeLogged), findsOneWidget);
    expect(store.entries, isEmpty);
  });

  testWidgets('an entry found on the server closes the sheet', (tester) async {
    await open(tester, [lost]);
    await tester.enterText(hours(), '2');
    await submit(tester, l10n.timeLogButton);
    await tester.tap(find.text(l10n.timeUnansweredIsThere));
    await tester.pumpAndSettle();

    expect(store.entries, isEmpty);
    expect(hours(), findsNothing);
  });

  testWidgets('a discarded entry opens the form again', (tester) async {
    await open(tester, [lost]);
    await tester.enterText(hours(), '2');
    await submit(tester, l10n.timeLogButton);
    await tester.tap(find.text(l10n.timeUnansweredIsMissing));
    await tester.pumpAndSettle();

    expect(tester.widget<TextField>(hours()).enabled, isTrue);
    await tester.enterText(hours(), '3');
    // Closed before the corrected entry is sent, nothing is lost.
    expect(store.entries.single.payload['hours'], 2);
    await submit(tester, l10n.timeLogButton);
    expect(store.entries.single.payload['hours'], 3);
  });

  for (final (what, finish) in [('discarded', _isMissing), ('refused', null)]) {
    testWidgets('time tracked since then is in the form of a $what entry', (
      tester,
    ) async {
      await open(tester, [
        lost,
        const ScriptedReply(422, {
          'errors': ['Activity cannot be blank'],
        }),
      ], tracked: const Duration(hours: 2));
      expect(tester.widget<TextField>(hours()).controller!.text, '2.00');
      await submit(tester, l10n.timeLogButton);
      timers.tracked = const Duration(hours: 3);
      if (finish == null) {
        await submit(tester, l10n.timeSendAgainButton);
      } else {
        await tester.tap(find.text(finish(l10n)));
        await tester.pumpAndSettle();
      }

      expect(tester.widget<TextField>(hours()).controller!.text, '3.00');
      expect(button(l10n.timeLogButton), findsOneWidget);
    });
  }

  for (final (id, tracked, expected) in [
    ('second', const Duration(hours: 3), '4.00'),
    ('second', const Duration(seconds: 30), '1.02'),
    ('first', const Duration(hours: 1, seconds: 30), '1.0'),
  ]) {
    testWidgets('$tracked on the $id timer makes $expected h', (tester) async {
      await open(tester, [lost], tracked: const Duration(hours: 1));
      await submit(tester, l10n.timeLogButton);
      timers
        ..id = id
        ..tracked = tracked;
      await tester.tap(find.text(l10n.timeUnansweredIsMissing));
      await tester.pumpAndSettle();

      expect(tester.widget<TextField>(hours()).controller!.text, expected);
    });
  }

  testWidgets('an entry can be settled without the project', (tester) async {
    await open(tester, [lost]);
    await tester.enterText(hours(), '2');
    await submit(tester, l10n.timeLogButton);

    await open(tester, [
      const ScriptedReply(200, {'id': 31}),
    ], schema: false);
    expect(find.text(l10n.timeUnansweredIsMissing), findsOneWidget);
    await submit(tester, l10n.timeSendAgainButton);

    expect(find.text(l10n.timeLogged), findsOneWidget);
    expect(store.entries, isEmpty);
  });

  testWidgets('an entry that is not there ends without the project', (
    tester,
  ) async {
    await open(tester, [lost]);
    await tester.enterText(hours(), '2');
    await submit(tester, l10n.timeLogButton);

    await open(tester, [], schema: false);
    await tester.tap(find.text(l10n.timeUnansweredIsMissing));
    await tester.pumpAndSettle();

    expect(find.text(l10n.timeUnansweredIsMissing), findsNothing);
    expect(find.byType(BottomSheet), findsNothing);
    expect(store.entries, isEmpty);
  });

  testWidgets('does not offer a repeat that could log twice', (tester) async {
    await open(tester, [lost]);
    await tester.enterText(hours(), '2');
    await submit(tester, l10n.timeLogButton);
    await open(tester, [], keyed: false);

    expect(find.text(l10n.timeUnansweredCheck), findsOneWidget);
    expect(
      tester.widget<FilledButton>(button(l10n.timeSendAgainButton)).onPressed,
      isNull,
    );
  });

  testWidgets('says where to look when the connection has moved', (
    tester,
  ) async {
    final where = l10n.timeUnansweredServer('https://a.example.org');
    await open(tester, [lost]);
    await tester.enterText(hours(), '2');
    await submit(tester, l10n.timeLogButton);
    expect(find.text(where), findsNothing);
    final moved = await open(tester, [], baseUrl: 'https://b.example.org');

    expect(find.text(l10n.timeUnansweredCheck), findsOneWidget);
    expect(find.text(where), findsOneWidget);
    expect(
      tester.widget<FilledButton>(button(l10n.timeSendAgainButton)).onPressed,
      isNull,
    );
    expect(moved.requests, isEmpty);
  });

  testWidgets('an older server is used as before', (tester) async {
    final server = await open(tester, [lost], keyed: false);
    await tester.enterText(hours(), '2');
    await submit(tester, l10n.timeLogButton);

    expect(tester.widget<TextField>(hours()).enabled, isTrue);
    expect(button(l10n.timeLogButton), findsOneWidget);
    expect(server.requests.single.headers, isNot(contains('Idempotency-Key')));
    expect(store.entries, isEmpty);
  });
}
