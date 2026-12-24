import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/src/capture/queue/queued_draft.dart';
import 'package:georeport/src/capture/queue/upload_queue.dart';
import 'package:georeport/src/connections/connection.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/features/connect/saved_connections_list.dart';
import 'package:georeport/src/time/issue_timer.dart';
import 'package:georeport/src/time/timers_notifier.dart';
import 'package:georeport/src/time/unanswered_time_entry.dart';
import 'package:georeport/src/time/unanswered_time_entry_store.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/in_memory_unanswered_store.dart';

const _connection = Connection(
  id: 'a',
  label: 'City of Example',
  baseUrl: 'https://a.example.org',
  authKind: ConnectionAuthKind.apiKey,
);

class _Manager extends ConnectionManager {
  _Manager({required this.complete});

  final bool complete;
  final removed = <String>[];

  @override
  Future<ConnectionsState> build() async =>
      const ConnectionsState(connections: [_connection]);

  @override
  Future<bool> remove(String connectionId) async {
    removed.add(connectionId);
    return complete;
  }
}

class _Queue extends UploadQueue {
  _Queue(this.connectionIds);

  final List<String> connectionIds;

  @override
  Future<List<QueuedDraft>> build() async => [
    for (final id in connectionIds)
      QueuedDraft(
        id: 'draft',
        connectionId: id,
        createdAt: DateTime.utc(2026, 12, 24),
        projectId: 4,
        trackerId: 1,
        subject: 'Fence',
      ),
  ];
}

class _Timers extends TimersNotifier {
  _Timers(this.connectionIds);

  final List<String?> connectionIds;

  @override
  Future<List<IssueTimer>> build() async => [
    for (final id in connectionIds)
      IssueTimer(
        connectionId: id,
        issueId: 1,
        projectId: 4,
        subject: 'Fence',
        startedAt: DateTime.utc(2026, 12, 24),
      ),
  ];
}

void main() {
  late AppLocalizations l10n;

  setUp(() async {
    l10n = await AppLocalizations.delegate.load(const Locale('en'));
  });

  Future<_Manager> openDialog(
    WidgetTester tester, {
    List<String> drafts = const [],
    List<String?> timers = const [],
    List<String> timeEntries = const [],
    bool complete = true,
  }) async {
    final store = InMemoryUnansweredStore();
    for (final (index, id) in timeEntries.indexed) {
      store.entries.add(
        UnansweredTimeEntry(
          key: '$index',
          connectionId: id,
          issueId: index,
          projectId: 4,
          payload: const {'hours': 1},
          createdAt: DateTime.utc(2026, 12, 24),
        ),
      );
    }
    final manager = _Manager(complete: complete);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connectionManagerProvider.overrideWith(() => manager),
          uploadQueueProvider.overrideWith(() => _Queue(drafts)),
          timersProvider.overrideWith(() => _Timers(timers)),
          unansweredTimeEntryStoreProvider.overrideWith((ref) async => store),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(
            body: SavedConnectionsList(connections: [_connection]),
          ),
        ),
      ),
    );
    await tester.tap(find.byIcon(Icons.adaptive.more));
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.connectRemoveTooltip));
    await tester.pumpAndSettle();
    return manager;
  }

  testWidgets('says which unsent work goes with the connection', (
    tester,
  ) async {
    final manager = await openDialog(
      tester,
      drafts: ['a', 'a', 'b'],
      timers: ['a', 'b'],
    );

    expect(find.textContaining('2 reports'), findsOneWidget);
    expect(find.textContaining('1 timer '), findsOneWidget);

    await tester.tap(find.text(l10n.cancelButton));
    await tester.pumpAndSettle();
    expect(manager.removed, isEmpty);
  });

  testWidgets('names the time the server has not confirmed', (tester) async {
    await openDialog(tester, timeEntries: ['a', 'b']);
    expect(find.textContaining('1 time entry'), findsOneWidget);
  });

  testWidgets('counts timers without a connection for the last one', (
    tester,
  ) async {
    await openDialog(tester, timers: [null, 'b']);
    expect(find.textContaining('1 timer '), findsOneWidget);
  });

  testWidgets('keeps the question short when nothing is lost', (tester) async {
    await openDialog(tester, drafts: ['b']);
    expect(
      find.text(l10n.connectRemoveMessage('City of Example')),
      findsOneWidget,
    );
  });

  testWidgets('tells when some data could not be deleted yet', (tester) async {
    final manager = await openDialog(tester, complete: false);
    await tester.tap(find.widgetWithText(FilledButton, 'Remove'));
    await tester.pumpAndSettle();

    expect(manager.removed, ['a']);
    expect(find.text(l10n.connectRemoveIncomplete), findsOneWidget);
  });
}
