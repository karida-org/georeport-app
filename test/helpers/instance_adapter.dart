import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';

/// A small Redmine: answers what a session asks for while it opens. Unlike a
/// scripted adapter it answers by path, for tests that run several sessions.
class InstanceAdapter implements HttpClientAdapter {
  /// Paths answered with [failingStatus].
  final failing = <String>{};
  int failingStatus = 500;

  /// Holds back every answer until it completes.
  Future<void>? hold;

  /// Redirects http requests to the same address on https.
  bool upgradesToHttps = false;
  bool sawKeyInTheClear = false;

  /// Whether the server answers on https at all.
  bool offersHttps = true;
  int httpRequests = 0;

  /// Every host with the API keys it was sent.
  final keysSeen = <String>{};

  /// Account ids by API key; any other key belongs to account 5.
  final accounts = <String, int>{};

  /// No network: every request fails.
  bool offline = false;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    await hold;
    final uri = options.uri;
    if (offline) {
      throw const SocketException('no network');
    }
    if (uri.isScheme('https') && !offersHttps) {
      throw const HandshakeException('WRONG_VERSION_NUMBER');
    }
    if (options.headers['X-Redmine-API-Key'] case final String key) {
      keysSeen.add('${uri.host} $key');
    }
    if (uri.isScheme('http')) {
      httpRequests += 1;
      sawKeyInTheClear |= options.headers.containsKey('X-Redmine-API-Key');
      if (upgradesToHttps) {
        return ResponseBody.fromString(
          '',
          301,
          headers: {
            'location': ['${uri.replace(scheme: 'https')}'],
          },
        );
      }
    }
    final path = uri.path;
    if (failing.contains(path)) {
      return _json(failingStatus, const {});
    }
    return switch (path) {
      '/gtt_sync/capabilities' => _json(200, const {
        'plugin': 'redmine_gtt_sync',
        'redmine': {'version': '7.0.0'},
      }),
      // As Redmine does, with the key the caller signed in with.
      '/users/current.json' => _json(200, {
        'user': {
          'id': accounts[options.headers['X-Redmine-API-Key']] ?? 5,
          'firstname': 'Aoi',
          'lastname': 'Mori',
          'api_key': options.headers['X-Redmine-API-Key'],
        },
      }),
      '/gtt/settings.json' => _json(200, const {}),
      _ => throw const SocketException('not part of this test'),
    };
  }

  ResponseBody _json(int status, Object body) => ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
    },
  );

  @override
  void close({bool force = false}) {}
}
