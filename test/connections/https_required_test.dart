import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/src/api/gtt_sync_client.dart';
import 'package:georeport/src/api/transport.dart';
import 'package:georeport/src/auth/token_revocation.dart';
import 'package:georeport/src/capture/queue/draft_store.dart';
import 'package:georeport/src/capture/queue/queued_draft.dart';
import 'package:georeport/src/connections/connection.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/connections/connection_sessions.dart';
import 'package:georeport/src/connections/connection_store.dart';
import 'package:georeport/src/connections/http_allowed_provider.dart';
import 'package:georeport/src/features/connect/saved_connections_list.dart';
import 'package:georeport/src/storage/documents.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/in_memory_secret_store.dart';
import '../helpers/instance_adapter.dart';
import '../helpers/no_documents.dart';
import '../helpers/scripted_adapter.dart';

const _http = 'http://a.example.org:3000';

/// Connections saved with http by an earlier version, in a release build.
void main() {
  late Directory documents;
  late InMemorySecretStore secrets;
  late InstanceAdapter server;
  late List<String> tokenUrls;

  setUp(() {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    documents = Directory.systemTemp.createTempSync('https_required_test');
    secrets = InMemorySecretStore();
    server = InstanceAdapter();
    tokenUrls = [];
  });

  tearDown(() => documents.deleteSync(recursive: true));

  ProviderContainer start({bool allowHttp = false}) {
    final container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        secretStoreProvider.overrideWithValue(secrets),
        documentsDirectoryProvider.overrideWith((ref) async => documents),
        httpAllowedProvider.overrideWithValue(allowHttp),
        clientFactoryProvider.overrideWithValue(
          (baseUrl, {auth}) => GttSyncClient(
            baseUrl: baseUrl,
            auth: auth,
            dio: Dio(BaseOptions(baseUrl: baseUrl))..httpClientAdapter = server,
            allowHttp: allowHttp,
          ),
        ),
        tokenRefresherProvider.overrideWithValue(({
          required dio,
          required tokenUrl,
          required clientId,
          required refreshToken,
        }) async {
          tokenUrls.add(tokenUrl);
          throw const SocketException('not part of this test');
        }),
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

  /// What an earlier version left: a connection over http with a report.
  Future<String> earlierVersion() async {
    final container = start(allowHttp: true);
    await (await managerOf(container))
        .connectWithApiKey(baseUrl: _http, apiKey: 'key');
    final id = stateOf(container).active!.connection.id;
    await (await container.read(draftStoreProvider.future)).add(
      QueuedDraft(
        id: 'draft',
        connectionId: id,
        createdAt: DateTime.utc(2026, 12, 24),
        projectId: 1,
        trackerId: 1,
        subject: 'Fence',
      ),
      const [],
    );
    server
      ..httpRequests = 0
      ..sawKeyInTheClear = false;
    return id;
  }

  final refused = throwsA(isA<HttpsRequiredException>());
  final notOffered = throwsA(isA<HttpsNotOfferedException>());

  test('a new connection over http is refused, whatever asks', () async {
    final container = start();
    final manager = await managerOf(container);

    await expectLater(
      manager.connectWithApiKey(baseUrl: _http, apiKey: 'key'),
      refused,
    );

    expect(stateOf(container).connections, isEmpty);
    expect(server.httpRequests, 0);
  });

  test('without https, a saved one stays closed and keeps its data', () async {
    final id = await earlierVersion();
    server.offersHttps = false;

    final container = start();
    final manager = await managerOf(container);
    expect(stateOf(container).active, isNull);
    await expectLater(manager.activate(id), notOffered);
    await expectLater(manager.reauthenticateApiKey(id, 'new'), notOffered);

    expect(server.httpRequests, 0);
    expect(stateOf(container).connections.single.baseUrl, _http);
    final drafts = await container.read(draftStoreProvider.future);
    expect((await drafts.list()).single.connectionId, id);
  });

  test('once the server has https, it opens with its reports', () async {
    final id = await earlierVersion();

    final container = start();
    await managerOf(container);

    final active = stateOf(container).active!.connection;
    expect(active.id, id);
    expect(active.baseUrl, 'https://a.example.org:3000');
    expect(server.httpRequests, 0);
    final drafts = await container.read(draftStoreProvider.future);
    expect((await drafts.list()).single.connectionId, id);
  });

  test('offline, a saved one still opens and keeps its address', () async {
    final id = await earlierVersion();
    server.offline = true;

    final container = start();
    await managerOf(container);

    final active = stateOf(container).active!;
    expect(active.connection.id, id);
    expect(active.client.baseUrl, 'https://a.example.org:3000');
    expect(active.connection.baseUrl, _http);
    expect(stateOf(container).connections.single.baseUrl, _http);
    expect(server.httpRequests, 0);
  });

  test('a new address keeps the connection and its reports', () async {
    final id = await earlierVersion();
    server.offersHttps = false;
    final container = start();
    final manager = await managerOf(container);
    server.offersHttps = true;

    await expectLater(
      manager.reauthenticateApiKey(id, 'new', newAddress: 'http://b.org'),
      refused,
    );
    await manager.reauthenticateApiKey(
      id,
      'new',
      newAddress: 'https://redmine.example.org/',
    );

    final active = stateOf(container).active!;
    expect(active.connection.id, id);
    expect(active.client.baseUrl, 'https://redmine.example.org');
    expect(
      stateOf(container).connections.single.baseUrl,
      'https://redmine.example.org',
    );
    expect(server.httpRequests, 0);
    final drafts = await container.read(draftStoreProvider.future);
    expect((await drafts.list()).single.connectionId, id);
  });

  test('a move that fails halfway leaves no old key behind', () async {
    final id = await earlierVersion();
    final container = start();
    final manager = await managerOf(container);
    secrets.failWrites = (key) => key.contains('secret');

    await expectLater(
      manager.reauthenticateApiKey(
        id,
        'new',
        newAddress: 'https://redmine.example.org',
      ),
      throwsException,
    );

    secrets.failWrites = (_) => false;
    final restarted = start();
    final again = await managerOf(restarted);
    await expectLater(
      again.activate(id),
      throwsA(isA<MissingCredentialsException>()),
    );
    expect(server.keysSeen, isNot(contains('redmine.example.org key')));
  });

  test('tokens saved over http are revoked over https', () async {
    final adapter = ScriptedAdapter([const ScriptedReply(200)]);

    await revokeGrant(
      {
        'kind': 'oauth',
        'token_url': '$_http/oauth/token',
        'tokens': {'access_token': 'a'},
      },
      dio: Dio()..httpClientAdapter = adapter,
      allowHttp: false,
    );

    expect(
      adapter.requests.single.uri.toString(),
      'https://a.example.org:3000/oauth/revoke',
    );
  });

  test('tokens saved over http are renewed over https', () async {
    const connection = Connection(
      id: '7',
      label: 'a',
      baseUrl: _http,
      authKind: ConnectionAuthKind.oauth,
    );
    final store = ConnectionStore(secrets);
    await store.saveConnections([connection]);
    await store.saveActiveId('7');
    await store.writeSecret('7', {
      'kind': 'oauth',
      'token_url': '$_http/oauth/token',
      'client_id': 'c',
      'tokens': {
        'access_token': 'old',
        'refresh_token': 'r',
        'expires_at': '2026-01-01T00:00:00.000Z',
      },
    });

    await managerOf(start());

    expect(tokenUrls, isNotEmpty);
    expect(tokenUrls.toSet(), {'https://a.example.org:3000/oauth/token'});
    expect(server.httpRequests, 0);
  });

  test('a debug build still opens a server on http', () async {
    final id = await earlierVersion();
    server.offersHttps = false;

    final container = start(allowHttp: true);
    await managerOf(container);

    expect(stateOf(container).active?.connection.id, id);
    expect(stateOf(container).active?.connection.baseUrl, _http);
  });

  for (final locale in AppLocalizations.supportedLocales) {
    testWidgets(
      'the list explains it and offers a new address (${locale.languageCode})',
      (tester) async {
        final l10n = await AppLocalizations.delegate.load(locale);
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              secretStoreProvider.overrideWithValue(secrets),
              noDocuments,
              httpAllowedProvider.overrideWithValue(false),
            ],
            child: MaterialApp(
              locale: locale,
              localizationsDelegates: const [
                AppLocalizations.delegate,
                ...GlobalMaterialLocalizations.delegates,
              ],
              supportedLocales: AppLocalizations.supportedLocales,
              home: const Scaffold(
                body: SavedConnectionsList(
                  connections: [
                    Connection(
                      id: '7',
                      label: 'a',
                      baseUrl: _http,
                      authKind: ConnectionAuthKind.apiKey,
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.textContaining(l10n.connectSavedWithoutHttps),
          findsOneWidget,
        );

        await tester.tap(find.byIcon(Icons.adaptive.more));
        await tester.pumpAndSettle();
        await tester.tap(find.text(l10n.connectChangeAddressAction));
        await tester.pumpAndSettle();
        expect(find.text('https://a.example.org:3000'), findsOneWidget);
        await tester.enterText(find.byType(TextField), _http);
        await tester.tap(find.text(l10n.connectContinueButton));
        await tester.pumpAndSettle();
        expect(find.text(l10n.connectHttpsRequired), findsOneWidget);
      },
    );
  }
}
