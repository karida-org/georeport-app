import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/api/gtt_sync_client.dart';
import 'package:georeport/src/capture/issue_draft.dart';
import 'package:georeport/src/capture/queue/draft_store.dart';
import 'package:georeport/src/capture/queue/queued_draft.dart';
import 'package:georeport/src/capture/schema_cache.dart';
import 'package:georeport/src/connections/connection_gate.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/connections/connection_meta_cache.dart';
import 'package:georeport/src/connections/connection_sessions.dart';
import 'package:georeport/src/connections/connection_store.dart';
import 'package:georeport/src/location/location_sharing_preference.dart';
import 'package:georeport/src/storage/documents.dart';
import 'package:georeport/src/time/timers_notifier.dart';
import 'package:georeport/src/time/unanswered_time_entry.dart';
import 'package:georeport/src/time/unanswered_time_entry_store.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/in_memory_secret_store.dart';
import '../helpers/instance_adapter.dart';

/// Fails the operations a test names, like a locked or broken keystore.
class _FlakySecretStore extends InMemorySecretStore {
  bool Function(String operation, String key) fails = (_, _) => false;
  void Function(String key) onWrite = (_) {};

  void _check(String operation, String key) {
    if (fails(operation, key)) {
      throw Exception('storage unavailable');
    }
  }

  @override
  Future<String?> read(String key) async {
    _check('read', key);
    return super.read(key);
  }

  @override
  Future<void> write(String key, String value) async {
    _check('write', key);
    onWrite(key);
    return super.write(key, value);
  }

  @override
  Future<void> delete(String key) async {
    _check('delete', key);
    return super.delete(key);
  }
}

