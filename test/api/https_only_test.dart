import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/api/client_auth.dart';
import 'package:georeport/src/api/gtt_sync_client.dart';
import 'package:georeport/src/api/https_only_sockets.dart';
import 'package:georeport/src/api/transport.dart';
import 'package:georeport/src/auth/token_endpoint.dart';
import 'package:georeport/src/map/map_style.dart';

import '../helpers/scripted_adapter.dart';

ScriptedReply _redirect(String location) => ScriptedReply(302, const {}, {
  'location': [location],
});

final _refused = throwsA(
  isA<DioException>().having(
    (e) => e.error,
    'error',
    isA<HttpsRequiredException>(),
  ),
);

/// What a release build does; tests themselves run as debug builds.
void main() {
  ({GttSyncClient client, ScriptedAdapter own, ScriptedAdapter foreign}) setUp(
    List<ScriptedReply> replies, {
    String baseUrl = 'https://redmine.example.org',
    List<ScriptedReply> elsewhere = const [
      ScriptedReply.bytes(200, [1]),
    ],
  }) {
    final own = ScriptedAdapter(replies);
    final foreign = ScriptedAdapter(elsewhere);
    return (
      own: own,
      foreign: foreign,
      client: GttSyncClient(
        baseUrl: baseUrl,
        auth: const ApiKeyAuth('secret-key'),
        dio: Dio(BaseOptions(baseUrl: baseUrl))..httpClientAdapter = own,
        foreignDio: Dio()..httpClientAdapter = foreign,
        allowHttp: false,
      ),
    );
  }

  test('a debug build may use http', () => expect(httpAllowed, isTrue));

  test('nothing is sent to an http address', () async {
    final t = setUp([
      const ScriptedReply(200),
    ], baseUrl: 'http://redmine.example.org');

    await expectLater(t.client.capabilities(), _refused);
    await expectLater(t.client.validateAuth(), _refused);
    await expectLater(t.client.fetchBytes('/attachments/1/a.jpg'), _refused);

    expect(t.own.requests, isEmpty);
    expect(t.foreign.requests, isEmpty);
  });

  test('no redirect leads from https to http', () async {
    for (final location in [
      'http://redmine.example.org/a.jpg',
      'http://files.example.org/a.jpg',
    ]) {
      final t = setUp([_redirect(location)]);

      await expectLater(t.client.validateAuth(), _refused, reason: location);
      await expectLater(
        t.client.fetchBytes('/attachments/1/a.jpg'),
        _refused,
        reason: location,
      );

      expect(t.own.requests, hasLength(2), reason: location);
      expect(t.foreign.requests, isEmpty, reason: location);
    }
  });

  test('a file kept elsewhere cannot lead to http either', () async {
    final t = setUp(
      [_redirect('https://files.example.org/a.jpg')],
      elsewhere: [
        _redirect('http://files.example.org/b.jpg'),
        const ScriptedReply.bytes(200, [1]),
      ],
    );

    await expectLater(t.client.fetchBytes('/attachments/1/a.jpg'), _refused);

    expect(t.foreign.requests, hasLength(1));
  });

  test('a file kept elsewhere may move on over https', () async {
    final t = setUp(
      [_redirect('https://files.example.org/a.jpg')],
      elsewhere: [
        _redirect('https://cdn.example.org/b.jpg'),
        const ScriptedReply.bytes(200, [7]),
      ],
    );

    expect(await t.client.fetchBytes('/attachments/1/a.jpg'), [7]);
    expect(
      t.foreign.requests.last.uri.toString(),
      'https://cdn.example.org/b.jpg',
    );
  });

  test('tokens are not sent to an http address', () async {
    final adapter = ScriptedAdapter([const ScriptedReply(200)]);
    final dio = tokenEndpointDio(allowHttp: false)..httpClientAdapter = adapter;

    await expectLater(
      dio.post<dynamic>('http://redmine.example.org/oauth/token'),
      _refused,
    );
    expect(adapter.requests, isEmpty);
  });

  test('the sockets refuse http, whatever asks for them', () async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    var asked = 0;
    server.listen((request) async {
      asked += 1;
      await request.response.close();
    });

    await HttpOverrides.runWithHttpOverrides(() async {
      await expectLater(
        Dio().get<dynamic>('http://127.0.0.1:${server.port}/'),
        _refused,
      );
      await expectLater(
        HttpClient().getUrl(Uri.parse('http://127.0.0.1:${server.port}/')),
        throwsA(isA<HttpsRequiredException>()),
      );
    }, HttpsOnlySockets());

    expect(asked, 0);
  });

  test('the sockets still open an encrypted connection', () async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(server.close);
    final firstByte = server.first.then((socket) async {
      final data = await socket.first;
      socket.destroy();
      return data.first;
    });

    await HttpOverrides.runWithHttpOverrides(() async {
      await expectLater(
        HttpClient().getUrl(Uri.parse('https://127.0.0.1:${server.port}/')),
        throwsA(isA<Exception>()),
      );
    }, HttpsOnlySockets());

    // The start of a TLS handshake.
    expect(await firstByte, 0x16);
  });

  test('a device without a network is not a server without https', () {
    const refused = OSError('Connection refused', 111);

    expect(showsNoHttps(const HandshakeException('WRONG_VERSION')), isTrue);
    expect(showsNoHttps(const SocketException('', osError: refused)), isTrue);
    expect(showsNoHttps(const SocketException('Failed host lookup')), isFalse);
    expect(
      showsNoHttps(const HandshakeException('CERTIFICATE_VERIFY_FAILED')),
      isFalse,
    );
  });

  test('a map style over http falls back to the default', () {
    const local = 'http://10.0.2.2:8080/style.json';

    expect(mapStyleFor(local), local);
    expect(mapStyleFor(local, allowHttp: false), startsWith('https://'));
    expect(
      mapStyleFor('https://maps.example.org/style.json', allowHttp: false),
      'https://maps.example.org/style.json',
    );
  });
}
