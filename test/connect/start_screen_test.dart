import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/features/connect/start_screen.dart';
import 'package:georeport/src/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget app({bool still = false, bool reduced = false}) => MaterialApp(
    theme: georeportLightTheme,
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: still, reduceMotion: reduced),
      child: const StartScreen(),
    ),
  );

  double nameOpacity(WidgetTester tester) => tester
      .widget<FadeTransition>(
        find
            .descendant(
              of: find.byType(StartScreen),
              matching: find.byType(FadeTransition),
            )
            .first,
      )
      .opacity
      .value;

  testWidgets('the name appears after the contours have grown', (tester) async {
    await tester.pumpWidget(app());
    expect(nameOpacity(tester), 0);
    await tester.pump(const Duration(milliseconds: 900));
    expect(nameOpacity(tester), 0);
    await tester.pump(const Duration(seconds: 1));
    expect(nameOpacity(tester), 1);
  });

  testWidgets('nothing moves when the person has turned animations off', (
    tester,
  ) async {
    final spinner = find.byType(CircularProgressIndicator);
    for (final start in [app(still: true), app(reduced: true)]) {
      await tester.pumpWidget(start);
      expect(nameOpacity(tester), 1);
      expect(spinner, findsNothing);
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pumpWidget(const SizedBox());
    }
  });

  testWidgets('it stops when animations are turned off meanwhile', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.pumpWidget(app(reduced: true));
    await tester.pump();
    expect(nameOpacity(tester), 1);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
  });
}
