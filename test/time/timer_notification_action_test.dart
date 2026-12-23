import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/time/timer_notification.dart';
import 'package:georeport/src/time/timer_notification_sync.dart';
import 'package:georeport/src/time/timer_store.dart';
import 'package:georeport/src/time/timers_notifier.dart';

import '../helpers/fake_connection_manager.dart';

final _refProvider = Provider<Ref>((ref) => ref);

void main() {
  late Directory root;
  late ProviderContainer container;
  final opened = <String>[];

  Future<void> act(TimerNotificationAction action) =>
      handleTimerAction(container.read(_refProvider), action, 1, opened.add);

  setUp(() async {
    opened.clear();
    root = Directory.systemTemp.createTempSync('timer_action_test');
    container = ProviderContainer(
      overrides: [
        timerStoreProvider.overrideWith(
          (ref) async => TimerStore(File('${root.path}/timers.json')),
        ),
        connectionManagerProvider.overrideWith(
          () => FakeConnectionManager(scriptedSession('a', []).connection),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(timersProvider.future);
  });

  tearDown(() => root.deleteSync(recursive: true));

  Future<void> startOn(String connectionId) => container
      .read(timersProvider.notifier)
      .start(
        connectionId: connectionId,
        issueId: 1,
        projectId: 4,
        subject: 'Fence',
      );

  test('opens the issue on the connection the timer belongs to', () async {
    await startOn('a');
    await act(TimerNotificationAction.open);
    await act(TimerNotificationAction.log);
    expect(opened, ['/issues/1', '/issues/1?log=1']);
  });

  test('does not open the same issue number on another connection', () async {
    await startOn('b');
    await act(TimerNotificationAction.open);
    await act(TimerNotificationAction.log);
    expect(opened, isEmpty);
  });

  test('pauses the running timer whatever connection is active', () async {
    await startOn('b');
    await act(TimerNotificationAction.pause);
    expect(container.read(timersProvider).value!.single.isRunning, isFalse);
  });
}
