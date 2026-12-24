import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/api/models/current_user.dart';
import 'package:georeport/src/connections/connection_gate.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/features/issues/issues_store.dart';
import 'package:georeport/src/issues/issues_cache.dart';
import 'package:georeport/src/net/connectivity.dart';
import 'package:georeport/src/storage/documents.dart';

import '../helpers/fake_connection_manager.dart';
import '../helpers/scripted_adapter.dart';

/// Another account signs in on the same connection: what the one before could
/// see is neither shown nor kept.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory documents;

  setUp(() {
    documents = Directory.systemTemp.createTempSync('account_switch');
    addTearDown(() => documents.deleteSync(recursive: true));
  });

  Map<String, Object> bundle(int user, int project) => {
    'user': {'id': user, 'logged_in': true},
    'issues': {
      'unplaced': [
        {
          'id': project * 10,
          'project_id': project,
          'subject': 'Issue of $project',
          'status_id': 1,
          'tracker_id': 1,
          'lock_version': 0,
        },
      ],
    },
    'projects': [
      {'id': project, 'identifier': 'p$project', 'name': 'Project $project'},
    ],
  };

  ActiveConnection session(int user, List<ScriptedReply> replies) =>
      scriptedSession(
        'a',
        replies,
        currentUser: CurrentUser(id: user, displayName: 'User $user'),
      ).connection;

  /// The same connection with an account that nobody could read.
  ActiveConnection unknown(int signIn, List<ScriptedReply> replies) =>
      scriptedSession('a', replies, signIn: signIn).connection;

  final onlineProvider = NotifierProvider<_Online, bool>(_Online.new);

  Future<ProviderContainer> start(FakeConnectionManager manager) async {
    final container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        connectionManagerProvider.overrideWith(() => manager),
        documentsDirectoryProvider.overrideWith((ref) async => documents),
        isOnlineProvider.overrideWith((ref) => ref.watch(onlineProvider)),
      ],
    );
    addTearDown(container.dispose);
    await container.read(connectionManagerProvider.future);
    container.listen(issuesProvider, (_, _) {});
    return container;
  }

  List<int> projectsOf(ProviderContainer container) => [
    for (final project in container.read(currentIssuesProvider)!.allProjects)
      project.id,
  ];

  test('while the app runs', () async {
    final answer = Completer<void>();
    final manager = FakeConnectionManager(
      session(5, [ScriptedReply(200, bundle(5, 7))]),
    );
    final container = await start(manager);
    await container.read(issuesProvider.future);
    expect(projectsOf(container), [7]);

    manager.switchTo(
      session(6, [ScriptedReply.after(() => answer.future, 200, bundle(6, 8))]),
    );
    await pumpEventQueue();
    expect(container.read(currentIssuesProvider), isNull);

    answer.complete();
    await container.read(issuesProvider.future);
    expect(projectsOf(container), [8]);
    expect(container.read(issuesProvider).requireValue.byId.keys, [80]);
    expect(
      File('${documents.path}/issues-a.json').readAsStringSync(),
      isNot(contains('Project 7')),
    );
  });

  test('while the new list cannot be loaded', () async {
    final manager = FakeConnectionManager(
      session(5, [ScriptedReply(200, bundle(5, 7))]),
    );
    final container = await start(manager);
    await container.read(issuesProvider.future);

    manager.switchTo(
      session(6, [
        const ScriptedReply(500, {}),
        ScriptedReply(200, bundle(6, 8)),
      ]),
    );
    await expectLater(
      container.read(issuesProvider.future),
      throwsA(isA<DioException>()),
    );
    expect(container.read(currentIssuesProvider), isNull);

    // The next attempt starts anew instead of adding to the old list.
    await container.read(issuesProvider.notifier).refresh();
    await container.read(issuesProvider.future);
    expect(projectsOf(container), [8]);
  });

  test('while the list before is still being loaded again', () async {
    final never = Completer<void>();
    final manager = FakeConnectionManager(
      session(5, [ScriptedReply(200, bundle(5, 7))]),
    );
    final container = await start(manager);
    await container.read(issuesProvider.future);
    container.listen(currentIssuesProvider, (_, _) {});
    // Without a file, loading again has to wait for the server.
    File('${documents.path}/issues-a.json').deleteSync();
    ScriptedReply waiting(int user, int project) =>
        ScriptedReply.after(() => never.future, 200, bundle(user, project));
    manager.switchTo(session(5, [waiting(5, 7)]));
    await pumpEventQueue();
    expect(container.read(issuesProvider).isLoading, isTrue);
    expect(projectsOf(container), [7]);

    manager.switchTo(session(6, [waiting(6, 8)]));
    await pumpEventQueue();
    expect(container.read(currentIssuesProvider), isNull);
  });

  test('when neither account is known', () async {
    final answer = Completer<void>();
    final manager = FakeConnectionManager(
      unknown(0, [ScriptedReply(200, bundle(5, 7))]),
    );
    final container = await start(manager);
    await container.read(issuesProvider.future);

    // What signing in does; see the connection manager's tests.
    container.read(connectionGateProvider).signedIn('a');
    File('${documents.path}/issues-a.json').deleteSync();
    manager.switchTo(
      unknown(1, [ScriptedReply.after(() => answer.future, 200, bundle(6, 8))]),
    );
    await pumpEventQueue();
    expect(container.read(currentIssuesProvider), isNull);

    answer.complete();
    await container.read(issuesProvider.future);
    expect(projectsOf(container), [8]);
  });

  test('and loads by itself when the server is back', () async {
    final manager = FakeConnectionManager(
      session(5, [ScriptedReply(200, bundle(5, 7))]),
    );
    final container = await start(manager);
    await container.read(issuesProvider.future);
    manager.switchTo(
      session(6, [
        const ScriptedReply(500, {}),
        ScriptedReply(200, bundle(6, 8)),
      ]),
    );
    await expectLater(
      container.read(issuesProvider.future),
      throwsA(isA<DioException>()),
    );

    container.read(onlineProvider.notifier).set(false);
    await pumpEventQueue();
    container.read(onlineProvider.notifier).set(true);
    await pumpEventQueue();
    await container.read(issuesProvider.future);
    expect(projectsOf(container), [8]);
  });

  test('when an answer for the old one comes late', () async {
    final answer = Completer<void>();
    final manager = FakeConnectionManager(
      session(5, [ScriptedReply.after(() => answer.future, 200, bundle(5, 7))]),
    );
    final container = await start(manager);
    await pumpEventQueue();
    manager.switchTo(session(6, [ScriptedReply(200, bundle(6, 8))]));
    await container.read(issuesProvider.future);

    answer.complete();
    await pumpEventQueue();
    expect(projectsOf(container), [8]);
    final saved = await IssuesCache(IssuesCache.fileFor(documents, 'a'))
        .load(accountId: 6);
    expect(saved?.state.projects.map((p) => p.id), [8]);
  });

  test('when a refresh for the old one ends late', () async {
    final page = Completer<void>();
    final answer = Completer<void>();
    final manager = FakeConnectionManager(
      session(5, [
        ScriptedReply(200, bundle(5, 7)),
        ScriptedReply.after(() => page.future, 200, const {
          'user': {'id': 5, 'logged_in': true},
          'changes': <Object>[],
          'next_since': '2026-12-24T00:00:00Z',
          'more': false,
        }),
      ]),
    );
    final container = await start(manager);
    await container.read(issuesProvider.future);
    container.listen(currentIssuesProvider, (_, _) {});
    final refresh = container.read(issuesProvider.notifier).refresh();
    await pumpEventQueue();

    manager.switchTo(
      session(6, [ScriptedReply.after(() => answer.future, 200, bundle(6, 8))]),
    );
    await pumpEventQueue();
    page.complete();
    await refresh;
    await pumpEventQueue();
    expect(container.read(currentIssuesProvider), isNull);

    answer.complete();
    await container.read(issuesProvider.future);
    expect(projectsOf(container), [8]);
  });

  test('and after a restart', () async {
    final before = await start(
      FakeConnectionManager(session(5, [ScriptedReply(200, bundle(5, 7))])),
    );
    await before.read(issuesProvider.future);
    before.dispose();

    final after = await start(
      FakeConnectionManager(session(6, [ScriptedReply(200, bundle(6, 8))])),
    );
    await after.read(issuesProvider.future);
    expect(projectsOf(after), [8]);
  });

  test('the same account keeps its list, also without a network', () async {
    final before = await start(
      FakeConnectionManager(session(5, [ScriptedReply(200, bundle(5, 7))])),
    );
    await before.read(issuesProvider.future);
    before.dispose();

    final after = await start(
      FakeConnectionManager(
        session(5, [
          ScriptedReply.failing(
            (options) => throw const SocketException('offline'),
          ),
        ]),
      ),
    );
    await after.read(issuesProvider.future);
    expect(projectsOf(after), [7]);
  });
}

class _Online extends Notifier<bool> {
  @override
  bool build() => true;

  void set(bool online) => state = online;
}
