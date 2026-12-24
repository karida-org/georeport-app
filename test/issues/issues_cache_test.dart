import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/api/models/bundle.dart';
import 'package:georeport/src/api/models/geojson.dart';
import 'package:georeport/src/api/models/issue_summary.dart';
import 'package:georeport/src/issues/issues_cache.dart';
import 'package:georeport/src/issues/issues_state.dart';

void main() {
  late Directory temp;
  late IssuesCache cache;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('issues-cache-test');
    cache = IssuesCache(File('${temp.path}/issues.json'));
  });

  tearDown(() => temp.delete(recursive: true));

  IssuesState sampleState() {
    const geometryJson = {
      'type': 'Point',
      'coordinates': [135.2, 34.7],
    };
    final placed = BundleIssue(
      summary: IssueSummary.fromJson({
        'id': 32,
        'project_id': 1,
        'subject': 'Broken streetlight',
        'status_id': 3,
        'tracker_id': 1,
        'lock_version': 5,
        'assigned_to': 'Site Administrator',
        'due_date': '2026-07-09',
      }),
      geometry: IssueGeometry.fromJson(geometryJson),
      geometryJson: geometryJson,
    );
    final unplaced = BundleIssue(
      summary: IssueSummary.fromJson({
        'id': 69,
        'project_id': 2,
        'subject': 'Urgent site access',
        'status_id': 2,
        'tracker_id': 3,
      }),
    );
    return IssuesState(
      byId: {32: placed, 69: unplaced},
      projects: const [
        BundleProject(
          id: 1,
          identifier: 'demo',
          name: 'Demo Reports',
          hasBoundary: true,
        ),
      ],
      cursor: '2026-08-13T00:00:00.000Z',
    );
  }

  test('a saved state comes back whole', () async {
    final syncedAt = DateTime.utc(2026, 8, 13, 1, 2, 3);
    await cache.save(sampleState(), syncedAt: syncedAt, accountId: 5);

    final loaded = await cache.load(accountId: 5);
    expect(loaded, isNotNull);
    expect(loaded!.syncedAt, syncedAt);
    final state = loaded.state;
    expect(state.cursor, '2026-08-13T00:00:00.000Z');
    expect(state.projects.single.name, 'Demo Reports');
    expect(state.projects.single.hasBoundary, isTrue);
    expect(state.byId.keys, containsAll([32, 69]));

    final placed = state.byId[32]!;
    expect(placed.summary.subject, 'Broken streetlight');
    expect(placed.summary.lockVersion, 5);
    expect(placed.summary.assignedTo, 'Site Administrator');
    expect(placed.summary.dueDate, DateTime.parse('2026-07-09'));
    expect(placed.isPlaced, isTrue);
    expect(placed.geometryJson?['type'], 'Point');
    expect(state.byId[69]!.isPlaced, isFalse);
  });

  test('the projects without issues come back too', () async {
    final loadedAt = DateTime.utc(2026, 12, 24, 1);
    await cache.save(
      IssuesState(
        byId: const {},
        projects: const [],
        projectsWithoutIssues: const [
          BundleProject(
            id: 3,
            identifier: 'new',
            name: 'New',
            hasBoundary: false,
            canAddIssues: false,
          ),
        ],
        cursor: 'c1',
        loadedAt: loadedAt,
      ),
      syncedAt: loadedAt,
      accountId: 5,
    );

    final state = (await cache.load(accountId: 5))!.state;
    expect(state.projectsWithoutIssues.single.name, 'New');
    expect(state.projectsWithoutIssues.single.canAddIssues, isFalse);
    expect(state.loadedAt, loadedAt);
  });

  group('the list of', () {
    Future<bool> loads({required int? savedBy, required int? account}) async {
      await cache.save(
        sampleState(),
        syncedAt: DateTime.now(),
        accountId: savedBy,
      );
      return await cache.load(accountId: account) != null;
    }

    test('the same account is taken', () async {
      expect(await loads(savedBy: 5, account: 5), isTrue);
      expect(await loads(savedBy: null, account: null), isTrue);
    });

    test('another or an unknown account is not', () async {
      expect(await loads(savedBy: 5, account: 6), isFalse);
      expect(await loads(savedBy: 5, account: null), isFalse);
      expect(await loads(savedBy: null, account: 5), isFalse);
    });

    test(
      'an earlier version, which does not say whose it is, is taken',
      () async {
        await loads(savedBy: 5, account: 5);
        final file = File('${temp.path}/issues.json');
        final json = jsonDecode(await file.readAsString()) as Map
          ..remove('account_id');
        await file.writeAsString(jsonEncode(json));

        expect(await cache.load(accountId: 6), isNotNull);
      },
    );
  });

  test('a missing file loads as null', () async {
    expect(await cache.load(accountId: 5), isNull);
  });

  test('a corrupt file loads as null instead of failing the launch', () async {
    await File('${temp.path}/issues.json').writeAsString('not json{');
    expect(await cache.load(accountId: 5), isNull);
  });

  test(
    'a malformed shape (valid JSON, wrong types) also loads as null',
    () async {
      // Casts throw TypeError, which is an Error, not an Exception; the
      // loader must swallow it all the same.
      await File('${temp.path}/issues.json')
          .writeAsString('{"version": 1, "cursor": "x", "issues": {"not": 1}}');
      expect(await cache.load(accountId: 5), isNull);
    },
  );

  test('clear removes the file and a leftover write sidecar', () async {
    await cache.save(sampleState(), syncedAt: DateTime.now(), accountId: 5);
    final sidecar = File('${temp.path}/issues.json.tmp');
    await sidecar.writeAsString('interrupted write');

    await cache.clear();

    expect(await cache.load(accountId: 5), isNull);
    expect(await sidecar.exists(), isFalse);
  });
}
