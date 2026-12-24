import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/api/client_auth.dart';
import 'package:georeport/src/api/gtt_sync_client.dart';
import 'package:georeport/src/auth/oauth_tokens.dart';
import 'package:georeport/src/auth/token_endpoint.dart';
import 'package:georeport/src/auth/token_manager.dart';

/// Redirects over real sockets. The HTTP client underneath follows them by
/// itself unless told not to, and a scripted adapter cannot show that.
void main() {
  late HttpServer instance;
  late HttpServer other;
  final otherSaw = <HttpHeaders>[];

  setUp(() async {
    otherSaw.clear();
    other = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    other.listen((request) async {
      otherSaw.add(request.headers);
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({
          'user': {'id': 1},
        }),
      );
      await request.response.close();
    });
    instance = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    instance.listen((request) async {
      await request.drain<void>();
      request.response
        ..statusCode = HttpStatus.found
        ..headers.set('location', 'http://127.0.0.1:${other.port}/x');
      await request.response.close();
    });
  });

  tearDown(() async {
    await instance.close(force: true);
    await other.close(force: true);
  });

  final bearer = OAuthAuth(
    TokenManager(
      tokenUrl: '',
      clientId: 'c',
      tokens: const OAuthTokens(accessToken: 'secret-token'),
      onTokensChanged: (_) async {},
    ),
  );

  for (final (name, auth) in [
    ('API key', const ApiKeyAuth('secret-key')),
    ('bearer token', bearer),
  ]) {
    test('the $name does not follow a redirect to another origin', () async {
      final client = GttSyncClient(
        baseUrl: 'http://127.0.0.1:${instance.port}',
        auth: auth,
      );

      await expectLater(client.validateAuth(), throwsA(isA<DioException>()));

      expect(otherSaw, isEmpty);
    });
  }

  test('a file kept elsewhere is fetched without the API key', () async {
    final client = GttSyncClient(
      baseUrl: 'http://127.0.0.1:${instance.port}',
      auth: const ApiKeyAuth('secret-key'),
    );

    await client.fetchBytes('/attachments/download/9/a.jpg');

    expect(otherSaw.single.value('X-Redmine-API-Key'), isNull);
  });

  test('a grant is not sent on to where the token endpoint points', () async {
    await expectLater(
      refreshTokens(
        dio: tokenEndpointDio(),
        tokenUrl: 'http://127.0.0.1:${instance.port}/oauth/token',
        clientId: 'c',
        refreshToken: 'secret',
      ),
      throwsA(isA<DioException>()),
    );
    expect(otherSaw, isEmpty);
  });
}
