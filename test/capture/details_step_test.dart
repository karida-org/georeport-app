import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/src/api/models/project_schema.dart';
import 'package:georeport/src/features/capture/steps/details_step.dart';
import 'package:material_ui/material_ui.dart';

SchemaCustomField _field({
  required int id,
  required String name,
  bool required = false,
  String format = 'string',
  bool multiple = false,
}) {
  return SchemaCustomField(
    id: id,
    name: name,
    fieldFormat: format,
    required: required,
    multiple: multiple,
    possibleValues: format == 'list' ? const ['A', 'B'] : const [],
    trackerIds: const [],
  );
}

void main() {
  late TextEditingController subject;
  late TextEditingController description;

  setUp(() {
    subject = TextEditingController();
    description = TextEditingController();
  });

  tearDown(() {
    subject.dispose();
    description.dispose();
  });

  Future<void> pump(
    WidgetTester tester, {
    required List<SchemaCustomField> fields,
    bool showOptional = false,
    Map<int, Object> values = const {},
    void Function(int, Object?)? onFieldChanged,
    VoidCallback? onToggleOptional,
    bool enabled = true,
  }) {
    return tester.pumpWidget(
      MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          body: SingleChildScrollView(
            child: CaptureDetailsStep(
              subjectController: subject,
              descriptionController: description,
              fields: fields,
              values: values,
              enabled: enabled,
              showOptional: showOptional,
              onToggleOptional: onToggleOptional ?? () {},
              onFieldChanged: onFieldChanged ?? (_, _) {},
            ),
          ),
        ),
      ),
    );
  }

  testWidgets('shows required fields, marked with an asterisk', (tester) async {
    await pump(
      tester,
      fields: [_field(id: 1, name: 'Severity', required: true)],
    );

    expect(
      find.text('Severity *'),
      findsOneWidget,
      reason: 'the asterisk is the only thing marking a field as required',
    );
  });

  testWidgets('hides optional fields behind the toggle', (tester) async {
    // A tracker with many optional fields would otherwise bury the subject
    // line under things nobody has to answer.
    await pump(tester, fields: [_field(id: 2, name: 'Reported via')]);

    expect(find.text('Reported via'), findsNothing);

    await pump(
      tester,
      fields: [_field(id: 2, name: 'Reported via')],
      showOptional: true,
    );

    expect(find.text('Reported via'), findsOneWidget);
  });

  testWidgets('offers no toggle when everything is required', (tester) async {
    await pump(
      tester,
      fields: [_field(id: 1, name: 'Severity', required: true)],
    );

    expect(find.byType(TextButton), findsNothing);
  });

  testWidgets('reports a cleared field as null, not as empty', (tester) async {
    // Null is how "not answered" is expressed; an empty string would count
    // as an answer and satisfy a required field.
    final changes = <(int, Object?)>[];
    await pump(
      tester,
      fields: [_field(id: 1, name: 'Severity', required: true)],
      values: const {1: 'High'},
      onFieldChanged: (id, value) => changes.add((id, value)),
    );

    await tester.enterText(find.byType(TextField).last, '');
    await tester.pump();

    expect(changes.last, (1, null));
  });

  testWidgets('locks every input while a submission is in flight', (
    tester,
  ) async {
    // The values were copied when the send started, so an edit accepted now
    // would be shown and then dropped.
    final changes = <int>[];
    var toggled = 0;
    await pump(
      tester,
      fields: [
        _field(id: 1, name: 'Text', format: 'text'),
        _field(id: 2, name: 'Number', format: 'int'),
        _field(id: 3, name: 'Choice', format: 'list'),
        _field(id: 4, name: 'Choices', format: 'list', multiple: true),
        _field(id: 5, name: 'Flag', format: 'bool'),
        _field(id: 6, name: 'Switch', format: 'bool', required: true),
        _field(id: 7, name: 'Day', format: 'date'),
      ],
      values: const {7: '2026-12-24'},
      showOptional: true,
      enabled: false,
      onFieldChanged: (id, _) => changes.add(id),
      onToggleOptional: () => toggled++,
    );

    final inputs = tester.widgetList<TextField>(find.byType(TextField));
    expect(inputs, hasLength(4));
    expect(inputs.every((input) => input.enabled == false), isTrue);

    for (final target in [
      find.byType(DropdownButtonFormField<String?>),
      find.byType(FilterChip).first,
      find.byType(CheckboxListTile),
      find.byType(SwitchListTile),
      find.byIcon(Icons.clear),
      find.byIcon(Icons.expand_less),
      find.text('Day'),
    ]) {
      await tester.ensureVisible(target);
      await tester.tap(target, warnIfMissed: false);
      await tester.pumpAndSettle();
    }
    expect(find.byType(DatePickerDialog), findsNothing);
    // An open menu would show its other choices.
    expect(find.text('B').hitTestable(), findsOneWidget);
    expect(changes, isEmpty);
    expect(toggled, 0);
  });
}
