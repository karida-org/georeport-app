import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/src/api/models/bundle.dart';
import 'package:georeport/src/api/models/project_schema.dart';
import 'package:georeport/src/capture/capture_defaults.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/features/capture/capture_providers.dart';
import 'package:georeport/src/features/capture/capture_screen.dart';
import 'package:georeport/src/features/capture/steps/project_step.dart';
import 'package:georeport/src/features/issues/issues_store.dart';
import 'package:georeport/src/issues/issues_state.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_connection_manager.dart';

class _Issues extends IssuesNotifier {
  @override
  Future<IssuesState> build() async => _state(roads: null);

  void forbidRoads() => state = AsyncData(_state(roads: false));

  static IssuesState _state({required bool? roads}) => IssuesState(
    byId: const {},
    projects: [
      BundleProject(
        id: 4,
        identifier: 'roads',
        name: 'Roads',
        hasBoundary: false,
        canAddIssues: roads,
      ),
      const BundleProject(
        id: 5,
        identifier: 'parks',
        name: 'Parks',
        hasBoundary: false,
      ),
    ],
    cursor: 'c1',
  );
}

void main() {
  testWidgets('the project step survives a project that is gone', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: CaptureProjectStep(
            projects: _Issues._state(roads: true).projects,
            projectId: 9,
            schema: const ProjectSchema(
              trackers: [SchemaTracker(id: 1, name: 'Problem')],
              customFields: [],
              writable: {},
            ),
            trackerId: 1,
            onProjectChanged: (_) {},
            onTrackerChanged: (_) {},
          ),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('a report stays with its project when the list changes', (
    tester,
  ) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    final issues = _Issues();
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connectionManagerProvider.overrideWith(
            () => FakeConnectionManager(scriptedSession('a', []).connection),
          ),
          issuesProvider.overrideWith(() => issues),
          lastProjectProvider.overrideWith((ref) async => null),
          lastTrackerProvider.overrideWith((ref, id) async => null),
          projectSchemaProvider.overrideWith(
            (ref, id) async => const ProjectSchema(
              trackers: [SchemaTracker(id: 1, name: 'Problem')],
              customFields: [],
              writable: {},
            ),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: CaptureScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Photos, location, project: "Roads" is the default and is accepted.
    for (var step = 0; step < 3; step++) {
      await tester.tap(find.text(l10n.captureStepNext));
      await tester.pumpAndSettle();
    }

    issues.forbidRoads();
    await tester.pumpAndSettle();
    await tester.tap(find.text(l10n.captureStepNext));
    await tester.pumpAndSettle();

    expect(find.text('Roads'), findsOneWidget);
    expect(find.text('Parks'), findsNothing);
  });
}
