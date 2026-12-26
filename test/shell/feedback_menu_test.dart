import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/features/feedback/feedback_sheet.dart';
import 'package:georeport/src/net/connectivity.dart';
import 'package:georeport/src/shell/app_shell.dart';
import 'package:georeport/src/theme.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_connection_manager.dart';

void main() {
  testWidgets('the menu opens the feedback choices', (tester) async {
    final session = scriptedSession('a', []).connection;
    StatefulShellBranch branch(String path) => StatefulShellBranch(
      routes: [GoRoute(path: path, builder: (_, _) => const SizedBox())],
    );
    final router = GoRouter(
      initialLocation: '/home',
      routes: [
        StatefulShellRoute.indexedStack(
          builder: (_, _, shell) =>
              AppShell(shell: shell, onFeedback: showFeedbackSheet),
          branches: [
            branch('/home'),
            branch('/issues'),
            branch('/map'),
            branch('/time'),
          ],
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connectionManagerProvider.overrideWith(
            () => FakeConnectionManager(session),
          ),
          isOnlineProvider.overrideWithValue(true),
        ],
        child: MaterialApp.router(
          theme: georeportLightTheme,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: router,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Menu'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Feedback and problems'));
    await tester.pumpAndSettle();

    expect(find.byType(FeedbackSheet), findsOneWidget);
    expect(find.text('Problem with the app'), findsOneWidget);
  });
}