void main() {
  late Directory documents;
  late _FlakySecretStore secrets;
  late Map<String, InstanceAdapter> instances;
  final revoked = <Map<String, dynamic>?>[];

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    documents = Directory.systemTemp.createTempSync('connections_test');
    secrets = _FlakySecretStore();
    instances = {};
    revoked.clear();
  });

  tearDown(() => documents.deleteSync(recursive: true));

  InstanceAdapter instance(String host) =>
      instances.putIfAbsent(host, InstanceAdapter.new);

  /// The app on this device; calling it again is a restart.
  ProviderContainer start() {
    final container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        secretStoreProvider.overrideWithValue(secrets),
        documentsDirectoryProvider.overrideWith((ref) async => documents),
        grantRevokerProvider.overrideWithValue(
          (secret) async => revoked.add(secret),
        ),
        clientFactoryProvider.overrideWithValue(
          (baseUrl, {auth}) => GttSyncClient(
            baseUrl: baseUrl,
            auth: auth,
            dio: Dio(BaseOptions(baseUrl: baseUrl))
              ..httpClientAdapter = instance(Uri.parse(baseUrl).host),
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<ConnectionManager> managerOf(ProviderContainer container) async {
    await container.read(connectionManagerProvider.future);
    return container.read(connectionManagerProvider.notifier);
  }

  ConnectionsState stateOf(ProviderContainer container) =>
      container.read(connectionManagerProvider).value!;

  /// Connects to `https://<host>` with an API key and returns the id.
  Future<String> connect(ProviderContainer container, String host) async {
    final manager = await managerOf(container);
    await manager.connectWithApiKey(
      baseUrl: 'https://$host',
      apiKey: 'key-of-$host',
    );
    return stateOf(container).active!.connection.id;
  }

  /// Leaves one of everything the app keeps per connection.
  Future<void> fill(ProviderContainer container, String id) async {
    File('${documents.path}/issues-$id.json').writeAsStringSync('{}');
    await (await container.read(schemaCacheProvider.future)).write(id, 4, {});
    await (await container.read(draftStoreProvider.future)).add(
      QueuedDraft(
        id: 'draft-$id',
        connectionId: id,
        createdAt: DateTime.utc(2026, 12, 24),
        projectId: 4,
        trackerId: 1,
        subject: 'Fence',
      ),
      [
        DraftPhoto(
          bytes: utf8.encode('photo'),
          filename: 'a.jpg',
          contentType: 'image/jpeg',
        ),
      ],
    );
    await container
        .read(timersProvider.notifier)
        .start(connectionId: id, issueId: 1, projectId: 4, subject: 'Fence');
    await (await container.read(unansweredTimeEntryStoreProvider.future)).put(
      UnansweredTimeEntry(
        key: 'key-$id',
        connectionId: id,
        issueId: 1,
        projectId: 4,
        payload: const {'hours': 1.5},
        createdAt: DateTime.utc(2026, 12, 24),
      ),
    );
    await container
        .read(locationSharingPreferenceProvider)
        .setEnabled(id, enabled: true);
    await (await container.read(draftStoreProvider.future)).claimIssue(id, 9);
  }

  /// Every file and stored value that still mentions [id].
  List<String> tracesOf(String id) => [
    for (final entity in documents.listSync(recursive: true))
      if (entity.path.contains(id) ||
          (entity is File && entity.readAsStringSync().contains(id)))
        entity.path,
    for (final MapEntry(:key, :value) in secrets.values.entries)
      if (key.contains(id) || value.contains(id)) key,
  ];

  test('the API key is only ever in the secure storage', () async {
    final container = start();
    await connect(container, 'a.example.org');

    expect(secrets.values.values.join(), contains('key-of-a.example.org'));
    for (final entity in documents.listSync(recursive: true)) {
      if (entity is File) {
        expect(
          entity.readAsStringSync(),
          isNot(contains('key-of-a.example.org')),
          reason: entity.path,
        );
      }
    }
  });

  test('removing a connection leaves nothing of it on the device', () async {
    final container = start();
    final other = await connect(container, 'b.example.org');
    await fill(container, other);
    final id = await connect(container, 'a.example.org');
    await fill(container, id);

    final manager = await managerOf(container);
    expect(await manager.remove(id), isTrue);

    expect(tracesOf(id), isEmpty);
    expect(
      await container.read(locationSharingPreferenceProvider).isEnabled(id),
      isFalse,
    );
    expect(revoked, hasLength(1));

    // The other connection keeps everything.
    expect(stateOf(container).connections.single.id, other);
    expect(container.read(timersProvider).value!.single.connectionId, other);
    final drafts = await container.read(draftStoreProvider.future);
    expect((await drafts.list()).single.connectionId, other);
    expect(File('${documents.path}/issues-$other.json').existsSync(), isTrue);
  });

  test('what could not be deleted is deleted at the next start', () async {
    final first = start();
    final id = await connect(first, 'a.example.org');
    await fill(first, id);
    secrets.fails = (operation, key) =>
        operation == 'delete' && key.contains('secret');

    expect(await (await managerOf(first)).remove(id), isFalse);
    expect(stateOf(first).connections, isEmpty);
    expect(secrets.values.keys, contains('georeport.secret.$id'));

    // Still failing: the app starts, and keeps the work for later.
    final second = start();
    expect(
      (await second.read(connectionManagerProvider.future)).connections,
      isEmpty,
    );
    expect(secrets.values.keys, contains('georeport.secret.$id'));

    secrets.fails = (_, _) => false;
    await start().read(connectionManagerProvider.future);
    expect(tracesOf(id), isEmpty);
  });

  test('an http address is saved as the https one it leads to', () async {
    instance('a.example.org').upgradesToHttps = true;
    final container = start();
    final manager = await managerOf(container);

    await manager.connectWithApiKey(
      baseUrl: 'http://a.example.org',
      apiKey: 'key',
    );

    expect(
      stateOf(container).active?.connection.baseUrl,
      'https://a.example.org',
    );
    expect(instance('a.example.org').sawKeyInTheClear, isFalse);
  });

  test('a saved http address becomes the https one it leads to', () async {
    final first = start();
    await (await managerOf(first))
        .connectWithApiKey(baseUrl: 'http://a.example.org', apiKey: 'key');
    expect(stateOf(first).active?.connection.baseUrl, 'http://a.example.org');
    instance('a.example.org').upgradesToHttps = true;

    final restarted = start();
    await managerOf(restarted);
    expect(
      stateOf(restarted).active?.connection.baseUrl,
      'https://a.example.org',
    );

    instance('a.example.org').sawKeyInTheClear = false;
    final again = start();
    await managerOf(again);
    expect(stateOf(again).active, isNotNull);
    expect(instance('a.example.org').sawKeyInTheClear, isFalse);
  });

  test('a new key is never sent over http when https is offered', () async {
    final container = start();
    final manager = await managerOf(container);
    await manager.connectWithApiKey(
      baseUrl: 'http://a.example.org',
      apiKey: 'old',
    );
    final id = stateOf(container).connections.single.id;
    instance('a.example.org')
      ..upgradesToHttps = true
      ..sawKeyInTheClear = false;

    await manager.reauthenticateApiKey(id, 'new');

    expect(stateOf(container).connections.single.id, id);
    expect(
      stateOf(container).connections.single.baseUrl,
      'https://a.example.org',
    );
    expect(instance('a.example.org').sawKeyInTheClear, isFalse);
  });

  test('a removal that cannot begin changes nothing', () async {
    final container = start();
    final id = await connect(container, 'a.example.org');
    await fill(container, id);
    secrets.fails = (operation, _) => operation == 'write';

    final manager = await managerOf(container);
    await expectLater(manager.remove(id), throwsException);

    secrets.fails = (_, _) => false;
    expect(stateOf(container).active?.connection.id, id);
    // It is a working connection again, not a half-removed one.
    await container.read(connectionGateProvider).write(id, () async {});
    final restarted = start();
    expect(
      (await restarted.read(connectionManagerProvider.future))
          .active
          ?.connection
          .id,
      id,
    );
  });

  test('a removal that fails half-way changes nothing', () async {
    final container = start();
    final id = await connect(container, 'a.example.org');
    await fill(container, id);
    final manager = await managerOf(container);
    for (final failing in [
      ('delete', 'georeport.active_connection'),
      ('write', 'georeport.connections'),
    ]) {
      secrets.fails = (operation, key) => (operation, key) == failing;
      await expectLater(
        manager.remove(id),
        throwsException,
        reason: failing.$2,
      );
      secrets.fails = (_, _) => false;

      final restarted = await start().read(connectionManagerProvider.future);
      expect(restarted.connections.single.id, id);
      expect(restarted.active?.connection.id, id);
      expect(secrets.values.keys, contains('georeport.secret.$id'));
      expect(File('${documents.path}/issues-$id.json').existsSync(), isTrue);
    }
  });

  test('credentials that cannot be read are deleted all the same', () async {
    final container = start();
    final id = await connect(container, 'a.example.org');
    secrets.fails = (operation, key) =>
        operation == 'read' && key.contains('secret');

    expect(await (await managerOf(container)).remove(id), isTrue);
    expect(tracesOf(id), isEmpty);
  });

  test('a write that is under way does not survive the removal', () async {
    final container = start();
    final id = await connect(container, 'a.example.org');
    final gate = container.read(connectionGateProvider);
    final store = ConnectionStore(secrets);
    final begun = Completer<void>();
    final proceed = Completer<void>();
    final running = gate.write(id, () async {
      begun.complete();
      await proceed.future;
      await store.writeSecret(id, const {'kind': 'oauth'});
    });
    await begun.future;

    final removal = (await managerOf(container)).remove(id);
    final late = gate.write(
      id,
      () => store.writeSecret(id, const {'kind': 'oauth'}),
    );
    proceed.complete();

    await expectLater(late, throwsA(isA<ConnectionRemovedException>()));
    await running;
    expect(await removal, isTrue);
    expect(tracesOf(id), isEmpty);
  });

  test('a connection that fails to open leaves no credentials', () async {
    final container = start();
    instance('a.example.org').failing.add('/gtt_sync/capabilities');

    await expectLater(connect(container, 'a.example.org'), throwsException);

    expect(
      secrets.values.keys,
      isNot(contains(startsWith('georeport.secret'))),
    );
    expect(stateOf(container).connections, isEmpty);
  });

  test('credentials of an interrupted connect are cleaned up', () async {
    secrets.values.addAll({
      'georeport.secret.7': '{"kind":"api_key","api_key":"k"}',
      'georeport.unfinished_removals': '["7"]',
    });

    await start().read(connectionManagerProvider.future);

    expect(tracesOf('7'), isEmpty);
  });

  test('missing credentials do not keep the app from starting', () async {
    final id = await connect(start(), 'a.example.org');
    secrets.values.remove('georeport.secret.$id');

    final state = await start().read(connectionManagerProvider.future);

    expect(state.connections.single.id, id);
    expect(state.active, isNull);
  });

  test('the last choice wins when an earlier one answers later', () async {
    final container = start();
    final a = await connect(container, 'a.example.org');
    final b = await connect(container, 'b.example.org');
    final manager = await managerOf(container);
    await manager.disconnect();

    final hold = Completer<void>();
    instance('a.example.org').hold = hold.future;
    final slow = manager.activate(a);
    await manager.activate(b);
    hold.complete();
    await slow;

    expect(stateOf(container).active?.connection.id, b);
    expect(await ConnectionStore(secrets).loadActiveId(), b);
  });

  test('disconnecting while a session opens stays disconnected', () async {
    final container = start();
    final a = await connect(container, 'a.example.org');
    final manager = await managerOf(container);
    await manager.disconnect();

    final hold = Completer<void>();
    instance('a.example.org').hold = hold.future;
    final slow = manager.activate(a);
    await manager.disconnect();
    hold.complete();
    await slow;

    expect(stateOf(container).active, isNull);
  });

  group('when the server does not say whose session it is', () {
    const lookup = '/users/current.json';

    /// The account of a session opened after a restart, whose lists it may use,
    /// and the account kept for the next time.
    Future<(int?, int?, int?)> reopened(String id) async {
      final container = start();
      await (await managerOf(container)).activate(id);
      final kept = await ConnectionMetaCache(documents).load(id);
      final active = stateOf(container).active!;
      return (active.currentUser?.id, active.listOwnerId, kept?.listOwnerId);
    }

    test('the lists are still those of these credentials, but nothing is '
        'sent as that account', () async {
      final id = await connect(start(), 'a.example.org');
      instance('a.example.org').failing.add(lookup);

      expect(await reopened(id), (null, 5, 5));
    });

    test('also when the app is opened offline after that', () async {
      final id = await connect(start(), 'a.example.org');
      final server = instance('a.example.org')..failing.add(lookup);
      await reopened(id);
      // Twice, since the second one has only the remembered account to go by.
      expect(await reopened(id), (null, 5, 5));

      server.offline = true;
      expect(await reopened(id), (null, 5, 5));
    });

    test('until it is forgotten for another sign-in', () async {
      final id = await connect(start(), 'a.example.org');
      instance('a.example.org').failing.add(lookup);
      await reopened(id);

      final cache = ConnectionMetaCache(documents);
      await cache.forgetUser(id);
      final kept = await cache.load(id);
      expect(kept, isNotNull);
      expect(kept!.listOwnerId, isNull);
    });

    test('unless the server refuses the credentials', () async {
      final id = await connect(start(), 'a.example.org');
      instance('a.example.org')
        ..failing.add(lookup)
        ..failingStatus = 401;

      expect(await reopened(id), (null, null, null));
    });

    test('it is never the account of the credentials before', () async {
      final container = start();
      final id = await connect(container, 'a.example.org');
      final server = instance('a.example.org')..accounts['new'] = 6;
      final manager = await managerOf(container);
      // The key is good, but the account cannot be read once it is stored.
      secrets.onWrite = (key) {
        if (key.contains(id)) {
          server.failing.add(lookup);
        }
      };
      await manager.reauthenticateApiKey(id, 'new');

      expect(stateOf(container).active?.connection.id, id);
      expect(stateOf(container).active?.listOwnerId, isNull);
    });
  });

  group('signing in as another account', () {
    Future<int?> cachedAccount(String id) async =>
        (await ConnectionMetaCache(documents).load(id))?.currentUser?.id;

    test('is not undone by a session that was still opening', () async {
      final container = start();
      final id = await connect(container, 'a.example.org');
      final server = instance('a.example.org')..accounts['new'] = 6;
      final manager = await managerOf(container);

      final hold = Completer<void>();
      server.hold = hold.future;
      final slow = manager.activate(id);
      await pumpEventQueue();
      server.hold = null;
      await manager.reauthenticateApiKey(id, 'new');
      hold.complete();
      await slow;

      expect(stateOf(container).active?.currentUser?.id, 6);
      expect(await cachedAccount(id), 6);
    });

    test('removes the issues, but not what is still unsent', () async {
      final container = start();
      final id = await connect(container, 'a.example.org');
      await fill(container, id);
      final issues = File('${documents.path}/issues-$id.json');
      expect(issues.existsSync(), isTrue);

      final manager = await managerOf(container);
      await manager.reauthenticateApiKey(id, 'new');

      expect(issues.existsSync(), isFalse);
      final schemas = await container.read(schemaCacheProvider.future);
      expect(await schemas.read(id, 4), isNull);
      final drafts = await container.read(draftStoreProvider.future);
      expect((await drafts.list()).map((d) => d.id), ['draft-$id']);
      expect(
        container.read(timersProvider).value?.map((t) => t.connectionId),
        contains(id),
      );
    });

    test('refuses what the session before still wants to save', () async {
      final container = start();
      final id = await connect(container, 'a.example.org');
      final before = stateOf(container).active!.signIn;
      final gate = container.read(connectionGateProvider);
      final manager = await managerOf(container);

      var saved = false;
      late Future<void> late;
      // Asked for while the credentials are being stored, so it is next.
      secrets.onWrite = (_) {
        secrets.onWrite = (_) {};
        late = expectLater(
          gate.write(id, signIn: before, () async => saved = true),
          throwsA(isA<SessionReplacedException>()),
        );
      };
      await manager.reauthenticateApiKey(id, 'new');
      await late;

      expect(saved, isFalse);
      final after = stateOf(container).active!.signIn;
      expect(await gate.write(id, signIn: after, () async => 1), 1);
    });

    test('leaves no account behind when the new one is not known', () async {
      final container = start();
      final id = await connect(container, 'a.example.org');
      expect(await cachedAccount(id), 5);

      final manager = await managerOf(container);
      // The key is good, but the network goes before the session opens.
      final server = instance('a.example.org');
      secrets.onWrite = (key) {
        if (key.contains(id)) {
          server.offline = true;
        }
      };
      await manager.reauthenticateApiKey(id, 'new');

      expect(stateOf(container).active?.connection.id, id);
      expect(stateOf(container).active?.currentUser, isNull);
    });

    test('keeps the old credentials when the old account cannot be '
        'forgotten', () async {
      final container = start();
      final id = await connect(container, 'a.example.org');
      final manager = await managerOf(container);

      Process.runSync('chmod', ['555', documents.path]);
      addTearDown(() => Process.runSync('chmod', ['755', documents.path]));
      await expectLater(
        manager.reauthenticateApiKey(id, 'new'),
        throwsA(isA<FileSystemException>()),
      );
      Process.runSync('chmod', ['755', documents.path]);

      expect(
        (await ConnectionStore(secrets).readSecret(id))?['api_key'],
        'key-of-a.example.org',
      );
    });
  });
}
