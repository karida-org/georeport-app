import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations_en.dart';
import 'package:georeport/src/api/client_auth.dart';
import 'package:georeport/src/api/gtt_sync_client.dart';
import 'package:georeport/src/api/never_sent.dart';
import 'package:georeport/src/auth/oauth_tokens.dart';
import 'package:georeport/src/auth/token_endpoint.dart';
import 'package:georeport/src/auth/token_manager.dart';
import 'package:georeport/src/widgets/error_text.dart';

import '../helpers/scripted_adapter.dart';

/// A manager whose refresh outcome the test decides, so the interceptor can
/// be exercised without a token endpoint.
TokenManager _manager({
  required String accessToken,
  String? refreshToken = 'r1',
  OAuthTokens? refreshedTo,
  Exception? refreshFails,
  Duration expiresIn = const Duration(hours: 1),
  void Function()? onRefresh,
}) {
  return TokenManager(
    tokenUrl: 'https://demo.example.org/oauth/token',
    clientId: 'abc',
    tokens: OAuthTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
      expiresAt: DateTime.now().add(expiresIn),
    ),
    onTokensChanged: (_) async {},
    refresher:
        ({
          required Dio dio,
          required String tokenUrl,
          required String clientId,
          required String refreshToken,
        }) async {
          onRefresh?.call();
          if (refreshFails != null) {
            throw refreshFails;
          }
          return refreshedTo ?? const OAuthTokens(accessToken: 'renewed');
        },
  );
}

Dio _dioWith(ClientAuth auth, ScriptedAdapter adapter) {
  final dio = Dio(BaseOptions(baseUrl: 'https://demo.example.org'))
    ..httpClientAdapter = adapter;
  auth.install(dio);
  return dio;
}

