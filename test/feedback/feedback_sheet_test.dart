import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/src/app_info.dart';
import 'package:georeport/src/features/settings/about_section.dart';
import 'package:georeport/src/nav/support_mail.dart';
import 'package:georeport/src/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

void main() {
  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  final launches = <String>[];

  Future<void> openSheet(
    WidgetTester tester,
    String language, {
    Future<bool> Function()? answer,
  }) async {
    launches.clear();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      launches.add((call.arguments as Map)['url'] as String);
      return answer == null ? true : await answer();
    });
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        null,
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          packageInfoProvider.overrideWith(
            (ref) async => PackageInfo(
              appName: 'Georeport',
              packageName: 'org.georeport',
              version: '1.2.3',
              buildNumber: '45',
            ),
          ),
        ],
        child: MaterialApp(
          locale: Locale(language),
          theme: georeportLightTheme,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const Scaffold(body: AboutSection()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.feedback_outlined));
    await tester.pumpAndSettle();
  }

  for (final (language, choices) in [
    (
      'en',
      [
        'Problem with the app',
        'Inappropriate content or behavior',
        'Feedback or idea',
      ],
    ),
    ('ja', ['アプリの問題', '不適切な内容や行為', 'ご意見・ご提案']),
  ]) {
    for (final choice in choices) {
      testWidgets('"$choice" opens an email about it', (tester) async {
        await openSheet(tester, language);
        await tester.tap(find.text(choice));
        await tester.pumpAndSettle();

        final mail = Uri.parse(launches.single);
        expect(mail.scheme, 'mailto');
        expect(mail.path, supportAddress);
        expect(mail.queryParameters['subject'], choice);
        // The version and nothing else about the person or the server.
        expect(mail.queryParameters['body']!.trim(), 'Georeport 1.2.3 (45)');
        expect(find.byType(BottomSheet), findsNothing);
      });
    }
  }

  testWidgets('says that only the server operator can remove content', (
    tester,
  ) async {
    await openSheet(tester, 'en');
    expect(find.textContaining('Only it can remove content'), findsOneWidget);
  });

  for (final (name, answer) in <(String, Future<bool> Function())>[
    ('refuses', () async => false),
    ('fails', () async => throw PlatformException(code: 'NO_ACTIVITY')),
  ]) {
    testWidgets('names the address when opening mail $name', (tester) async {
      await openSheet(tester, 'en', answer: answer);
      await tester.tap(find.text('Problem with the app'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'No mail app could be opened. '
          'Please write to support@georeport.org.',
        ),
        findsOneWidget,
      );
    });
  }

  test('spaces are not written as plus signs', () {
    final url = '${supportMailUrl(subject: 'a b', footer: 'c d')}';
    expect(url, contains('subject=a%20b'));
    expect(url, isNot(contains('+')));
  });
}
