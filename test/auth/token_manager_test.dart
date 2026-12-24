import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/auth/oauth_tokens.dart';
import 'package:georeport/src/auth/token_manager.dart';

void main() {
  test('returns the token untouched while fresh', () async {
    final manager = TokenManager(
      tokenUrl: 'https://demo.example.org/oauth/token',
      clientId: 'abc',
      tokens: OAuthTokens(
        accessToken: 'fresh',
        refreshToken: 'r1',
        expiresAt: DateTime.now().add(const Duration(hours: 1)),
      ),
      onTokensChanged: (_) async => fail('must not persist without refresh'),
      refresher: ({
        required Dio dio,
        required String tokenUrl,
        required String clientId,
        required String refreshToken,
      }) async => fail('must not refresh a fresh token'),
    );

    expect(await manager.accessToken(), 'fresh');
  });

  test(
    'refreshes an expiring token, persists, keeps old refresh token',
    () async {
      final persisted = <OAuthTokens>[];
      var refreshCalls = 0;
      final manager = TokenManager(
        tokenUrl: 'https://demo.example.org/oauth/token',
        clientId: 'abc',
        tokens: OAuthTokens(
          accessToken: 'stale',
          refreshToken: 'r1',
          expiresAt: DateTime.now().subtract(const Duration(minutes: 1)),
        ),
        onTokensChanged: (tokens) async => persisted.add(tokens),
        refresher:
            ({
              required Dio dio,
              required String tokenUrl,
              required String clientId,
              required String refreshToken,
            }) async {
              refreshCalls += 1;
              expect(refreshToken, 'r1');
              // Doorkeeper without rotation omits the refresh token here.
              return const OAuthTokens(accessToken: 'renewed');
            },
      );

      expect(await manager.accessToken(), 'renewed');
      expect(refreshCalls, 1);
      expect(persisted.single.accessToken, 'renewed');
      expect(persisted.single.refreshToken, 'r1');
    },
  );

  test('a refresh response without scope keeps the granted scopes', () async {
    final manager = TokenManager(
      tokenUrl: 'https://demo.example.org/oauth/token',
      clientId: 'abc',
      tokens: OAuthTokens(
        accessToken: 'stale',
        refreshToken: 'r1',
        expiresAt: DateTime.now().subtract(const Duration(minutes: 1)),
        scopes: const ['view_issues', 'log_time'],
      ),
      onTokensChanged: (_) async {},
      refresher:
          ({
            required Dio dio,
            required String tokenUrl,
            required String clientId,
            required String refreshToken,
          }) async =>
              // RFC 6749: an omitted scope on refresh means "unchanged".
              const OAuthTokens(accessToken: 'renewed', refreshToken: 'r2'),
    );

    await manager.accessToken();
    expect(manager.tokens.refreshToken, 'r2');
    expect(manager.tokens.scopes, ['view_issues', 'log_time']);
  });

  test('forceRefresh passes on why it failed', () async {
    final manager = TokenManager(
      tokenUrl: 'https://demo.example.org/oauth/token',
      clientId: 'abc',
      tokens: const OAuthTokens(accessToken: 'a', refreshToken: 'r1'),
      onTokensChanged: (_) async {},
      refresher:
          ({
            required Dio dio,
            required String tokenUrl,
            required String clientId,
            required String refreshToken,
          }) async => throw DioException(
            requestOptions: RequestOptions(path: '/oauth/token'),
          ),
    );

    await expectLater(manager.forceRefresh(), throwsA(isA<DioException>()));
  });

  test('a failed save keeps the old tokens for the next attempt', () async {
    // Otherwise memory holds tokens the storage does not, and the next start
    // of the app signs in with a refresh token that is already used up.
    var failSave = true;
    final sent = <String>[];
    final manager = TokenManager(
      tokenUrl: 'https://demo.example.org/oauth/token',
      clientId: 'abc',
      tokens: const OAuthTokens(accessToken: 'a1', refreshToken: 'r1'),
      onTokensChanged: (_) async {
        if (failSave) {
          throw Exception('storage unavailable');
        }
      },
      refresher:
          ({
            required Dio dio,
            required String tokenUrl,
            required String clientId,
            required String refreshToken,
          }) async {
            sent.add(refreshToken);
            return const OAuthTokens(accessToken: 'a2', refreshToken: 'r2');
          },
    );

    await expectLater(manager.forceRefresh(), throwsException);
    expect(manager.tokens.accessToken, 'a1');

    failSave = false;
    expect(await manager.forceRefresh(), isTrue);
    expect(manager.tokens.accessToken, 'a2');
    expect(sent, ['r1', 'r1']);
  });

  test('requests that fail together refresh once', () async {
    var refreshes = 0;
    final saved = Completer<void>();
    final manager = TokenManager(
      tokenUrl: 'https://demo.example.org/oauth/token',
      clientId: 'abc',
      tokens: const OAuthTokens(accessToken: 'a1', refreshToken: 'r1'),
      onTokensChanged: (_) => saved.future,
      refresher:
          ({
            required Dio dio,
            required String tokenUrl,
            required String clientId,
            required String refreshToken,
          }) async {
            refreshes += 1;
            return OAuthTokens(
              accessToken: 'a${refreshes + 1}',
              refreshToken: 'r${refreshes + 1}',
            );
          },
    );

    final first = manager.forceRefresh(rejected: 'a1');
    await Future<void>.delayed(Duration.zero);
    // The first refresh has its tokens but is still saving them.
    final second = manager.forceRefresh(rejected: 'a1');
    saved.complete();
    expect(await first, isTrue);
    expect(await second, isTrue);
    // This one was sent before the refresh and answered after it.
    expect(await manager.forceRefresh(rejected: 'a1'), isTrue);

    expect(refreshes, 1);
    expect(manager.tokens.accessToken, 'a2');
  });

  test('forceRefresh without a refresh token reports failure', () async {
    final manager = TokenManager(
      tokenUrl: 'https://demo.example.org/oauth/token',
      clientId: 'abc',
      tokens: const OAuthTokens(accessToken: 'a'),
      onTokensChanged: (_) async {},
    );

    expect(await manager.forceRefresh(), isFalse);
  });
}