void main() {
  group('ApiKeyAuth', () {
    test('sends the key as a header, never in the query string', () async {
      final adapter = ScriptedAdapter([const ScriptedReply(200)]);
      final dio = _dioWith(const ApiKeyAuth('secret-key'), adapter);

      await dio.get<dynamic>('/gtt_sync/capabilities');

      final request = adapter.requests.single;
      expect(request.headers['X-Redmine-API-Key'], 'secret-key');
      expect(
        request.uri.toString(),
        isNot(contains('secret-key')),
        reason: 'a key in the URL leaks into server logs and history',
      );
    });
  });

  final l10n = AppLocalizationsEn();
  for (final status in [400, 401, 403, 502]) {
    test(
      'a renewal answered with $status is no answer to the request',
      () async {
        final options = RequestOptions(path: '/oauth/token');
        final dio = _dioWith(
          OAuthAuth(
            TokenManager(
              tokenUrl: '',
              clientId: 'c',
              tokens: OAuthTokens(
                accessToken: 'old',
                refreshToken: 'r',
                expiresAt: DateTime.utc(2026),
              ),
              onTokensChanged: (_) async {},
              refresher:
                  ({
                    required dio,
                    required tokenUrl,
                    required clientId,
                    required refreshToken,
                  }) => throw DioException(
                    requestOptions: options,
                    type: DioExceptionType.badResponse,
                    response: Response<dynamic>(
                      requestOptions: options,
                      statusCode: status,
                    ),
                  ),
            ),
          ),
          ScriptedAdapter([const ScriptedReply(200)]),
        );

        // With the status on it, the outbox would take a report for rejected.
        await expectLater(
          dio.post<dynamic>('/issues.json'),
          throwsA(
            isA<DioException>()
                .having((e) => e.response, 'response', isNull)
                .having(
                  (e) => errorText(l10n, e),
                  'text',
                  status == 502
                      ? l10n.errorServerStatus(502)
                      : l10n.errorSignInAgain,
                ),
          ),
        );
      },
    );
  }

  group('OAuthAuth bearer interceptor', () {
    test('attaches the current access token to each request', () async {
      final adapter = ScriptedAdapter([const ScriptedReply(200)]);
      final dio = _dioWith(
        OAuthAuth(_manager(accessToken: 'token-1')),
        adapter,
      );

      await dio.get<dynamic>('/gtt_sync/bundle');

      expect(
        adapter.requests.single.headers['Authorization'],
        'Bearer token-1',
      );
    });

    test('heals a 401 by refreshing once and replaying the request', () async {
      // The case this exists for: a token expires mid-session and the user
      // should never see it happen.
      var refreshes = 0;
      final adapter = ScriptedAdapter([
        const ScriptedReply(401),
        const ScriptedReply(200, {'ok': true}),
      ]);
      final dio = _dioWith(
        OAuthAuth(
          _manager(accessToken: 'expired', onRefresh: () => refreshes += 1),
        ),
        adapter,
      );

      final response = await dio.get<dynamic>('/gtt_sync/bundle');

      expect(response.statusCode, 200);
      expect(refreshes, 1);
      expect(adapter.requests, hasLength(2));
      expect(adapter.requests.first.headers['Authorization'], 'Bearer expired');
      expect(
        adapter.requests.last.headers['Authorization'],
        'Bearer renewed',
        reason: 'the replay must carry the new token, not the dead one',
      );
    });

    test('gives up after a second 401 instead of looping', () async {
      // A server that keeps rejecting a freshly minted token means the session
      // needs real re-authorization. Retrying forever would hammer it.
      final adapter = ScriptedAdapter([const ScriptedReply(401)]);
      final dio = _dioWith(
        OAuthAuth(_manager(accessToken: 'expired')),
        adapter,
      );

      await expectLater(
        dio.get<dynamic>('/gtt_sync/bundle'),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'statusCode',
            401,
          ),
        ),
      );
      expect(adapter.requests, hasLength(2), reason: 'one retry, then stop');
    });

    test('surfaces the 401 when the refresh itself fails', () async {
      final adapter = ScriptedAdapter([const ScriptedReply(401)]);
      final dio = _dioWith(
        OAuthAuth(
          _manager(
            accessToken: 'expired',
            refreshFails: Exception('refresh token revoked'),
          ),
        ),
        adapter,
      );

      await expectLater(
        dio.get<dynamic>('/gtt_sync/bundle'),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'statusCode',
            401,
          ),
        ),
      );
      expect(
        adapter.requests,
        hasLength(1),
        reason: 'no point replaying without a new token',
      );
    });

    final options = RequestOptions(path: '/oauth/token');
    DioException answered(int status) => DioException.badResponse(
      statusCode: status,
      requestOptions: options,
      response: Response<dynamic>(requestOptions: options, statusCode: status),
    );
    for (final (what, failure, text) in [
      ('refused', answered(400), l10n.errorSignInAgain),
      ('answered with 503', answered(503), l10n.errorServerStatus(503)),
      (
        'not answered',
        DioException.receiveTimeout(
          timeout: const Duration(seconds: 30),
          requestOptions: options,
        ),
        l10n.errorTimeout,
      ),
      (
        'not possible',
        DioException.connectionError(requestOptions: options, reason: 'lost'),
        l10n.errorConnection,
      ),
      (
        'answered without tokens',
        const UnusableTokenAnswerException('no access token'),
        l10n.errorUnusableAnswer,
      ),
      ('not saved', const SignInNotSavedException(), l10n.errorSignInNotSaved),
    ]) {
      test('says why before a request when the renewal was $what', () async {
        final adapter = ScriptedAdapter([const ScriptedReply(200)]);
        final dio = _dioWith(
          OAuthAuth(
            _manager(
              accessToken: 'old',
              expiresIn: Duration.zero,
              refreshFails: failure,
            ),
          ),
          adapter,
        );

        await expectLater(
          dio.get<dynamic>('/gtt_sync/bundle'),
          throwsA(
            isA<DioException>()
                .having((e) => e.response, 'response', isNull)
                .having(neverSent, 'never sent', isTrue)
                .having((e) => errorText(l10n, e), 'text', text),
          ),
        );
        expect(adapter.requests, isEmpty);
      });

      test('says why after a 401 when the renewal was $what', () async {
        final dio = _dioWith(
          OAuthAuth(_manager(accessToken: 'expired', refreshFails: failure)),
          ScriptedAdapter([const ScriptedReply(401)]),
        );

        await expectLater(
          dio.get<dynamic>('/gtt_sync/bundle'),
          throwsA(
            isA<DioException>()
                .having((e) => e.response?.statusCode, 'statusCode', 401)
                .having((e) => errorText(l10n, e), 'text', text),
          ),
        );
      });
    }

    test('the account check keeps why the renewal failed', () async {
      Future<int?> check(Exception? failure, {String? refreshToken = 'r1'}) =>
          GttSyncClient(
            baseUrl: 'https://demo.example.org',
            dio: _dioWith(
              OAuthAuth(
                _manager(
                  accessToken: 'expired',
                  refreshToken: refreshToken,
                  refreshFails: failure,
                ),
              ),
              ScriptedAdapter([const ScriptedReply(401)]),
            ),
          ).signedInUserId();

      await expectLater(
        check(answered(503)),
        throwsA(
          isA<DioException>()
              .having((e) => e.response?.statusCode, 'statusCode', 401)
              .having(
                (e) => errorText(l10n, e),
                'text',
                l10n.errorServerStatus(503),
              ),
        ),
      );
      final expired = throwsA(isA<SignInExpiredException>());
      await expectLater(check(answered(400)), expired);
      await expectLater(check(null, refreshToken: null), expired);
    });

    test('surfaces the 401 when there is no refresh token at all', () async {
      final adapter = ScriptedAdapter([const ScriptedReply(401)]);
      final dio = _dioWith(
        OAuthAuth(_manager(accessToken: 'expired', refreshToken: null)),
        adapter,
      );

      await expectLater(
        dio.get<dynamic>('/gtt_sync/bundle'),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'statusCode',
            401,
          ),
        ),
      );
      expect(adapter.requests, hasLength(1));
    });

    test('a non-401 error is passed through untouched', () async {
      var refreshes = 0;
      final adapter = ScriptedAdapter([const ScriptedReply(403)]);
      final dio = _dioWith(
        OAuthAuth(
          _manager(accessToken: 'token-1', onRefresh: () => refreshes += 1),
        ),
        adapter,
      );

      await expectLater(
        dio.get<dynamic>('/gtt_sync/bundle'),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'statusCode',
            403,
          ),
        ),
      );
      expect(
        refreshes,
        0,
        reason: '403 is a permission answer, not a stale token',
      );
      expect(adapter.requests, hasLength(1));
    });
  });
}
