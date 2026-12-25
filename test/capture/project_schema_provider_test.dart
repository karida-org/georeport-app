import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/api/models/project_schema.dart';
import 'package:georeport/src/capture/schema_cache.dart';
import 'package:georeport/src/connections/connection_gate.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/features/capture/capture_providers.dart';
import 'package:georeport/src/storage/documents.dart';

import '../helpers/fake_connection_manager.dart';
import '../helpers/scripted_adapter.dart';

const _schema = {
  'trackers': [
    {'id': 1, 'name': 'Problem'},
  ],
};

void main() {
  late Directory documents;

  setUp(() {
    documents = Directory.systemTemp.createTempSync('project-schema');
    addTearDown(() => documents.deleteSync(recursive: true));
  });

  ProviderContainer start() {
    final session = scriptedSession('a', const [ScriptedReply(200, _schema)]);
    final container = ProviderContainer(
      retry: (_, _) => null,
      overrides: [
        documentsDirectoryProvider.overrideWith((ref) async => documents),
        connectionManagerProvider.overrideWith(
          () => FakeConnectionManager(session.connection),
        ),
      ],
    );
    addTearDown(container.dispose);
    return container;
  }

  Future<List<String>> trackers(ProviderContainer container) async {
    await container.read(connectionManagerProvider.future);
    container.listen(projectSchemaProvider(4), (_, _) {});
    final schema = await container.read(projectSchemaProvider(4).future);
    return [for (final tracker in schema.trackers) tracker.name];
  }

  Future<Map<String, dynamic>?> cached(ProviderContainer container) async =>
      (await container.read(schemaCacheProvider.future)).read('a', 4);

  test('keeps a copy for when there is no network', () async {
    final container = start();

    expect(await trackers(container), ['Problem']);
    expect(await cached(container), _schema);
  });

  // Such a session goes on when the new one could not be opened.
  test('loads for a session older than the last sign-in', () async {
    final container = start();
    container.read(connectionGateProvider).signedIn('a');

    expect(await trackers(container), ['Problem']);
    // It can be what another account may see.
    expect(await cached(container), isNull);
  });

  testWidgets('can be tried again after the device failed', (tester) async {
    final session = scriptedSession('a', const [ScriptedReply(200, _schema)]);
    var broken = true;
    late WidgetRef ref;
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          documentsDirectoryProvider.overrideWith(
            (ref) async =>
                broken ? throw const FileSystemException('busy') : documents,
          ),
          connectionManagerProvider.overrideWith(
            () => FakeConnectionManager(session.connection),
          ),
        ],
        child: Consumer(
          builder: (_, widgetRef, _) {
            ref = widgetRef..watch(projectSchemaProvider(4));
            return const SizedBox();
          },
        ),
      ),
    );
    AsyncValue<ProjectSchema> state() => ref.read(projectSchemaProvider(4));
    Future<void> settle() async {
      for (var i = 0; i < 50 && state().isLoading; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 10)),
        );
        await tester.pump(const Duration(milliseconds: 10));
      }
    }

    await settle();
    expect(state().hasError, isTrue);

    broken = false;
    retryProjectSchema(ref, 4);
    await tester.pump();
    await settle();
    expect(state().hasError, isFalse);
    expect(state().value!.trackers.single.name, 'Problem');
  });

  test('loads when the copy cannot be stored', () async {
    File('${documents.path}/schema_cache').writeAsStringSync('in the way');

    expect(await trackers(start()), ['Problem']);
  });
}
