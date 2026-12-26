import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/src/app_info.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/features/connect/connect_screen.dart';
import 'package:georeport/src/features/settings/about_section.dart';
import 'package:georeport/src/nav/privacy_policy.dart';
import 'package:georeport/src/theme.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

const _japanese = 'https://georeport.org/privacy/';
const _english = 'https://georeport.org/en/privacy/';

void main() {
  const channel = MethodChannel('plugins.flutter.io/url_launcher');
  late List<MethodCall> launches;

  Future<void> pump(WidgetTester tester, Widget screen, String language) async {
    launches = [];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(channel, (
      call,
    ) async {
      launches.add(call);
      return true;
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
          connectionManagerProvider.overrideWith(_NoConnections.new),
          packageInfoProvider.overrideWith(
            (ref) async => PackageInfo(
              appName: 'Georeport',
              packageName: 'org.georeport',
              version: '1.0.0',
              buildNumber: '1',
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
          home: screen,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  test('the address follows the language', () {
    expect('${privacyPolicyUrl(const Locale('ja'))}', _japanese);
    expect('${privacyPolicyUrl(const Locale('ja', 'JP'))}', _japanese);
    expect('${privacyPolicyUrl(const Locale('en'))}', _english);
    expect('${privacyPolicyUrl(const Locale('de'))}', _english);
  });

  for (final (language, label, address) in [
    ('ja', 'プライバシーポリシー', _japanese),
    ('en', 'Privacy policy', _english),
  ]) {
    for (final (name, screen) in [
      ('settings', const Scaffold(body: AboutSection())),
      ('the connect screen', const ConnectScreen()),
    ]) {
      testWidgets('$name opens the policy in the browser ($language)', (
        tester,
      ) async {
        await pump(tester, screen, language);
        await tester.ensureVisible(find.text(label));
        await tester.tap(find.text(label));
        await tester.pump();
        expect(launches.single.method, 'launch');
        final arguments = launches.single.arguments as Map;
        expect(arguments['url'], address);
        expect(arguments['useWebView'], isFalse);
      });
    }
  }
}

class _NoConnections extends ConnectionManager {
  @override
  Future<ConnectionsState> build() async =>
      const ConnectionsState(connections: []);
}
