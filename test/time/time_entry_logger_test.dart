import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/api/models/current_user.dart';
import 'package:georeport/src/connections/active_connection.dart';
import 'package:georeport/src/storage/documents.dart';
import 'package:georeport/src/time/time_entry_logger.dart';
import 'package:georeport/src/time/timers_notifier.dart';
import 'package:georeport/src/time/unanswered_time_entry.dart';
import 'package:georeport/src/time/unanswered_time_entry_store.dart';

import '../helpers/fake_connection_manager.dart';
import '../helpers/scripted_adapter.dart';

const _entry = ScriptedReply(201, {'id': 31, 'hours': 1.5});
const _repeated = ScriptedReply(200, {'id': 31, 'hours': 1.5});
const _payload = {'hours': 1.5, 'activity_id': 9, 'spent_on': '2026-12-24'};
const _keyed = {TimeEntryLogger.capability: true};

ScriptedReply _lost() => ScriptedReply.failing(
  (options) => DioException.receiveTimeout(
    timeout: const Duration(seconds: 30),
    requestOptions: options,
  ),
);

ScriptedReply _offline() => ScriptedReply.failing(
  (options) => DioException.connectionError(
    requestOptions: options,
    reason: 'no network',
    error: const SocketException('no network'),
  ),
);

void main() {
  late Directory documents;
  late ProviderContainer container;
  late DateTime now;

  /// What the app is after a restart: the files, and nothing in memory.
  ProviderContainer start() {
    final container = ProviderContainer(
      overrides: [
        documentsDirectoryProvider.overrideWith((ref) async => documents),
        clockProvider.overrideWithValue(() => now),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  setUp(() {
    now = DateTime.utc(2026, 12, 24, 9);
    documents = Directory.systemTemp.createTempSync('time-entry-logger');
    addTearDown(() => documents.deleteSync(recursive: true));
    container = start();
  });

  Future<TimeEntryResult> logged(ActiveConnection session) => container
      .read(timeEntryLoggerProvider)
      .log(session, issueId: 1, projectId: 4, payload: _payload);

  Future<TimeEntryOutcome> log(ActiveConnection session) async =>
      (await logged(session)).outcome;

  Future<UnansweredTimeEntry?> stored() async =>
      (await container.read(unansweredTimeEntryStoreProvider.future))
          .find('a', 1);

  /// Logs an entry whose answer gets lost, and returns what was kept.
  Future<UnansweredTimeEntry> unanswered(ActiveConnection session) async {
    await expectLater(
      log(session),
      throwsA(isA<TimeEntryUnansweredException>()),
    );
    return (await stored())!;
  }

  Future<TimeEntryOutcome> repeat(ActiveConnection session) async =>
      (await container
              .read(timeEntryLoggerProvider)
              .repeat(session, (await stored())!))
          .outcome;

  Object? keyOf(SeenRequest request) => request.headers['Idempotency-Key'];

  Future<void> startTimer() => container
      .read(timersProvider.notifier)
      .start(connectionId: 'a', issueId: 1, projectId: 4, subject: 'Fence');

  test('an older server gets the entry without a key', () async {
    final server = scriptedSession('a', [_lost(), _entry]);

    await expectLater(log(server.connection), throwsA(isA<DioException>()));
    expect(await stored(), isNull);

    expect(await log(server.connection), TimeEntryOutcome.logged);
    expect(server.adapter.requests.map(keyOf), [null, null]);
  });

  test('every entry gets a key of its own', () async {
    final server = scriptedSession('a', [_entry], features: _keyed);

    await log(server.connection);
    await log(server.connection);

    final keys = server.adapter.requests.map(keyOf).toList();
    expect(
      keys.first,
      matches(RegExp(r'^[0-9a-f]{8}(-[0-9a-f]{4}){3}-\w{12}$')),
    );
    expect(keys.toSet(), hasLength(2));
    expect(await stored(), isNull);
  });

  test('the entry is on the device before it is sent', () async {
    UnansweredTimeEntry? whileSending;
    final server = scriptedSession('a', [
      ScriptedReply.after(
        () async => whileSending = await stored(),
        201,
        const {'id': 31},
      ),
    ], features: _keyed);

    await log(server.connection);

    expect(whileSending?.key, keyOf(server.adapter.requests.single));
    expect(whileSending?.payload, _payload);
  });

  test('a repeat after a restart is the same request', () async {
    final server = scriptedSession('a', [_lost(), _repeated], features: _keyed);
    await unanswered(server.connection);
    container = start();

    expect(await repeat(server.connection), TimeEntryOutcome.logged);

    final [first, second] = server.adapter.requests;
    expect(keyOf(second), keyOf(first));
    expect(second.body, first.body);
    expect(second.uri, first.uri);
    expect(await stored(), isNull);
  });

  test('an entry that was logged and deleted is not sent any more', () async {
    final server = scriptedSession('a', [
      _lost(),
      const ScriptedReply(410, {'error': 'deleted'}),
    ], features: _keyed);
    await unanswered(server.connection);

    expect(await repeat(server.connection), TimeEntryOutcome.goneSince);
    expect(await stored(), isNull);
  });

  test('a refused entry is free to be corrected', () async {
    final server = scriptedSession('a', [
      const ScriptedReply(422, {
        'errors': ['Activity cannot be blank'],
      }),
      _entry,
    ], features: _keyed);

    await expectLater(log(server.connection), throwsA(isA<DioException>()));
    expect(await stored(), isNull);

    await log(server.connection);
    final [first, second] = server.adapter.requests;
    expect(keyOf(second), isNot(keyOf(first)));
  });

  for (final status in [500, 502, 503, 408]) {
    test('a $status does not settle an entry', () async {
      final server = scriptedSession('a', [
        ScriptedReply(status),
        _repeated,
      ], features: _keyed);
      await unanswered(server.connection);

      await repeat(server.connection);
      final [first, second] = server.adapter.requests;
      expect(keyOf(second), keyOf(first));
    });
  }

  for (final status in [401, 403, 404]) {
    test('a $status settles only a first attempt', () async {
      final refused = scriptedSession('a', [
        ScriptedReply(status),
      ], features: _keyed);
      await expectLater(log(refused.connection), throwsA(isA<DioException>()));
      expect(await stored(), isNull);

      final later = scriptedSession('a', [
        _lost(),
        ScriptedReply(status),
      ], features: _keyed);
      final entry = await unanswered(later.connection);
      await expectLater(
        repeat(later.connection),
        throwsA(isA<TimeEntryUnansweredException>()),
      );
      expect((await stored())?.key, entry.key);
    });
  }

  group('an entry that was not sent', () {
    test('is known as such after a restart, until it is sent', () async {
      UnansweredTimeEntry? whileSending;
      UnansweredTimeEntry? shown;
      final server = scriptedSession('a', [
        _offline(),
        _offline(),
        ScriptedReply.after(
          () async {
            whileSending = await stored();
            shown = (await container.read(unansweredTimeEntriesProvider.future))
                .single;
          },
          201,
          const {'id': 31},
        ),
      ], features: _keyed);
      expect((await unanswered(server.connection)).notSent, isTrue);
      container = start();
      expect((await stored())!.notSent, isTrue);

      await expectLater(
        repeat(server.connection),
        throwsA(
          isA<TimeEntryUnansweredException>().having(
            (e) => e.entry.notSent,
            'notSent',
            isTrue,
          ),
        ),
      );
      expect((await stored())!.notSent, isTrue);
      final showing = container.listen(
        unansweredTimeEntriesProvider,
        (_, _) {},
      );
      expect(
        (await container.read(unansweredTimeEntriesProvider.future))
            .single
            .notSent,
        isTrue,
      );

      expect(await repeat(server.connection), TimeEntryOutcome.logged);
      showing.close();
      expect(whileSending!.notSent, isFalse);
      expect(shown!.notSent, isFalse);
      expect(await stored(), isNull);
    });

    test('can be logged once a later attempt has left', () async {
      final server = scriptedSession('a', [
        _offline(),
        _lost(),
        _offline(),
      ], features: _keyed);
      await unanswered(server.connection);
      for (var attempt = 0; attempt < 2; attempt++) {
        await expectLater(
          repeat(server.connection),
          throwsA(
            isA<TimeEntryUnansweredException>().having(
              (e) => e.entry.notSent,
              'notSent',
              isFalse,
            ),
          ),
        );
        expect((await stored())!.notSent, isFalse);
      }
    });

    test('is settled by any refusal', () async {
      final server = scriptedSession('a', [
        _offline(),
        const ScriptedReply(403),
      ], features: _keyed);
      await unanswered(server.connection);

      await expectLater(
        repeat(server.connection),
        throwsA(isA<DioException>()),
      );
      expect(await stored(), isNull);
    });

    test('does not come back when it was removed meanwhile', () async {
      final server = scriptedSession('a', [_offline()], features: _keyed);
      final entry = await unanswered(server.connection);
      final store = await container.read(
        unansweredTimeEntryStoreProvider.future,
      );
      await store.remove(entry.key);
      await store.update(entry);

      expect(await stored(), isNull);
    });
  });

  test('an answer that is not a time entry does not settle one', () async {
    final server = scriptedSession('a', [
      const ScriptedReply(200, {'welcome': 'to this network'}),
    ], features: _keyed);
    await unanswered(server.connection);
  });

  test('while the connection is moving, the old server is kept', () async {
    const user = CurrentUser(id: 5, displayName: 'Aki Mori');
    ActiveConnection on(String baseUrl, List<ScriptedReply> replies) =>
        scriptedSession(
          'a',
          replies,
          baseUrl: baseUrl,
          features: _keyed,
          currentUser: user,
        ).connection;
    final moved = on('https://b.example.org', []);
    // The new address is stored, but the requests still go to the old one.
    final entry = await unanswered(
      on('https://a.example.org', [_lost()]).withConnection(moved.connection),
    );

    expect(entry.server, 'https://a.example.org');
    expect(
      container.read(timeEntryLoggerProvider).canRepeat(moved, entry),
      isFalse,
    );
  });

  test('the address is kept as it was used', () async {
    final entry = await unanswered(
      scriptedSession(
        'a',
        [_lost()],
        features: _keyed,
        baseUrl: 'http://a.example.org',
      ).connection,
    );

    expect(entry.server, 'http://a.example.org');
  });

  group('an entry is not repeated', () {
    Future<void> refuses(ActiveConnection session) async {
      final entry = (await stored())!;
      final logger = container.read(timeEntryLoggerProvider);
      expect(logger.canRepeat(session, entry), isFalse);
      expect(() => logger.repeat(session, entry), throwsStateError);
    }

    late ActiveConnection session;
    setUp(() async {
      session = scriptedSession(
        'a',
        [_lost()],
        features: _keyed,
        currentUser: const CurrentUser(id: 5, displayName: 'Aoi Mori'),
      ).connection;
      await unanswered(session);
      expect(
        container
            .read(timeEntryLoggerProvider)
            .canRepeat(session, (await stored())!),
        isTrue,
      );
    });

    test('when the server no longer knows keys', () async {
      await refuses(scriptedSession('a', []).connection);
    });

    test('on another connection', () async {
      await refuses(scriptedSession('b', [], features: _keyed).connection);
    });

    test('on another server the connection moved to', () async {
      ActiveConnection movedTo(String baseUrl) => scriptedSession(
        'a',
        [],
        features: _keyed,
        currentUser: session.currentUser,
        baseUrl: baseUrl,
      ).connection;
      final entry = (await stored())!;
      final logger = container.read(timeEntryLoggerProvider);

      await refuses(movedTo('https://b.example.org'));
      expect(
        logger.movedFrom(movedTo('https://b.example.org'), entry),
        'https://a.example.org',
      );
      // The same server, whichever way it is reached.
      final plain = movedTo('http://a.example.org');
      expect(logger.canRepeat(plain, entry), isTrue);
      expect(logger.movedFrom(plain, entry), isNull);
      expect(logger.movedFrom(session, entry), isNull);
    });

    test('when an older version did not keep the server', () async {
      final file = File('${documents.path}/unanswered-time-entries.json');
      final [json] = jsonDecode(file.readAsStringSync()) as List;
      (json as Map).remove('server');
      file.writeAsStringSync(jsonEncode([json]));
      await refuses(session);
    });

    test('when nobody can tell the account any more', () async {
      await refuses(scriptedSession('a', [], features: _keyed).connection);
    });

    test('by another account', () async {
      await refuses(
        scriptedSession(
          'a',
          [],
          features: _keyed,
          currentUser: const CurrentUser(id: 6, displayName: 'Ren Sato'),
        ).connection,
      );
    });

    test('when the server may have forgotten the key', () async {
      now = now.add(const Duration(days: 85));
      await refuses(session);
    });
  });

  group('the timer', () {
    /// Makes every later write of the timers fail: a directory is in the way.
    void breakTimerStorage() {
      final file = documents.listSync().whereType<File>().singleWhere(
        (file) => file.path.contains('timer'),
      );
      file.deleteSync();
      Directory('${file.path}/full').createSync(recursive: true);
    }

    for (final features in [_keyed, const <String, Object>{}]) {
      test('that cannot be saved is reported, features: $features', () async {
        await startTimer();
        now = now.add(const Duration(hours: 1));
        breakTimerStorage();
        final server = scriptedSession('a', [_entry], features: features);

        final result = await logged(server.connection);
        expect(result.outcome, TimeEntryOutcome.logged);
        expect(result.timerKept, isTrue);
        expect(container.read(timersProvider).value, hasLength(1));
        expect(await stored(), isNull);
      });
    }

    for (final features in [_keyed, const <String, Object>{}]) {
      for (final before in [true, false]) {
        test('started while sending is left alone, '
            'one before: $before, features: $features', () async {
          if (before) {
            await startTimer();
            now = now.add(const Duration(hours: 1));
          }
          final server = scriptedSession('a', [
            ScriptedReply.after(
              () async {
                await container.read(timersProvider.notifier).stop('a', 1);
                await startTimer();
                now = now.add(const Duration(minutes: 10));
                breakTimerStorage();
              },
              201,
              const {'id': 31},
            ),
          ], features: features);

          expect((await logged(server.connection)).timerKept, isFalse);
          final timer = container.read(timersProvider).value!.single;
          expect(timer.isRunning, isTrue);
          expect(timer.elapsed(now), const Duration(minutes: 10));
        });
      }
    }

    for (final features in [_keyed, const <String, Object>{}]) {
      test('is found right after a start, features: $features', () async {
        await startTimer();
        now = now.add(const Duration(hours: 1));
        container = start();
        final server = scriptedSession('a', [_entry], features: features);

        await logged(server.connection);

        expect(await container.read(timersProvider.future), isEmpty);
      });
    }

    test('that was saved is not reported', () async {
      await startTimer();
      now = now.add(const Duration(hours: 1));
      final server = scriptedSession('a', [_entry], features: _keyed);

      expect((await logged(server.connection)).timerKept, isFalse);
    });

    test(
      'that cannot be saved is reported when the user finds the entry',
      () async {
        await startTimer();
        now = now.add(const Duration(hours: 1));
        final server = scriptedSession('a', [_lost()], features: _keyed);
        final entry = await unanswered(server.connection);
        breakTimerStorage();

        expect(
          await container.read(timeEntryLoggerProvider).confirm(entry),
          isFalse,
        );
      },
    );

    test('closes with an entry that is logged at once', () async {
      await startTimer();
      now = now.add(const Duration(hours: 1));
      await log(scriptedSession('a', [_entry], features: _keyed).connection);

      expect(container.read(timersProvider).value, isEmpty);
    });

    test('waits for the answer, and closes with it', () async {
      await startTimer();
      now = now.add(const Duration(hours: 1));
      final server = scriptedSession('a', [
        _lost(),
        _repeated,
      ], features: _keyed);
      await unanswered(server.connection);

      final timer = container.read(timersProvider).value!.single;
      expect(timer.isRunning, isFalse);
      expect(timer.elapsed(now), const Duration(hours: 1));

      now = now.add(const Duration(hours: 5));
      await repeat(server.connection);
      expect(container.read(timersProvider).value, isEmpty);
    });

    test('keeps running when it was just started again', () async {
      await startTimer();
      now = now.add(const Duration(hours: 1));
      final server = scriptedSession('a', [
        _lost(),
        _repeated,
      ], features: _keyed);
      await unanswered(server.connection);
      await startTimer();
      now = now.add(const Duration(seconds: 40));
      await repeat(server.connection);

      final timer = container.read(timersProvider).value!.single;
      expect(timer.isRunning, isTrue);
      expect(timer.elapsed(now), const Duration(seconds: 40));
    });

    test('keeps what was added after the first attempt', () async {
      await startTimer();
      now = now.add(const Duration(hours: 1));
      final server = scriptedSession('a', [
        _lost(),
        _repeated,
      ], features: _keyed);
      await unanswered(server.connection);
      await startTimer();
      now = now.add(const Duration(minutes: 20));
      await repeat(server.connection);

      final timer = container.read(timersProvider).value!.single;
      expect(timer.elapsed(now), const Duration(minutes: 20));
      expect(timer.isRunning, isTrue);
      expect(timer.startedAt, now);
    });

    test('runs on when a repeat gets no answer either', () async {
      await startTimer();
      now = now.add(const Duration(hours: 2));
      final server = scriptedSession('a', [_lost()], features: _keyed);
      final entry = await unanswered(server.connection);
      await startTimer();
      now = now.add(const Duration(hours: 1));
      await expectLater(
        container
            .read(timeEntryLoggerProvider)
            .repeat(server.connection, entry),
        throwsA(isA<TimeEntryUnansweredException>()),
      );
      now = now.add(const Duration(hours: 1));

      final timer = container.read(timersProvider).value!.single;
      expect(timer.isRunning, isTrue);
      expect(timer.elapsed(now), const Duration(hours: 4));
    });

    group('that replaced the logged one is left alone', () {
      late UnansweredTimeEntry entry;
      late ActiveConnection session;

      Future<void> replace() async {
        await startTimer();
        now = now.add(const Duration(hours: 1));
        session = scriptedSession('a', [
          _lost(),
          _repeated,
        ], features: _keyed).connection;
        entry = await unanswered(session);
        final timers = container.read(timersProvider.notifier);
        await timers.stop('a', 1);
        await startTimer();
        now = now.add(const Duration(hours: 2));
        await timers.pause('a', 1);
        // Both are told apart after a restart as well.
        container = start();
        await container.read(timersProvider.future);
      }

      Duration tracked() =>
          container.read(timersProvider).value!.single.elapsed(now);

      test('by a repeat', () async {
        await replace();
        await repeat(session);
        expect(tracked(), const Duration(hours: 2));
      });

      test('when the user finds the entry', () async {
        await replace();
        await container.read(timeEntryLoggerProvider).confirm(entry);
        expect(tracked(), const Duration(hours: 2));
      });
    });

    test('of an older version closes with its entry', () async {
      File('${documents.path}/timers.json').writeAsStringSync(
        jsonEncode([
          {
            'connection_id': 'a',
            'issue_id': 1,
            'project_id': 4,
            'subject': 'Fence',
            'started_at': '2026-12-24T08:00:00Z',
            'accumulated_s': 3600,
          },
        ]),
      );
      await container.read(timersProvider.future);
      await log(scriptedSession('a', [_entry], features: _keyed).connection);

      expect(container.read(timersProvider).value, isEmpty);
    });

    for (final (what, reply) in [
      ('is logged', _entry),
      ('gets no answer', const ScriptedReply(503)),
    ]) {
      test(
        'runs on when it was started again before the entry $what',
        () async {
          await startTimer();
          now = now.add(const Duration(hours: 2));
          final server = scriptedSession('a', [
            ScriptedReply.after(
              () async {
                final timers = container.read(timersProvider.notifier);
                await timers.pause('a', 1);
                now = now.add(const Duration(seconds: 5));
                await startTimer();
                now = now.add(const Duration(minutes: 10));
              },
              reply.statusCode,
              reply.body,
            ),
          ], features: _keyed);
          try {
            await log(server.connection);
          } on TimeEntryUnansweredException {
            // One of the two cases.
          }

          final timer = container.read(timersProvider).value!.single;
          expect(timer.isRunning, isTrue);
          expect(
            timer.elapsed(now),
            Duration(hours: reply == _entry ? 0 : 2, minutes: 10),
          );
        },
      );
    }

    test('started while an entry without one is sent is left alone', () async {
      final server = scriptedSession('a', [
        ScriptedReply.after(startTimer, 201, const {'id': 31}),
      ], features: _keyed);
      await log(server.connection);

      expect(container.read(timersProvider).value!.single.isRunning, isTrue);
    });
  });

  test('another account logs its own time next to an open entry', () async {
    CurrentUser user(int id) => CurrentUser(id: id, displayName: 'User $id');
    await unanswered(
      scriptedSession(
        'a',
        [_lost()],
        features: _keyed,
        currentUser: user(5),
      ).connection,
    );
    final store = await container.read(unansweredTimeEntryStoreProvider.future);
    expect(await store.find('a', 1, accountId: 6), isNull);

    await expectLater(
      log(
        scriptedSession(
          'a',
          [_lost()],
          features: _keyed,
          currentUser: user(6),
        ).connection,
      ),
      throwsA(isA<TimeEntryUnansweredException>()),
    );
    expect((await store.find('a', 1, accountId: 5))?.accountId, 5);
    expect((await store.find('a', 1, accountId: 6))?.accountId, 6);
  });

  group('what the user finds on the server', () {
    late UnansweredTimeEntry entry;
    setUp(() async {
      await startTimer();
      now = now.add(const Duration(hours: 2));
      entry = await unanswered(
        scriptedSession('a', [_lost()], features: _keyed).connection,
      );
    });

    test('takes the time off the timer when the entry is there', () async {
      await container.read(timeEntryLoggerProvider).confirm(entry);

      expect(await stored(), isNull);
      expect(container.read(timersProvider).value, isEmpty);
    });

    for (final features in [_keyed, const <String, bool>{}]) {
      test('gives its place to a corrected one, features: $features', () async {
        // An older version could not tell the account.
        expect(entry.accountId, isNull);
        final gate = Completer<void>();
        final session = scriptedSession(
          'a',
          [
            ScriptedReply.after(() => gate.future, 201, const {'id': 32}),
          ],
          features: features,
          currentUser: const CurrentUser(id: 5, displayName: 'Aoi Mori'),
        ).connection;
        final request = container
            .read(timeEntryLoggerProvider)
            .log(
              session,
              issueId: 1,
              projectId: 4,
              payload: _payload,
              replaces: entry,
            );
        final store = await container.read(
          unansweredTimeEntryStoreProvider.future,
        );
        await pumpEventQueue();
        expect(await store.list(), hasLength(1));
        gate.complete();

        expect((await request).outcome, TimeEntryOutcome.logged);
        expect(await store.list(), isEmpty);
        expect(container.read(timersProvider).value, isEmpty);
      });
    }
  });

  test('a corrected entry without an answer from an older server', () async {
    await startTimer();
    now = now.add(const Duration(hours: 1));
    final first = await unanswered(
      scriptedSession('a', [_lost()], features: _keyed).connection,
    );
    now = now.add(const Duration(hours: 1));
    final older = scriptedSession('a', [_lost()]);
    await expectLater(
      container
          .read(timeEntryLoggerProvider)
          .log(
            older.connection,
            issueId: 1,
            projectId: 4,
            payload: {..._payload, 'hours': 2},
            replaces: first,
          ),
      throwsA(isA<TimeEntryUnansweredException>()),
    );

    expect(keyOf(older.adapter.requests.single), isNull);
    final store = await container.read(unansweredTimeEntryStoreProvider.future);
    final entry = (await store.list()).single;
    expect(entry.payload['hours'], 2);
    expect(
      entry.timed,
      container.read(timersProvider).value!.single.elapsed(now),
    );
    // The server never saw the key, also when it learns about keys later.
    final updated = scriptedSession('a', [], features: _keyed).connection;
    final logger = container.read(timeEntryLoggerProvider);
    expect(logger.canRepeat(updated, entry), isFalse);
    final moved = scriptedSession('a', [], baseUrl: 'https://new.example');
    expect(
      logger.movedFrom(moved.connection, entry),
      older.connection.client.baseUrl,
    );

    await logger.confirm(entry);
    expect(container.read(timersProvider).value, isEmpty);
  });

  test('a 410 without a key says nothing about an entry', () async {
    await startTimer();
    now = now.add(const Duration(hours: 1));
    final first = await unanswered(
      scriptedSession('a', [_lost()], features: _keyed).connection,
    );
    final older = scriptedSession('a', [const ScriptedReply(410)]);

    await expectLater(
      container
          .read(timeEntryLoggerProvider)
          .log(
            older.connection,
            issueId: 1,
            projectId: 4,
            payload: _payload,
            replaces: first,
          ),
      throwsA(isA<DioException>()),
    );

    expect(await stored(), isNull);
    expect(container.read(timersProvider).value, hasLength(1));
  });

  test('a refused correction ends like any refused entry', () async {
    final server = scriptedSession('a', [
      _lost(),
      const ScriptedReply(422),
    ], features: _keyed);
    final first = await unanswered(server.connection);

    await expectLater(
      container
          .read(timeEntryLoggerProvider)
          .log(
            server.connection,
            issueId: 1,
            projectId: 4,
            payload: {..._payload, 'hours': 200},
            replaces: first,
          ),
      throwsA(isA<DioException>()),
    );

    final store = await container.read(unansweredTimeEntryStoreProvider.future);
    expect(await store.list(), isEmpty);
  });

  test('a request on its way is joined, not sent twice', () async {
    final answer = Completer<void>();
    final server = scriptedSession('a', [
      ScriptedReply.after(() => answer.future, 201, const {'id': 31}),
    ], features: _keyed);
    final first = log(server.connection);
    while (server.adapter.requests.isEmpty) {
      await Future<void>.delayed(Duration.zero);
    }

    final entry = (await stored())!;
    final logger = container.read(timeEntryLoggerProvider);
    expect(logger.running(entry), isNotNull);
    final second = logger.repeat(server.connection, entry);
    answer.complete();

    expect(await first, TimeEntryOutcome.logged);
    expect((await second).outcome, TimeEntryOutcome.logged);
    expect(server.adapter.requests, hasLength(1));
    expect(logger.running(entry), isNull);
  });

  test('a damaged record does not hide the others', () async {
    final server = scriptedSession('a', [_lost()], features: _keyed);
    final entry = await unanswered(server.connection);
    final file = documents.listSync().whereType<File>().firstWhere(
      (file) => file.path.endsWith('unanswered-time-entries.json'),
    );
    final json = file.readAsStringSync();
    file.writeAsStringSync('[{"key": 1}, ${json.substring(1)}');

    expect((await stored())?.key, entry.key);
  });
}
