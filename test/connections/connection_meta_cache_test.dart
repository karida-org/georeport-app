import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/api/models/capabilities.dart';
import 'package:georeport/src/api/models/current_user.dart';
import 'package:georeport/src/api/models/gtt_style_settings.dart';
import 'package:georeport/src/connections/connection_meta_cache.dart';

void main() {
  group('ConnectionMetaCache', () {
    late Directory temp;
    late ConnectionMetaCache cache;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('meta-cache-test');
      cache = ConnectionMetaCache(temp);
    });

    tearDown(() => temp.delete(recursive: true));

    test('a saved session snapshot comes back whole', () async {
      await cache.save(
        'c1',
        capabilities: Capabilities.fromJson({
          'plugin': 'redmine_gtt_sync',
          'version': '0.5.0',
          'redmine': {'version': '7.0.0.stable'},
          'capabilities': {'bundle': true, 'time_entries': true},
        }),
        styleSettings: GttStyleSettings.fromJson(const {}),
        currentUser: CurrentUser.fromJson({
          'user': {'id': 1, 'firstname': 'Site', 'lastname': 'Administrator'},
        }),
      );

      final meta = await cache.load('c1');
      expect(meta, isNotNull);
      expect(meta!.capabilities.redmineVersion, '7.0.0.stable');
      expect(meta.capabilities.supports('time_entries'), isTrue);
      expect(meta.currentUser?.displayName, 'Site Administrator');
      expect(await cache.load('other'), isNull);
    });

    test('clear forgets the snapshot and a leftover write sidecar', () async {
      await cache.save(
        'c1',
        capabilities: Capabilities.fromJson(const {'plugin': 'x'}),
        styleSettings: const GttStyleSettings(),
      );
      final sidecar = File('${temp.path}/connection-meta-c1.json.tmp');
      await sidecar.writeAsString('interrupted write');

      await cache.clear('c1');

      expect(await cache.load('c1'), isNull);
      expect(await sidecar.exists(), isFalse);
    });

    test('forgetting the account keeps the rest', () async {
      await cache.save(
        'c1',
        capabilities: Capabilities.fromJson(const {'version': '1.2.3'}),
        styleSettings: const GttStyleSettings(),
        currentUser: const CurrentUser(id: 5, displayName: 'Aoi Mori'),
      );
      await cache.forgetUser('c1');

      final meta = await cache.load('c1');
      expect(meta?.currentUser, isNull);
      expect(meta?.capabilities.version, '1.2.3');
    });

    test('forgetting the account deletes what cannot be read', () async {
      final file = File('${temp.path}/connection-meta-c1.json');
      await file.writeAsString('{"user": {"id": 5');
      await cache.forgetUser('c1');

      expect(file.existsSync(), isFalse);
    });

    test('forgetting the account deletes what cannot be rewritten', () async {
      await cache.save(
        'c1',
        capabilities: Capabilities.fromJson(const {'version': '1.2.3'}),
        styleSettings: const GttStyleSettings(),
        currentUser: const CurrentUser(id: 5, displayName: 'Aoi Mori'),
      );
      // In the way of the new snapshot.
      Directory('${temp.path}/connection-meta-c1.json.tmp').createSync();
      await cache.forgetUser('c1');

      expect(await cache.load('c1'), isNull);
    });

    test('forgetting the account of an unknown connection is fine', () async {
      await cache.forgetUser('c1');

      expect(temp.listSync(), isEmpty);
    });

    test('a fallback identity is neither persisted nor resurrected', () async {
      await cache.save(
        'c1',
        capabilities: Capabilities.fromJson(const {'plugin': 'x'}),
        styleSettings: const GttStyleSettings(),
        // The parser fallback: no usable identity.
        currentUser: CurrentUser.fromJson(const {}),
      );
      final meta = await cache.load('c1');
      expect(meta, isNotNull);
      expect(meta!.currentUser, isNull);
    });

    test('never writes the API key the account payload carries', () async {
      await cache.save(
        'c1',
        capabilities: Capabilities.fromJson(const {'plugin': 'x'}),
        styleSettings: const GttStyleSettings(),
        currentUser: CurrentUser.fromJson(const {
          'user': {
            'id': 7,
            'firstname': 'Aoi',
            'lastname': 'Mori',
            'mail': 'aoi@example.org',
            'api_key': 'secret-key',
          },
        }),
      );

      final written = await File('${temp.path}/connection-meta-c1.json')
          .readAsString();
      expect(written, isNot(contains('secret-key')));
      expect(written, isNot(contains('aoi@example.org')));
      final user = (await cache.load('c1'))?.currentUser;
      expect(user?.id, 7);
      expect(user?.displayName, 'Aoi Mori');
    });

    test('drops the API key from snapshots of an older version', () async {
      File file(String name) => File('${temp.path}/$name');
      await file('connection-meta-old.json').writeAsString(
        jsonEncode({
          'version': 1,
          'capabilities': {
            'plugin': 'redmine_gtt_sync',
            'redmine': {'version': '7.0.0'},
          },
          'style': <String, dynamic>{},
          'user': {
            'user': {
              'id': 7,
              'firstname': 'Aoi',
              'lastname': 'Mori',
              'api_key': 'secret-key',
            },
          },
        }),
      );
      await file('connection-meta-broken.json').writeAsString('secret-key {');
      await file('connection-meta-x.json.tmp').writeAsString('secret-key');
      await file('timers.json').writeAsString('[]');

      await cache.dropStoredKeys();

      final left = temp.listSync().whereType<File>().toList();
      expect(
        left.map((f) => f.uri.pathSegments.last),
        unorderedEquals(['connection-meta-old.json', 'timers.json']),
      );
      for (final kept in left) {
        expect(kept.readAsStringSync(), isNot(contains('secret-key')));
      }
      final meta = await cache.load('old');
      expect(meta?.capabilities.redmineVersion, '7.0.0');
      expect(meta?.currentUser?.displayName, 'Aoi Mori');
    });

    test(
      'a malformed shape loads as null instead of failing the resume',
      () async {
        await File('${temp.path}/connection-meta-c1.json')
            .writeAsString('{"version": 2, "capabilities": [1, 2]}');
        expect(await cache.load('c1'), isNull);
      },
    );
  });

  group('isUnreachableError', () {
    RequestOptions options() => RequestOptions(path: '/gtt_sync/capabilities');

    test('network-level failures are bridgeable', () {
      expect(
        isUnreachableError(
          DioException(
            requestOptions: options(),
            type: DioExceptionType.connectionError,
          ),
        ),
        isTrue,
      );
      expect(
        isUnreachableError(
          DioException(
            requestOptions: options(),
            type: DioExceptionType.connectionTimeout,
          ),
        ),
        isTrue,
      );
      expect(
        isUnreachableError(
          DioException(
            requestOptions: options(),
            type: DioExceptionType.unknown,
            error: const SocketException('unreachable'),
          ),
        ),
        isTrue,
      );
    });

    test('a server that answered is never bridged', () {
      expect(
        isUnreachableError(
          DioException(
            requestOptions: options(),
            type: DioExceptionType.badResponse,
            response: Response(requestOptions: options(), statusCode: 500),
          ),
        ),
        isFalse,
      );
      expect(isUnreachableError(StateError('no credentials')), isFalse);
    });
  });
}
