import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/src/connections/connection.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/connections/http_allowed_provider.dart';
import 'package:georeport/src/features/home/needs_https_card.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_connection_manager.dart';

void main() {
  Future<void> pump(
    WidgetTester tester, {
    required String baseUrl,
    required bool allowHttp,
  }) async {
    final session = scriptedSession('a', const []).connection;
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          httpAllowedProvider.overrideWithValue(allowHttp),
          connectionManagerProvider.overrideWith(
            () => FakeConnectionManager(
              session.withConnection(
                Connection(
                  id: 'a',
                  label: 'a',
                  baseUrl: baseUrl,
                  authKind: ConnectionAuthKind.apiKey,
                ),
              ),
            ),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: Scaffold(body: NeedsHttpsCard()),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('says so while the server was not reached over https', (
    tester,
  ) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));

    await pump(tester, baseUrl: 'http://a.example.org', allowHttp: false);
    expect(find.text(l10n.homeNeedsHttps), findsOneWidget);

    await pump(tester, baseUrl: 'https://a.example.org', allowHttp: false);
    expect(find.byType(Card), findsNothing);

    await pump(tester, baseUrl: 'http://a.example.org', allowHttp: true);
    expect(find.byType(Card), findsNothing);
  });
}
