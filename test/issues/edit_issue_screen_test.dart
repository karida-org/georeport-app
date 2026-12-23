import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/src/api/models/issue_document.dart';
import 'package:georeport/src/api/models/project_schema.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/features/capture/capture_providers.dart';
import 'package:georeport/src/features/issues/detail/edit_issue_screen.dart';
import 'package:georeport/src/features/issues/issue_detail_screen.dart';
import 'package:georeport/src/features/issues/issue_providers.dart';
import 'package:georeport/src/features/issues/issue_update.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_connection_manager.dart';
import '../helpers/scripted_adapter.dart';

/// The form follows what the server says about this issue and this user.
void main() {
  late Map<String, dynamic> json;
  late _RecordingUpdater updater;
  final session = scriptedSession('a', const [ScriptedReply(200)]);

  setUp(() {
    json = jsonDecode(
      File('test/fixtures/issue_document.json').readAsStringSync(),
    ) as Map<String, dynamic>;
  });

  Map<String, dynamic> editable() => json['editable'] as Map<String, dynamic>;

  /// A schema for new issues, which knows less than the issue itself.
  final schema = ProjectSchema.fromJson({
    'custom_fields': [
      {
        'id': 1,
        'name': 'Severity',
        'field_format': 'list',
        'possible_values': ['Low', 'High'],
      },
      {
        'id': 4,
        'name': 'Hazards',
        'field_format': 'list',
        'multiple': true,
        'possible_values': ['Ice', 'Glass', 'Water'],
      },
    ],
    'writable': <String>[],
  });

  Future<void> pump(WidgetTester tester, Widget Function(IssueDocument) home) {
    tester.view.physicalSize = const Size(1200, 4000);
    addTearDown(tester.view.reset);
    final issue = IssueDocument.fromJson(json);
    return tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          connectionManagerProvider.overrideWith(
            () => FakeConnectionManager(session.connection),
          ),
          issueDocumentProvider.overrideWith((ref, id) async => issue),
          projectSchemaProvider.overrideWith((ref, id) async => schema),
          issueUpdaterProvider.overrideWith(
            (ref) => updater = _RecordingUpdater(ref),
          ),
        ],
        child: MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: home(issue),
        ),
      ),
    );
  }

  Future<void> openForm(WidgetTester tester) async {
    await pump(tester, (issue) => EditIssueScreen(issue: issue));
    await tester.pumpAndSettle();
  }

  testWidgets('adding a second choice keeps the first', (tester) async {
    (json['custom_fields'] as List<dynamic>).add({
      'id': 4,
      'name': 'Hazards',
      'field_format': 'list',
      'multiple': true,
      'value': ['Ice'],
      'writable': true,
    });
    await openForm(tester);

    await tester.tap(find.text('Glass'));
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(updater.fields['custom_fields'], [
      {
        'id': 4,
        'value': ['Ice', 'Glass'],
      },
    ]);
  });

  testWidgets('offers what may be changed on this issue', (tester) async {
    editable()['fields'] = ['subject', 'custom_fields'];
    final severity = (json['custom_fields'] as List<dynamic>).first as Map;
    severity['writable'] = false;
    await openForm(tester);

    // The schema for new issues lists nothing as writable.
    expect(find.widgetWithText(TextField, 'Subject'), findsOneWidget);
    expect(find.text('Assignee'), findsNothing);
    expect(find.text('Severity'), findsNothing);
    expect(find.text('Hazards'), findsOneWidget);
  });

  testWidgets('an assignee who left the project stays selected', (
    tester,
  ) async {
    (editable()['references'] as Map<String, dynamic>)['assigned_to_id'] = [
      {'id': 5, 'name': 'Sora Field'},
    ];
    await openForm(tester);

    expect(find.text('Site Administrator'), findsOneWidget);
  });

  testWidgets('no status buttons for a user who may only comment', (
    tester,
  ) async {
    json['attachments'] = <Object>[];
    json.remove('geometry');
    editable()['fields'] = ['notes'];
    await pump(tester, (issue) => IssueDetailScreen(issueId: issue.id));
    await tester.pumpAndSettle();

    expect(find.text('Rejected'), findsNothing);
    expect(find.byIcon(Icons.add_comment_outlined), findsOneWidget);
  });
}

class _RecordingUpdater extends IssueUpdater {
  _RecordingUpdater(super.ref);

  Map<String, dynamic> fields = const {};

  @override
  Future<void> submit({
    required int issueId,
    required int lockVersion,
    int? statusId,
    String? notes,
    List<Object?> photos = const [],
    Map<String, dynamic> fields = const {},
  }) async => this.fields = fields;
}
