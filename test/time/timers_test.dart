import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/time/issue_timer.dart';
import 'package:georeport/src/time/timer_store.dart';
import 'package:georeport/src/time/timers_notifier.dart';

void main() {
  late Directory root;
  late TimerStore store;
  late DateTime now;
  late ProviderContainer container;

  setUp(() {
    root = Directory.systemTemp.createTempSync('timers_test');
    store = TimerStore(File('${root.path}/timers.json'));
    now = DateTime.utc(2026, 8, 12, 9);
    container = ProviderContainer(
      overrides: [
        timerStoreProvider.overrideWith((ref) async => store),
        clockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);
  });

  tearDown(() => root.deleteSync(recursive: true));

  Future<TimersNotifier> notifier() async {
    await container.read(timersProvider.future);
    return container.read(timersProvider.notifier);
  }

  test('starting a second timer pauses the first: one running, ever', () async {
    final timers = await notifier();
    await timers.start(
      connectionId: 'a',
      issueId: 1,
      projectId: 4,
      subject: 'Fence',
    );
    now = now.add(const Duration(minutes: 30));

    final paused = await timers.start(
      connectionId: 'a',
      issueId: 2,
      projectId: 4,
      subject: 'Pipe',
    );

    expect(paused?.issueId, 1, reason: 'the UI needs the paused id for undo');
    final state = container.read(timersProvider).value!;
    final fence = state.singleWhere((t) => t.issueId == 1);
    final pipe = state.singleWhere((t) => t.issueId == 2);
    expect(fence.isRunning, isFalse);
    expect(fence.elapsed(now), const Duration(minutes: 30));
    expect(pipe.isRunning, isTrue);
    expect(state.where((t) => t.isRunning).length, 1);
  });

  test('switching back resumes where the timer left off', () async {
    final timers = await notifier();
    await timers.start(
      connectionId: 'a',
      issueId: 1,
      projectId: 4,
      subject: 'Fence',
    );
    now = now.add(const Duration(minutes: 10));
    await timers.start(
      connectionId: 'a',
      issueId: 2,
      projectId: 4,
      subject: 'Pipe',
    );
    now = now.add(const Duration(minutes: 60));

    await timers.start(
      connectionId: 'a',
      issueId: 1,
      projectId: 4,
      subject: 'Fence',
    );
    now = now.add(const Duration(minutes: 5));

    final state = container.read(timersProvider).value!;
    final fence = state.singleWhere((t) => t.issueId == 1);
    final pipe = state.singleWhere((t) => t.issueId == 2);
    expect(fence.elapsed(now), const Duration(minutes: 15));
    expect(pipe.elapsed(now), const Duration(minutes: 60));
    expect(pipe.isRunning, isFalse);
  });

  test('total tracked time never exceeds wall clock', () async {
    final timers = await notifier();
    final wallStart = now;
    await timers.start(
      connectionId: 'a',
      issueId: 1,
      projectId: 4,
      subject: 'A',
    );
    now = now.add(const Duration(minutes: 20));
    await timers.start(
      connectionId: 'a',
      issueId: 2,
      projectId: 4,
      subject: 'B',
    );
    now = now.add(const Duration(minutes: 40));
    await timers.start(
      connectionId: 'a',
      issueId: 3,
      projectId: 4,
      subject: 'C',
    );
    now = now.add(const Duration(minutes: 15));

    final state = container.read(timersProvider).value!;
    final total = state.fold(Duration.zero, (sum, t) => sum + t.elapsed(now));
    expect(total, now.difference(wallStart));
  });

  test('starting an already-running timer is a no-op', () async {
    final timers = await notifier();
    await timers.start(
      connectionId: 'a',
      issueId: 1,
      projectId: 4,
      subject: 'Fence',
    );
    now = now.add(const Duration(minutes: 5));

    final paused = await timers.start(
      connectionId: 'a',
      issueId: 1,
      projectId: 4,
      subject: 'Fence',
    );

    expect(paused, isNull);
    expect(
      container
          .read(timersProvider)
          .value!
          .single
          .elapsed(now.add(const Duration(minutes: 5))),
      const Duration(minutes: 10),
    );
  });

  test('stop removes the timer and reports its total', () async {
    final timers = await notifier();
    await timers.start(
      connectionId: 'a',
      issueId: 1,
      projectId: 4,
      subject: 'Fence',
    );
    now = now.add(const Duration(minutes: 90));
    await timers.pause('a', 1);
    now = now.add(const Duration(minutes: 30));

    final elapsed = await timers.stop('a', 1);

    expect(
      elapsed,
      const Duration(minutes: 90),
      reason: 'paused time does not tick',
    );
    expect(container.read(timersProvider).value, isEmpty);
    expect(await timers.stop('a', 1), isNull);
  });

  test('the same issue number on two connections has two timers', () async {
    final timers = await notifier();
    await timers.start(
      connectionId: 'a',
      issueId: 1,
      projectId: 4,
      subject: 'Fence',
    );
    now = now.add(const Duration(minutes: 10));

    final paused = await timers.start(
      connectionId: 'b',
      issueId: 1,
      projectId: 9,
      subject: 'Bridge',
    );
    now = now.add(const Duration(minutes: 5));

    expect(paused?.connectionId, 'a', reason: 'one running, across all');
    expect(timers.timerFor('a', 1)?.elapsed(now), const Duration(minutes: 10));
    expect(timers.timerFor('b', 1)?.elapsed(now), const Duration(minutes: 5));

    expect(await timers.stop('b', 1), const Duration(minutes: 5));
    expect(timers.timerFor('a', 1)?.subject, 'Fence');
    expect(timers.timerFor('b', 1), isNull);
  });

  test('a timer from before connections were recorded is kept', () async {
    await store.save([
      IssueTimer(
        issueId: 1,
        projectId: 4,
        subject: 'Fence',
        startedAt: now,
        accumulated: const Duration(minutes: 7),
      ),
    ]);
    final timers = await notifier();

    expect(timers.timerFor('a', 1), isNotNull);
    await timers.start(
      connectionId: 'a',
      issueId: 1,
      projectId: 4,
      subject: 'Fence',
    );

    expect(timers.timerFor('a', 1)?.elapsed(now), const Duration(minutes: 7));
    expect(timers.timerFor('b', 1), isNull, reason: 'it has an owner now');
  });

  test('removing a connection drops its timers and no others', () async {
    await store.save([
      for (final id in ['a', 'b', null])
        IssueTimer(
          connectionId: id,
          issueId: 1,
          projectId: 4,
          subject: 'Fence',
          startedAt: now,
        ),
    ]);
    final timers = await notifier();

    await timers.removeFor('a', includeUnowned: false);
    expect((await store.load()).map((t) => t.connectionId), ['b', null]);

    await timers.removeFor('b', includeUnowned: true);
    expect(await store.load(), isEmpty);
  });

  test('changes made at the same time are all kept', () async {
    final timers = container.read(timersProvider.notifier);
    // The stored timers are still loading at this point.
    await Future.wait([
      for (final issueId in [1, 2, 3])
        timers.start(
          connectionId: 'a',
          issueId: issueId,
          projectId: 4,
          subject: 'Fence',
        ),
    ]);
    expect(await store.load(), hasLength(3));
  });

  test('timers survive a restart, running stretch included', () async {
    final timers = await notifier();
    await timers.start(
      connectionId: 'a',
      issueId: 1,
      projectId: 4,
      subject: 'Fence',
    );
    now = now.add(const Duration(minutes: 10));

    // A new container over the same store file is "the app restarted".
    final revived = ProviderContainer(
      overrides: [
        timerStoreProvider.overrideWith((ref) async => store),
        clockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(revived.dispose);
    final state = await revived.read(timersProvider.future);

    final fence = state.single;
    expect(
      fence.isRunning,
      isTrue,
      reason: 'a running timer keeps running across restarts',
    );
    expect(fence.elapsed(now), const Duration(minutes: 10));
  });

  test('the model roundtrips through JSON', () {
    final timer = IssueTimer(
      issueId: 7,
      connectionId: 'a',
      projectId: 4,
      subject: 'Fence',
      startedAt: DateTime.utc(2026, 8, 12, 9),
      accumulated: const Duration(minutes: 42),
      runningSince: DateTime.utc(2026, 8, 12, 10),
    );
    final revived = IssueTimer.fromJson(timer.toJson());
    expect(revived.issueId, 7);
    expect(revived.connectionId, 'a');
    expect(revived.projectId, 4);
    expect(revived.subject, 'Fence');
    expect(revived.startedAt, timer.startedAt);
    expect(revived.accumulated, timer.accumulated);
    expect(revived.runningSince, timer.runningSince);
  });
}
