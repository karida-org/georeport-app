import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/api/client_auth.dart';
import 'package:georeport/src/api/gtt_sync_client.dart';
import 'package:georeport/src/api/origin_guard.dart';

import '../helpers/scripted_adapter.dart';

ScriptedReply _redirect(String location) => ScriptedReply(302, const {}, {
  'location': [location],
});

const _user = ScriptedReply(200, {
  'user': {'id': 5},
});

void main() {
  ({GttSyncClient client, ScriptedAdapter own, ScriptedAdapter foreign}) setUp(
    List<ScriptedReply> replies, {
    String baseUrl = 'https://redmine.example.org',
  }) {
    final own = ScriptedAdapter(replies);
    final foreign = ScriptedAdapter([
      const ScriptedReply.bytes(200, [0xFF, 0x01]),
    ]);
    return (
      own: own,
      foreign: foreign,
      client: GttSyncClient(
        baseUrl: baseUrl,
        auth: const ApiKeyAuth('secret-key'),
        dio: Dio(BaseOptions(baseUrl: baseUrl))..httpClientAdapter = own,
        foreignDio: Dio()..httpClientAdapter = foreign,
      ),
    );
  }

  final refused = throwsA(
    isA<DioException>().having(
      (e) => e.error,
      'error',
      isA<ForeignRedirectException>(),
    ),
  );

  test(
    'follows a redirect within the instance, credentials included',
    () async {
      final t = setUp([_redirect('/other/current.json?a=1'), _user]);

      await t.client.validateAuth();

      expect(
        t.own.requests.last.uri.toString(),
        'https://redmine.example.org/other/current.json?a=1',
      );
      expect(t.own.requests.last.headers['X-Redmine-API-Key'], 'secret-key');
    },
  );

  test('refuses a redirect to another origin', () async {
    for (final location in [
      'https://other.example/users/current.json',
      '//other.example/users/current.json',
      'https://sub.redmine.example.org/users/current.json',
      'https://redmine.example.org:8443/users/current.json',
      'http://redmine.example.org/users/current.json',
    ]) {
      final t = setUp([_redirect(location), _user]);

      await expectLater(t.client.validateAuth(), refused, reason: location);

      expect(t.own.requests, hasLength(1), reason: location);
      expect(t.foreign.requests, isEmpty, reason: location);
    }
  });

  test('names the other address without its path', () async {
    final t = setUp([_redirect('https://www.example.org/x?token=abc')]);
    try {
      await t.client.validateAuth();
      fail('must refuse');
    } on DioException catch (error) {
      expect('${error.error}', contains('https://www.example.org.'));
      expect('${error.error}', isNot(contains('abc')));
    }
  });

  test('allows the upgrade from http to https on the same host', () async {
    final t = setUp([
      _redirect('https://redmine.example.org/users/current.json'),
      _user,
    ], baseUrl: 'http://redmine.example.org');

    await t.client.validateAuth();

    expect(t.own.requests.last.uri.scheme, 'https');
  });

  test('sends writes to https once the server has pointed there', () async {
    final t = setUp([
      _redirect('https://redmine.example.org/users/current.json'),
      _user,
      const ScriptedReply(201, {
        'issue': {'id': 1},
      }),
    ], baseUrl: 'http://redmine.example.org');

    await t.client.validateAuth();
    await t.client.createIssue(const {});

    expect(t.own.requests.last.uri.scheme, 'https');
  });

  test('a file kept elsewhere is fetched without credentials', () async {
    final t = setUp([
      _redirect('https://storage.example.com/a.jpg?signature=s'),
    ]);

    final bytes = await t.client.fetchBytes('/attachments/download/9/a.jpg');

    expect(bytes, [0xFF, 0x01]);
    final request = t.foreign.requests.single;
    expect(
      request.uri.toString(),
      'https://storage.example.com/a.jpg?signature=s',
    );
    expect(
      request.headers.keys.map((name) => name.toLowerCase()),
      isNot(anyOf(contains('x-redmine-api-key'), contains('authorization'))),
    );
  });

  test('gives up on a redirect loop', () async {
    final t = setUp([_redirect('/users/current.json')]);
    await expectLater(t.client.validateAuth(), throwsA(isA<DioException>()));
    expect(t.own.requests, hasLength(6));
  });

  test('never repeats a write against a second address', () async {
    final t = setUp([_redirect('/elsewhere')]);
    await expectLater(
      t.client.createIssue(const {}),
      throwsA(isA<DioException>()),
    );
    expect(t.own.requests, hasLength(1));
  });
}
