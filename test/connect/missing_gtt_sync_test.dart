import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations.dart';
import 'package:georeport/src/api/gtt_sync_client.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/connections/connection_sessions.dart';
import 'package:georeport/src/errors/failure.dart';
import 'package:georeport/src/features/connect/connect_screen.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/in_memory_secret_store.dart';
import '../helpers/no_documents.dart';
import '../helpers/scripted_adapter.dart';

/// What a Redmine without the plugin answers.
const _notFound = ScriptedReply(404, {'status': 404, 'error': 'Not Found'});

GttSyncClient _client(String baseUrl, List<ScriptedReply> replies) =>
    GttSyncClient(
      baseUrl: baseUrl,
      dio: Dio(BaseOptions(baseUrl: baseUrl))
        ..httpClientAdapter = ScriptedAdapter(replies),
    );

Future<Failure> _failureOf(Future<Object?> request) async {
  try {
    await request;
  } on DioException catch (error) {
    return Failure.of(error);
  }
  fail('the request should have failed');
}

void main() {
  testWidgets('says that a server has no GTT Sync', (tester) async {
    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          secretStoreProvider.overrideWithValue(InMemorySecretStore()),
          noDocuments,
          clientFactoryProvider.overrideWithValue(
            (baseUrl, {auth}) => _client(baseUrl, const [_notFound]),
          ),
        ],
        child: const MaterialApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: ConnectScreen(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.enterText(
      find.byType(TextField).first,
      'https://redmine.example.org',
    );
    await tester.pump();
    await tester.tap(find.text(l10n.connectContinueButton));
    await tester.pumpAndSettle();

    expect(find.text(l10n.connectFailed(l10n.errorNoGttSync)), findsOneWidget);
    expect(find.textContaining('Not Found'), findsNothing);
  });

  test('also below a path and after a redirect', () async {
    final below = _client('https://example.org/redmine', const [_notFound]);
    expect(
      (await _failureOf(below.capabilities())).kind,
      FailureKind.noGttSync,
    );

    final moved = _client('https://example.org', const [
      ScriptedReply(302, {}, {
        'location': ['/redmine/gtt_sync/capabilities'],
      }),
      _notFound,
    ]);
    expect(
      (await _failureOf(moved.capabilities())).kind,
      FailureKind.noGttSync,
    );
  });

  test('other failures keep their own reason', () async {
    final down = _client('https://example.org', const [ScriptedReply(503)]);
    final failure = await _failureOf(down.capabilities());
    expect(failure.kind, FailureKind.status);
    expect(failure.status, 503);

    // A missing issue says nothing about the plugin.
    final issue = _client('https://example.org', const [ScriptedReply(404)]);
    expect((await _failureOf(issue.issueDocument(1))).status, 404);
  });
}
