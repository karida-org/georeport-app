import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/l10n/generated/app_localizations_en.dart';
import 'package:georeport/src/api/models/issue_document.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/errors/retry_load.dart';
import 'package:georeport/src/features/issues/issue_detail_screen.dart';
import 'package:georeport/src/features/issues/issue_providers.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_connection_manager.dart';
import '../helpers/scripted_adapter.dart';

void main() {
  testWidgets('a long load error keeps away from the edges', (tester) async {
    final l10n = AppLocalizationsEn();
    final session = scriptedSession('a', const [ScriptedReply(200)]);
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          connectionManagerProvider.overrideWith(
            () => FakeConnectionManager(session.connection),
          ),
          issueDocumentProvider.overrideWith(
            (ref, id) async => throw DioException(
              requestOptions: RequestOptions(),
              type: DioExceptionType.connectionError,
            ),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: IssueDetailScreen(issueId: 1),
        ),
      ),
    );
    await tester.pumpAndSettle();

    final text = tester.getRect(
      find.text(l10n.issuesLoadFailed(l10n.errorConnection)),
    );
    expect(text.left, greaterThanOrEqualTo(24));
    expect(text.right, lessThanOrEqualTo(360 - 24));
  });

  testWidgets('a failed load can be tried again', (tester) async {
    final l10n = AppLocalizationsEn();
    final session = scriptedSession('a', const [ScriptedReply(200)]);
    var attempts = 0;
    final second = Completer<IssueDocument>();
    await tester.pumpWidget(
      ProviderScope(
        retry: retryLoad,
        overrides: [
          connectionManagerProvider.overrideWith(
            () => FakeConnectionManager(session.connection),
          ),
          issueDocumentProvider.overrideWith((ref, id) {
            attempts++;
            return attempts == 1
                ? throw const FormatException('bad')
                : second.future;
          }),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: IssueDetailScreen(issueId: 1),
        ),
      ),
    );
    await tester.pumpAndSettle();
    // Shown at once: the same answer would only come again.
    expect(attempts, 1);

    await tester.tap(find.text(l10n.retryButton));
    await tester.pump();
    expect(attempts, 2);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );

    second.completeError(const FormatException('still bad'));
    await tester.pumpAndSettle();
    expect(find.text(l10n.retryButton), findsOneWidget);
  });
}
