import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/l10n/generated/app_localizations_en.dart';
import 'package:georeport/l10n/generated/app_localizations_ja.dart';
import 'package:georeport/src/capture/queue/queued_draft.dart';
import 'package:georeport/src/capture/queue/upload_queue.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/errors/failure.dart';
import 'package:georeport/src/features/outbox/outbox_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_connection_manager.dart';
import '../helpers/scripted_adapter.dart';

void main() {
  final en = AppLocalizationsEn();
  final ja = AppLocalizationsJa();

  Future<void> show(
    WidgetTester tester,
    QueuedDraftState state,
    Failure failure, {
    String language = 'en',
  }) async {
    final session = scriptedSession('a', const [ScriptedReply(200)]);
    await tester.pumpWidget(
      ProviderScope(
        key: UniqueKey(),
        overrides: [
          connectionManagerProvider.overrideWith(
            () => FakeConnectionManager(session.connection),
          ),
          activeOutboxEntriesProvider.overrideWithValue([
            QueuedDraft(
              id: '1',
              connectionId: 'a',
              createdAt: DateTime.utc(2026),
              projectId: 1,
              trackerId: 1,
              subject: 'Broken light',
              state: state,
              failure: failure,
            ),
          ]),
        ],
        child: MaterialApp(
          locale: Locale(language),
          localizationsDelegates: const [
            AppLocalizations.delegate,
            ...GlobalMaterialLocalizations.delegates,
          ],
          supportedLocales: AppLocalizations.supportedLocales,
          home: const OutboxScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('says why a report waits, in the language of now', (
    tester,
  ) async {
    const failure = Failure(FailureKind.connection);
    await show(tester, QueuedDraftState.pending, failure);
    expect(find.text(en.errorConnection), findsOneWidget);
    expect(find.text(en.outboxStateWaiting(0)), findsOneWidget);

    await show(tester, QueuedDraftState.pending, failure, language: 'ja');
    expect(find.text(ja.errorConnection), findsOneWidget);
  });

  testWidgets('does not call a waiting report rejected', (tester) async {
    // The check whether it already arrived can be refused as well.
    for (final state in [QueuedDraftState.pending, QueuedDraftState.creating]) {
      for (final status in [403, 404]) {
        await show(tester, state, Failure(FailureKind.status, status: status));
        expect(find.text(en.errorServerStatus(status)), findsOneWidget);
      }
    }
  });

  testWidgets('blames the server only for what it decided', (tester) async {
    await show(
      tester,
      QueuedDraftState.failed,
      const Failure(FailureKind.status, status: 403),
    );
    expect(find.text(en.outboxStateFailed), findsOneWidget);
    expect(find.text(en.reportNotAllowed), findsOneWidget);

    await show(
      tester,
      QueuedDraftState.failed,
      const Failure(FailureKind.notPrepared),
    );
    expect(find.text(en.outboxStateFailed), findsNothing);
    expect(find.text(en.outboxStateNotSent), findsOneWidget);
    expect(find.text(en.reportNotPrepared), findsOneWidget);
  });
}
