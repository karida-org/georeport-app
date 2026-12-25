import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/capture/issue_draft.dart';
import 'package:georeport/src/capture/queue/draft_store.dart';
import 'package:georeport/src/capture/queue/queued_draft.dart';
import 'package:georeport/src/capture/queue/upload_queue.dart';
import 'package:georeport/src/connections/connection_gate.dart';
import 'package:georeport/src/connections/connection_manager.dart';

import '../../helpers/fake_connection_manager.dart';
import '../../helpers/scripted_adapter.dart';

const _created = ScriptedReply(201, {
  'issue': {'id': 100},
});

void main() {
  late Directory root;
  late DraftStore store;

  setUp(() {
    root = Directory.systemTemp.createTempSync('upload_queue_test');
    store = DraftStore(root);
  });
  tearDown(() => root.deleteSync(recursive: true));

  Future<ProviderContainer> start(
    ActiveConnection? active, {
    bool untilBuilt = true,
  }) async {
    final container = ProviderContainer(
      overrides: [
        connectionManagerProvider.overrideWith(
          () => FakeConnectionManager(active),
        ),
        draftStoreProvider.overrideWith((ref) async => store),
        connectivityChangesProvider.overrideWith(
          (ref) => const Stream<List<ConnectivityResult>>.empty(),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(connectionManagerProvider.future);
    // Something has to listen, as the outbox banner does in the app.
    container.listen(uploadQueueProvider, (_, _) {});
    if (untilBuilt) {
      await container.read(uploadQueueProvider.future);
    }
    return container;
  }

  void switchTo(ProviderContainer container, ActiveConnection active) =>
      (container.read(
        connectionManagerProvider.notifier,
      ) as FakeConnectionManager).switchTo(active);

  Future<void> park(String id, {required String connectionId}) => store.save(
    QueuedDraft(
      id: id,
      connectionId: connectionId,
      createdAt: DateTime.now().toUtc(),
      projectId: 1,
      trackerId: 2,
      subject: 'Draft $id',
    ),
  );

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 150));

  /// Waits for something that has to happen, however busy the machine is.
  Future<void> until(FutureOr<bool> Function() reached) async {
    for (var i = 0; i < 500 && !await reached(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  const draft = IssueDraft(projectId: 1, trackerId: 2, subject: 'Pothole');

  test('a rejected report stays in the outbox for a user who left the '
      'form', () async {
    final a = scriptedSession('a', [
      const ScriptedReply(422, {
        'errors': ['Inspector cannot be blank'],
      }),
    ]);
    final container = await start(a.connection);

    await expectLater(
      container.read(uploadQueueProvider.notifier).submit(draft),
      throwsA(
        isA<QueueSubmitException>()
            .having((e) => e.failure.text, 'text', 'Inspector cannot be blank')
            .having((e) => e.draftId, 'draftId', isNotEmpty),
      ),
    );

    expect((await store.list()).single.state, QueuedDraftState.failed);
  });

  test('takes no report from a session that a new sign-in replaced', () async {
    final a = scriptedSession('a', [_created]);
    final container = await start(a.connection);
    await settle();
    container.read(connectionGateProvider).signedIn('a');

    await expectLater(
      container.read(uploadQueueProvider.notifier).submit(draft),
      throwsA(isA<SessionReplacedException>()),
    );

    expect(await store.list(), isEmpty);
    expect(a.adapter.requests, isEmpty);
  });

  test('a switch in the middle of a pass never sends a draft to the other '
      'instance', () async {
    await park('1', connectionId: 'a');
    await park('2', connectionId: 'a');
    final gate = Completer<void>();
    final a = scriptedSession('a', [
      ScriptedReply.after(() => gate.future, 201, _created.body),
    ]);
    final b = scriptedSession('b', [_created]);
    final container = await start(a.connection);
    await until(() => a.adapter.requests.isNotEmpty);
    expect(a.adapter.requests, hasLength(1), reason: 'first draft in flight');

    switchTo(container, b.connection);
    gate.complete();
    await until(() async => (await store.list()).length == 1);
    await settle();

    expect(b.adapter.requests, isEmpty);
    expect((await store.list()).single.connectionId, 'a');
  });

  test('parked drafts move once their connection becomes active', () async {
    await park('1', connectionId: 'a');
    final container = await start(null);
    await settle();
    final a = scriptedSession('a', [_created]);

    switchTo(container, a.connection);
    await until(() async => (await store.list()).isEmpty);

    expect(a.adapter.requests, hasLength(1));
    expect(await store.list(), isEmpty);
  });

  test('discarding says whether the issue may exist already', () async {
    final a = scriptedSession('a', [_created]);
    final container = await start(a.connection);
    final queue = container.read(uploadQueueProvider.notifier);
    await park('1', connectionId: 'other');
    final entry = (await store.list()).single;

    expect(await queue.discard('1'), isFalse);
    await store.save(entry.copyWith(state: QueuedDraftState.creating));
    expect(await queue.discard('1'), isTrue);
  });

  test('photos added while the outbox starts are not swept away', () async {
    final a = scriptedSession('a', [
      const ScriptedReply(201, {
        'upload': {'token': 't'},
      }),
      _created,
    ]);
    // Leftovers make the sweep take a moment.
    for (var i = 0; i < 50; i++) {
      Directory('${root.path}/orphan$i').createSync();
    }
    final container = await start(a.connection, untilBuilt: false);

    final issueId = await container
        .read(uploadQueueProvider.notifier)
        .submit(
          IssueDraft(
            projectId: 1,
            trackerId: 2,
            subject: 'Pothole',
            photos: [
              DraftPhoto(
                filename: 'a.png',
                bytes: Uint8List.fromList([1]),
                contentType: 'image/png',
              ),
            ],
          ),
        );

    expect(issueId, 100);
  });
}
