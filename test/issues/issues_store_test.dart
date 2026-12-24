import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/api/client_auth.dart';
import 'package:georeport/src/api/gtt_sync_client.dart';
import 'package:georeport/src/api/models/answered_user.dart';
import 'package:georeport/src/connections/active_client.dart';
import 'package:georeport/src/features/issues/issues_store.dart';
import 'package:georeport/src/issues/issues_cache.dart';
import 'package:georeport/src/issues/issues_state.dart';
import 'package:georeport/src/net/connectivity.dart';

/// Keeping the list right where the change feed alone is not enough.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Feed feed;
  late ProviderContainer container;

  ProviderContainer open({int? account = 5, IssuesCache? cache}) {
    final container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        activeClientProvider.overrideWithValue(
          GttSyncClient(
            baseUrl: 'https://a.example.org',
            dio: Dio(BaseOptions(baseUrl: 'https://a.example.org'))
              ..httpClientAdapter = feed,
          ),
        ),
        activeConnectionIdProvider.overrideWithValue('a'),
        signedInUserIdProvider.overrideWithValue(account),
        activeSignInProvider.overrideWithValue(0),
        issuesCacheProvider.overrideWith((ref) async => cache),
        isOnlineProvider.overrideWithValue(true),
      ],
    );
    addTearDown(container.dispose);
    container.listen(issuesProvider, (_, _) {});
    return container;
  }

  setUp(() async {
    feed = _Feed();
    container = open();
    await container.read(issuesProvider.future);
  });

  Future<void> refresh() => container.read(issuesProvider.notifier).refresh();
  Set<int> held() =>
      container.read(issuesProvider).requireValue.byId.keys.toSet();

  test('an issue that was deleted leaves the list', () async {
    feed.knownIds = [1];
    await refresh();

    expect(held(), {1});
  });

  test('an unrecognized key does not empty the list', () async {
    // The server answers an unknown key as it answers a visitor.
    feed
      ..knownIds = []
      ..signedIn = false;

    await expectLater(refresh(), throwsA(isA<SignInExpiredException>()));

    expect(held(), {1, 2});
  });

  test('a list for the public does not replace the one of an account on an '
      'older server', () async {
    feed
      ..rejectCursor = true
      ..issues = {1: 7}
      ..signedIn = false;
    await expectLater(refresh(), throwsA(isA<SignInExpiredException>()));

    expect(held(), {1, 2});
  });

  group('a server that says whose view it sent', () {
    test('may remove issues from the list of that account', () async {
      feed
        ..user = {'id': 5, 'logged_in': true}
        ..knownIds = [1];
      await refresh();

      expect(held(), {1});
      expect(feed.accountRequests, 0, reason: 'the answer says it already');
    });

    test('removes nothing for another account', () async {
      feed
        ..user = {'id': 6, 'logged_in': true}
        ..knownIds = [1];
      await expectLater(refresh(), throwsA(isA<OtherAccountException>()));

      expect(held(), {1, 2});
    });

    test('removes nothing for a visitor', () async {
      // The credentials got lost on the way, but the account is fine.
      feed
        ..user = {'id': 2, 'logged_in': false}
        ..knownIds = [1];
      await expectLater(refresh(), throwsA(isA<SignInExpiredException>()));

      expect(held(), {1, 2});
    });

    test('does not move the cursor to the one of another account', () async {
      feed
        ..user = {'id': 6, 'logged_in': true}
        ..nextSince = 'theirs';
      await expectLater(refresh(), throwsA(isA<OtherAccountException>()));

      expect(
        container.read(issuesProvider).requireValue.cursor,
        isNot('theirs'),
      );
    });

    test('does not replace the list when it is loaded again', () async {
      feed
        ..rejectCursor = true
        ..issues = {1: 7}
        ..user = {'id': 6, 'logged_in': true};
      await expectLater(refresh(), throwsA(isA<OtherAccountException>()));

      expect(held(), {1, 2});
    });

    test('does not start a list for another account', () async {
      feed.user = {'id': 6, 'logged_in': true};
      await expectLater(
        open().read(issuesProvider.future),
        throwsA(isA<OtherAccountException>()),
      );
    });

    test('is compared with the account on the server when the session does not '
        'know its own', () async {
      feed.user = {'id': 5, 'logged_in': true};
      container = open(account: null);
      await container.read(issuesProvider.future);

      feed.knownIds = [1];
      await refresh();
      expect(held(), {1});

      feed
        ..user = {'id': 6, 'logged_in': true}
        ..knownIds = [];
      await expectLater(refresh(), throwsA(isA<OtherAccountException>()));
      expect(held(), {1});
    });

    test('is asked for the account only once', () async {
      feed.user = {'id': 5, 'logged_in': true};
      container = open(account: null);
      await container.read(issuesProvider.future);
      await refresh();
      await refresh();
      expect(feed.accountRequests, 1);

      feed
        ..user = {'id': 6, 'logged_in': true}
        ..nextSince = 'theirs';
      await expectLater(refresh(), throwsA(isA<OtherAccountException>()));
    });

    test('is believed when nobody can tell the account', () async {
      feed
        ..user = {'id': 5, 'logged_in': true}
        ..accountStatus = 403;
      container = open(account: null);
      await container.read(issuesProvider.future);

      feed.knownIds = [1];
      await refresh();
      expect(held(), {1});

      // But not when a later answer is for somebody else.
      feed
        ..user = {'id': 6, 'logged_in': true}
        ..knownIds = [];
      await expectLater(refresh(), throwsA(isA<OtherAccountException>()));
      expect(held(), {1});
    });

    test('has to wait while the account cannot be looked up', () async {
      // The first load is from an older server, so nothing was looked up.
      container = open(account: null);
      await container.read(issuesProvider.future);
      final before = container.read(issuesProvider).requireValue.cursor;

      feed
        ..user = {'id': 6, 'logged_in': true}
        ..nextSince = 'theirs'
        ..accountStatus = 500;
      await expectLater(refresh(), throwsA(isA<DioException>()));
      expect(container.read(issuesProvider).requireValue.cursor, before);

      feed
        ..user = {'id': 5, 'logged_in': true}
        ..nextSince = 'ours'
        ..accountStatus = null;
      await refresh();
      expect(container.read(issuesProvider).requireValue.cursor, 'ours');
    });
  });

  test('an issue of a new project brings the project along', () async {
    feed
      ..projects = [7, 8]
      ..issues = {1: 7, 2: 7, 3: 8}
      ..knownIds = [1, 2, 3]
      ..changed = [3];
    await refresh();

    expect(held(), {1, 2, 3});
    expect(
      container.read(issuesProvider).requireValue.projects.map((p) => p.id),
      [7, 8],
    );
  });

  group('projects without issues', () {
    test('are kept apart and offered for a new issue', () async {
      feed.emptyProjects = {8: true, 9: false};
      container = open();
      final state = await container.read(issuesProvider.future);

      expect(state.projects.map((p) => p.id), [7]);
      expect(state.projectsForNewIssue().map((p) => p.id), [7, 8]);
    });

    test('need no full load when they get their first issue', () async {
      feed.emptyProjects = {8: true};
      container = open();
      await container.read(issuesProvider.future);
      final before = feed.bundles;

      feed
        ..issues = {1: 7, 2: 7, 3: 8}
        ..knownIds = [1, 2, 3]
        ..changed = [3];
      await refresh();

      expect(held(), {1, 2, 3});
      expect(feed.bundles, before);
    });
  });

  group('a list from the device', () {
    late Directory directory;
    late IssuesCache cache;

    setUp(() {
      directory = Directory.systemTemp.createTempSync('issues-store');
      addTearDown(() => directory.deleteSync(recursive: true));
      cache = IssuesCache(File('${directory.path}/issues.json'));
    });

    Future<int> bundlesAfterRefresh(DateTime? loadedAt) async {
      await cache.save(
        IssuesState(
          byId: const {},
          projects: const [],
          cursor: 'saved',
          loadedAt: loadedAt,
        ),
        syncedAt: DateTime.now(),
        accountId: 5,
      );
      feed
        ..knownIds = []
        ..emptyProjects = {8: true};
      container = open(cache: cache);
      await container.read(issuesProvider.future);
      final before = feed.bundles;
      await refresh();
      return feed.bundles - before;
    }

    test('of an earlier version gets the projects it lacks', () async {
      expect(await bundlesAfterRefresh(null), isPositive);
      expect(
        container
            .read(issuesProvider)
            .requireValue
            .projectsForNewIssue()
            .map((p) => p.id),
        [7, 8],
      );
    });

    test('is loaded again after a day', () async {
      final yesterday = DateTime.now().subtract(const Duration(hours: 25));
      expect(await bundlesAfterRefresh(yesterday), isPositive);
    });

    test('is only brought up to date within a day', () async {
      final today = DateTime.now().subtract(const Duration(hours: 2));
      expect(await bundlesAfterRefresh(today), 0);
    });
  });

  test('a full load that fails does not hold up the feed', () async {
    feed
      ..issues = {1: 7, 2: 7, 3: 8}
      ..knownIds = [1, 2, 3]
      ..changed = [3]
      ..failBundle = true;
    final before = feed.bundles;

    await refresh();
    await refresh();

    expect(held(), {1, 2, 3});
    expect(feed.bundles - before, 1, reason: 'not again with every poll');
  });

  test('the first cursor of all follows the clock of the server', () async {
    feed.serverTime = DateTime.now().toUtc().subtract(const Duration(hours: 1));
    final fresh = open();
    await fresh.read(issuesProvider.future);

    final cursor = DateTime.parse(
      fresh.read(issuesProvider).requireValue.cursor,
    );
    expect(cursor.isAfter(feed.serverTime!), isFalse);
  });

  test('the cursor after a reload follows the clock of the server', () async {
    // The device is an hour ahead of this server; a cursor taken from the
    // device would skip that hour.
    feed.serverTime = DateTime.now().toUtc().subtract(const Duration(hours: 1));
    feed.rejectCursor = true;
    await refresh();
    feed.rejectCursor = false;
    await refresh();

    final cursor = DateTime.parse(feed.cursors.last);
    expect(cursor.isAfter(feed.serverTime!), isFalse);
  });
}

