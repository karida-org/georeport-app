import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/api/models/answered_user.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/features/issues/issues_store.dart';
import 'package:georeport/src/net/connectivity.dart';
import 'package:georeport/src/storage/documents.dart';

import '../helpers/fake_connection_manager.dart';
import '../helpers/scripted_adapter.dart';

Map<String, Object> _issue(int id) => {
  'id': id,
  'project_id': 7,
  'subject': 'Issue $id',
  'status_id': 1,
  'tracker_id': 1,
  'lock_version': 0,
};

Map<String, Object> _bundle(int issue) => {
  'issues': {
    'unplaced': [_issue(issue)],
  },
  'projects': [
    {'id': 7, 'identifier': 'p7', 'name': 'Project 7'},
  ],
};

Map<String, Object> _changes(int issue, {int? user}) => {
  if (user != null) 'user': {'id': user, 'logged_in': true},
  'issues': [_issue(issue)],
  'next_since': 'cursor-of-$issue',
  'more': false,
};

/// Answers that come after the user has moved on to another connection.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory documents;
  late FakeConnectionManager manager;
  late ProviderContainer container;

  Future<void> start(ActiveConnection session) async {
    documents = Directory.systemTemp.createTempSync('issues_switch');
    addTearDown(() => documents.deleteSync(recursive: true));
    manager = FakeConnectionManager(session);
    container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        connectionManagerProvider.overrideWith(() => manager),
        documentsDirectoryProvider.overrideWith((ref) async => documents),
        isOnlineProvider.overrideWithValue(true),
      ],
    );
    addTearDown(container.dispose);
    await container.read(connectionManagerProvider.future);
    container.listen(issuesProvider, (_, _) {});
    await container.read(issuesProvider.future);
  }

  Future<void> refresh() => container.read(issuesProvider.notifier).refresh();
  Set<int> held() =>
      container.read(issuesProvider).requireValue.byId.keys.toSet();
  String cacheOf(String id) =>
      File('${documents.path}/issues-$id.json').readAsStringSync();

  for (final (what, status) in [('answer', 200), ('refusal', 400)]) {
    test(
      'a late $what does not touch the list of another connection',
      () async {
        final answer = Completer<void>();
        final a = scriptedSession('a', [
          ScriptedReply(200, _bundle(1)),
          ScriptedReply.after(() => answer.future, status, _changes(2)),
          ScriptedReply(200, _bundle(3)),
        ]);
        final b = scriptedSession('b', [ScriptedReply(200, _bundle(9))]);
        await start(a.connection);

        final late = refresh();
        await pumpEventQueue();
        manager.switchTo(b.connection);
        await container.read(issuesProvider.future);
        expect(held(), {9});
        answer.complete();
        await late;
        await pumpEventQueue();

        expect(held(), {9});
        expect(cacheOf('b'), contains('Issue 9'));
        expect(cacheOf('b'), isNot(contains('Issue 2')));
        expect(cacheOf('a'), contains('Issue 1'));
        expect(a.adapter.requests, hasLength(2));
      },
    );
  }

  test('a refresh waits for the list of the new connection', () async {
    final loaded = Completer<void>();
    final b = scriptedSession('b', [
      ScriptedReply.after(() => loaded.future, 200, _bundle(9)),
    ]);
    await start(
      scriptedSession('a', [ScriptedReply(200, _bundle(1))]).connection,
    );

    manager.switchTo(b.connection);
    await pumpEventQueue();
    final refreshing = refresh();
    await pumpEventQueue();
    loaded.complete();
    await refreshing;

    expect(held(), {9});
    expect(b.adapter.requests, hasLength(1));
  });

  test('two refreshes at once do not trust two accounts', () async {
    final asked = Completer<void>();
    final a = scriptedSession('a', [
      ScriptedReply(200, _bundle(1)),
      ScriptedReply(200, _changes(1, user: 5)),
      ScriptedReply(200, _changes(2, user: 6)),
      ScriptedReply.after(() => asked.future, 403, const {}),
      ScriptedReply.after(() => asked.future, 403, const {}),
    ]);
    await start(a.connection);

    final first = refresh();
    final second = expectLater(
      refresh(),
      throwsA(isA<OtherAccountException>()),
    );
    await pumpEventQueue();
    expect(a.adapter.requests, hasLength(5));
    asked.complete();
    await first;
    await second;

    expect(held(), {1});
  });
}
