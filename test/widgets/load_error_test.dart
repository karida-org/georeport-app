import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/l10n/generated/app_localizations_en.dart';
import 'package:georeport/src/connections/connection_manager.dart';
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
}
