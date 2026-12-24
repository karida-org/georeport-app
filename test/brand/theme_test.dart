import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/brand/georeport_colors.dart';
import 'package:georeport/src/brand/report_colors.dart';
import 'package:georeport/src/map/issue_style.dart';
import 'package:georeport/src/theme.dart';
import 'package:material_ui/material_ui.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance();
  final y = b.computeLuminance();
  return (math.max(x, y) + 0.05) / (math.min(x, y) + 0.05);
}

void main() {
  for (final (name, theme) in [
    ('light', georeportLightTheme),
    ('dark', georeportDarkTheme),
  ]) {
    test('text is readable in the $name theme', () {
      final scheme = theme.colorScheme;
      final report = theme.extension<ReportColors>()!;
      final pairs = {
        'text': (scheme.onSurface, theme.scaffoldBackgroundColor),
        'text on a card': (scheme.onSurface, scheme.surface),
        'second text': (scheme.onSurfaceVariant, scheme.surfaceContainer),
        'button': (scheme.onPrimary, scheme.primary),
        'link': (scheme.primary, theme.scaffoldBackgroundColor),
        'selected': (scheme.onSecondaryContainer, scheme.secondaryContainer),
        'error': (scheme.error, scheme.surface),
        'error box': (scheme.onErrorContainer, scheme.errorContainer),
        'report button': (report.ink, scheme.surfaceContainer),
      };
      for (final MapEntry(key: what, value: (text, background))
          in pairs.entries) {
        expect(
          _contrast(text, background),
          greaterThanOrEqualTo(4.5),
          reason: what,
        );
      }
    });

    test('status colors stand out in the $name theme', () {
      for (var id = 1; id <= 7; id++) {
        expect(
          _contrast(
            statusColorFor(id, brightness: theme.brightness),
            theme.scaffoldBackgroundColor,
          ),
          greaterThanOrEqualTo(3),
          reason: 'status $id',
        );
      }
    });
  }

  testWidgets('buttons and chips use the font of the app', (tester) async {
    for (final theme in [georeportLightTheme, georeportDarkTheme]) {
      await tester.pumpWidget(
        MaterialApp(
          theme: theme,
          home: Scaffold(
            body: Column(
              children: [
                FilledButton(onPressed: () {}, child: const Text('filled')),
                OutlinedButton(onPressed: () {}, child: const Text('outlined')),
                TextButton(onPressed: () {}, child: const Text('text')),
                const Chip(label: Text('chip')),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      for (final label in ['filled', 'outlined', 'text', 'chip']) {
        final style = DefaultTextStyle.of(tester.element(find.text(label)));
        expect(style.style.fontFamily, 'IBMPlexSans', reason: label);
        expect(style.style.fontFamilyFallback, ['IBMPlexSansJP']);
      }
    }
  });

  test('a color set on the server wins, a broken one does not', () {
    expect(
      statusColorFor(1, serverColors: {1: '#123456'}),
      const Color(0xFF123456),
    );
    expect(
      statusColorFor(1, serverColors: {1: 'blue'}),
      GeoreportColors.lightStatusNew,
    );
  });

  test('the map gets its colors as #rrggbb', () {
    expect(hexColor(const Color(0xFF0F3D38)), '#0f3d38');
    expect(statusColorExpression({2: '#abcdef'}), contains('#abcdef'));
  });
}