class _Feed implements HttpClientAdapter {
  /// Project id by issue id.
  Map<int, int> issues = {1: 7, 2: 7};
  List<int> projects = [7];

  /// Whether issues can be added, by project id; null on an older server.
  Map<int, bool>? emptyProjects;
  List<int> knownIds = [1, 2];
  List<int> changed = [];
  bool signedIn = true;

  /// The `user` key, which older servers do not send.
  Map<String, Object>? user;
  int? accountStatus;
  int accountRequests = 0;
  String nextSince = '';
  bool rejectCursor = false;
  bool failBundle = false;
  int bundles = 0;
  DateTime? serverTime;
  final cursors = <String>[];

  Map<String, Object> _issue(int id) => {
    'id': id,
    'project_id': issues[id]!,
    'subject': 'Issue $id',
    'status_id': 1,
    'tracker_id': 1,
    'lock_version': 0,
  };

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    switch (options.uri.path) {
      case '/gtt_sync/bundle':
        bundles += 1;
        if (failBundle) {
          return _json(500, const {});
        }
        return _json(200, {
          'user': ?user,
          'issues': {
            'unplaced': [for (final id in issues.keys) _issue(id)],
          },
          'projects': [
            for (final id in projects)
              {'id': id, 'identifier': 'p$id', 'name': 'Project $id'},
          ],
          if (emptyProjects case final Map<int, bool> empty)
            'projects_without_issues': [
              for (final MapEntry(key: id, value: canAdd) in empty.entries)
                {
                  'id': id,
                  'identifier': 'p$id',
                  'name': 'Project $id',
                  'can_add_issues': canAdd,
                },
            ],
        });
      case '/gtt_sync/changes':
        cursors.add(options.uri.queryParameters['since']!);
        if (rejectCursor) {
          return _json(400, const {});
        }
        return _json(200, {
          'user': ?user,
          'issues': [for (final id in changed) _issue(id)],
          'next_since': nextSince,
          'more': false,
          'known_ids': knownIds,
        });
      case '/users/current.json':
        accountRequests += 1;
        if (accountStatus case final int status) {
          return _json(status, const {});
        }
        return signedIn
            ? _json(200, const {
                'user': {'id': 5},
              })
            : _json(401, const {});
    }
    throw StateError('Unexpected request: ${options.uri}');
  }

  ResponseBody _json(int status, Object body) => ResponseBody.fromString(
    jsonEncode(body),
    status,
    headers: {
      Headers.contentTypeHeader: [Headers.jsonContentType],
      if (serverTime case final DateTime time)
        HttpHeaders.dateHeader: [HttpDate.format(time)],
    },
  );

  @override
  void close({bool force = false}) {}
}
