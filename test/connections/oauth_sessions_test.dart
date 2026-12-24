import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/api/client_auth.dart';
import 'package:georeport/src/api/gtt_sync_client.dart';
import 'package:georeport/src/auth/oauth_config.dart';
import 'package:georeport/src/auth/oauth_tokens.dart';
import 'package:georeport/src/connections/connection.dart';
import 'package:georeport/src/connections/connection_gate.dart';
import 'package:georeport/src/connections/connection_sessions.dart';
import 'package:georeport/src/connections/connection_store.dart';
import 'package:georeport/src/storage/documents.dart';

import '../helpers/in_memory_secret_store.dart';
import '../helpers/instance_adapter.dart';

const _id = '7';
const _connection = Connection(
  id: _id,
  label: 'a',
  baseUrl: 'https://a.example.org',
  authKind: ConnectionAuthKind.oauth,
);
const _config = OAuthConfig(
  authorizeUrl: '',
  tokenUrl: 'https://a.example.org/oauth/token',
  clientId: 'c',
  redirectUri: '',
  scopes: [],
);

final _refProvider = Provider<Ref>((ref) => ref);

class _FailingSecretStore extends InMemorySecretStore {
  bool writeFails = false;

  @override
  Future<void> write(String key, String value) async {
    if (writeFails) {
      throw Exception('storage unavailable');
    }
    return super.write(key, value);
  }
}

/// Real sessions of an OAuth connection whose token is due for renewal, with
/// the token endpoint in the hands of the test.
void main() {
  late Directory documents;
  late _FailingSecretStore secrets;
  late ConnectionStore store;
  late ProviderContainer container;
  late ConnectionSessions sessions;
  late Completer<OAuthTokens> answer;
  late Completer<void> asked;
  late InstanceAdapter instance;
  var refreshes = 0;

  setUp(() async {
    instance = InstanceAdapter();
    documents = Directory.systemTemp.createTempSync('oauth_sessions_test');
    secrets = _FailingSecretStore();
    store = ConnectionStore(secrets);
    answer = Completer();
    asked = Completer();
    refreshes = 0;
    container = ProviderContainer(
      overrides: [
        documentsDirectoryProvider.overrideWith((ref) async => documents),
        tokenRefresherProvider.overrideWithValue(({
          required dio,
          required tokenUrl,
          required clientId,
          required refreshToken,
        }) {
          refreshes += 1;
          if (!asked.isCompleted) {
            asked.complete();
          }
          return answer.future;
        }),
        clientFactoryProvider.overrideWithValue(
          (baseUrl, {auth}) => GttSyncClient(
            baseUrl: baseUrl,
            auth: auth,
            dio: Dio(BaseOptions(baseUrl: baseUrl))
              ..httpClientAdapter = instance,
          ),
        ),
      ],
    );
    addTearDown(container.dispose);
    sessions = ConnectionSessions(container.read(_refProvider), store);
    await sessions.storeTokens(
      _id,
      _config,
      OAuthTokens(
        accessToken: 'old',
        refreshToken: 'r1',
        expiresAt: DateTime.utc(2026),
      ),
    );
  });

  tearDown(() => documents.deleteSync(recursive: true));

  Future<Object?> storedToken() async =>
      ((await store.readSecret(_id))?['tokens']
          as Map<String, dynamic>?)?['access_token'];

  test('opening twice renews once', () async {
    final both = [sessions.open(_connection), sessions.open(_connection)];
    await asked.future;
    answer.complete(const OAuthTokens(accessToken: 'new'));
    await Future.wait(both);

    expect(refreshes, 1);
    expect(await storedToken(), 'new');
  });

  test(
    'a refused renewal does not bring the last known account back',
    () async {
      final due = DateTime.utc(2026);
      answer.complete(const OAuthTokens(accessToken: 'new'));
      expect((await sessions.open(_connection)).currentUser?.id, 5);

      // A restart with a token that is due again.
      final secret = (await store.readSecret(_id))!;
      secret['tokens'] = OAuthTokens(
        accessToken: 'old',
        refreshToken: 'r1',
        expiresAt: due,
      ).toJson();
      await store.writeSecret(_id, secret);
      sessions = ConnectionSessions(container.read(_refProvider), store);
      asked = Completer();
      answer = Completer();
      final opening = sessions.open(_connection);
      await asked.future;
      // Enough for the first request; the next renewal is refused.
      answer.complete(
        OAuthTokens(accessToken: 'new', refreshToken: 'r2', expiresAt: due),
      );
      final options = RequestOptions(path: '/oauth/token');
      answer = Completer()
        ..future.ignore()
        ..completeError(
          DioException(
            requestOptions: options,
            response: Response(requestOptions: options, statusCode: 401),
          ),
        );

      expect((await opening).listOwnerId, isNull);
    },
  );

  for (final (status, account) in [(503, 5), (400, null)]) {
    test('a renewal answered with $status after a 401 leaves the last known '
        'account at $account', () async {
      answer.complete(const OAuthTokens(accessToken: 'new'));
      expect((await sessions.open(_connection)).currentUser?.id, 5);

      sessions = ConnectionSessions(container.read(_refProvider), store);
      instance
        ..failing.add('/users/current.json')
        ..failingStatus = 401;
      final options = RequestOptions(path: '/oauth/token');
      answer = Completer()
        ..future.ignore()
        ..completeError(
          DioException(
            requestOptions: options,
            response: Response(requestOptions: options, statusCode: status),
          ),
        );

      expect((await sessions.open(_connection)).listOwnerId, account);
    });
  }

  test('says when the renewed sign-in cannot be saved', () async {
    secrets.writeFails = true;
    answer.complete(const OAuthTokens(accessToken: 'new'));

    await expectLater(
      sessions.open(_connection),
      throwsA(
        isA<DioException>().having(
          (e) => e.error,
          'error',
          isA<SignInNotSavedException>(),
        ),
      ),
    );
    expect(await storedToken(), 'old');
  });

  test('a renewal that ends after the removal stores nothing', () async {
    final opening = sessions.open(_connection);
    final failed = expectLater(opening, throwsA(anything));
    await asked.future;
    await container.read(connectionGateProvider).close(_id);
    await store.deleteSecret(_id);
    sessions.forget(_id);
    answer.complete(const OAuthTokens(accessToken: 'new'));
    await failed;

    expect(await store.readSecret(_id), isNull);
    expect(documents.listSync(), isEmpty);
  });

  test('a renewal does not overwrite a newer sign-in', () async {
    final opening = sessions.open(_connection);
    final failed = expectLater(opening, throwsA(anything));
    await asked.future;
    await sessions.storeTokens(
      _id,
      _config,
      const OAuthTokens(accessToken: 'signed-in-again', refreshToken: 'r9'),
    );
    answer.complete(const OAuthTokens(accessToken: 'new'));
    await failed;

    expect(await storedToken(), 'signed-in-again');
  });
}
