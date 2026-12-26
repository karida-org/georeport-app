import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/features/connect/connect_screen.dart';
import 'package:georeport/src/features/connect/start_screen.dart';
import 'package:georeport/src/theme.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_connection_manager.dart';

/// What a person sees between the system start screen and the first screen
/// of the app.
void main() {
  late Completer<ConnectionsState> opening;

  Future<void> pump(WidgetTester tester) {
    opening = Completer();
    return tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          connectionManagerProvider.overrideWith(() => _Opening(opening)),
        ],
        child: MaterialApp.router(
          theme: georeportLightTheme,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          routerConfig: GoRouter(
            routes: [
              GoRoute(path: '/', builder: (_, _) => const ConnectScreen()),
              GoRoute(path: '/home', builder: (_, _) => const Text('home')),
              GoRoute(path: '/capture', builder: (_, _) => const Text('form')),
            ],
          ),
        ),
      ),
    );
  }

  testWidgets('a working connection never shows the form', (tester) async {
    await pump(tester);
    expect(find.byType(StartScreen), findsOneWidget);

    final session = scriptedSession('a', const []).connection;
    opening.complete(
      ConnectionsState(connections: [session.connection], active: session),
    );
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 60));
      expect(find.byType(TextField), findsNothing);
    }
    expect(find.byType(StartScreen), findsOneWidget);
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('a shared photo stays open when the start screen ends', (
    tester,
  ) async {
    await pump(tester);
    final session = scriptedSession('a', const []).connection;
    opening.complete(
      ConnectionsState(connections: [session.connection], active: session),
    );
    await tester.pump();
    final router = GoRouter.of(tester.element(find.byType(StartScreen)));
    unawaited(router.push('/capture'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('form'), findsOneWidget);

    router.pop();
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text('home'), findsOneWidget);
  });

  testWidgets('without a connection the form follows', (tester) async {
    await pump(tester);
    opening.complete(const ConnectionsState(connections: []));
    await tester.pumpAndSettle();
    expect(find.byType(StartScreen), findsNothing);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('a failure to open does not get stuck', (tester) async {
    await pump(tester);
    opening.completeError(Exception('storage unavailable'));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('the status bar keeps a dark strip when the form is scrolled', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(400, 200)
      ..devicePixelRatio = 1
      ..padding = const FakeViewPadding(top: 30);
    addTearDown(tester.view.reset);
    await pump(tester);
    opening.complete(const ConnectionsState(connections: []));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -400));
    await tester.pumpAndSettle();

    final bar = find.byType(AppBar);
    expect(tester.getRect(bar), const Rect.fromLTWH(0, 0, 400, 30));
    expect(
      tester.widget<AppBar>(bar).systemOverlayStyle,
      SystemUiOverlayStyle.light,
    );
  });
}

class _Opening extends ConnectionManager {
  _Opening(this.opening);

  final Completer<ConnectionsState> opening;

  @override
  Future<ConnectionsState> build() => opening.future;
}
