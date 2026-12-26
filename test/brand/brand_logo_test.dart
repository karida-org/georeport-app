import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/brand/brand_logo.dart';
import 'package:georeport/src/theme.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  Future<void> pump(
    WidgetTester tester,
    Widget child, {
    String language = 'ja',
    bool dark = false,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? georeportDarkTheme : georeportLightTheme,
        locale: Locale(language),
        supportedLocales: const [Locale('en'), Locale('ja')],
        localizationsDelegates: GlobalMaterialLocalizations.delegates,
        home: Center(child: child),
      ),
    );
    await tester.pumpAndSettle();
  }

  Finder drawing(String name) => find.byWidgetPredicate(
    (widget) =>
        widget is SvgPicture &&
        widget.bytesLoader == SvgAssetLoader('assets/brand/$name.svg'),
  );

  testWidgets('Japanese adds Katakana and keeps the size of the name', (
    tester,
  ) async {
    const name = Wordmark(height: 48, onArtwork: true, withKatakana: true);
    await pump(tester, name, language: 'en');
    final english = tester.getSize(drawing('wordmark-white'));

    await pump(tester, name);
    final japanese = tester.getSize(drawing('wordmark-ja-white'));
    expect(japanese.width, closeTo(english.width, 0.1));
    expect(japanese.height, greaterThan(english.height));
    expect(find.bySemanticsLabel('Georeport'), findsOneWidget);
  });

  testWidgets('the drawing follows the theme', (tester) async {
    const name = Wordmark(height: 48, withKatakana: true);
    await pump(tester, name);
    expect(drawing('wordmark-ja'), findsOneWidget);
    await pump(tester, name, dark: true);
    expect(drawing('wordmark-ja-dark'), findsOneWidget);
  });

  testWidgets('the app bar shows the name alone in Japanese', (tester) async {
    await pump(tester, const BrandLockup());
    expect(drawing('wordmark'), findsOneWidget);
    expect(find.bySemanticsLabel('Georeport'), findsOneWidget);
  });
}
