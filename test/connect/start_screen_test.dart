import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/features/connect/start_screen.dart';
import 'package:georeport/src/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Widget app({required bool still}) => MaterialApp(
    theme: georeportLightTheme,
    home: MediaQuery(
      data: MediaQueryData(disableAnimations: still),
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
    await tester.pumpWidget(app(still: false));
    expect(nameOpacity(tester), 0);
    await tester.pump(const Duration(milliseconds: 900));
    expect(nameOpacity(tester), 0);
    await tester.pump(const Duration(seconds: 1));
    expect(nameOpacity(tester), 1);
  });

  testWidgets('nothing moves when the person has turned animations off', (
    tester,
  ) async {
    await tester.pumpWidget(app(still: true));
    expect(nameOpacity(tester), 1);
  });
}
