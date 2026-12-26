// ignore: deprecated_member_use
import 'package:flutter/material.dart' as legacy;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/app.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/terms/terms_acceptance.dart';
import 'package:material_ui/material_ui.dart';

import 'helpers/fake_terms_store.dart';
import 'helpers/in_memory_secret_store.dart';
import 'helpers/no_documents.dart';

Widget _app(Locale locale) {
  return ProviderScope(
    retry: (_, _) => null,
    overrides: [
      secretStoreProvider.overrideWithValue(InMemorySecretStore()),
      noDocuments,
      termsStoreProvider.overrideWithValue(FakeTermsStore(accepted: true)),
    ],
    child: GeoreportApp(locale: locale),
  );
}

void main() {
  testWidgets('boots to the connect screen in English', (tester) async {
    await tester.pumpWidget(_app(const Locale('en')));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Georeport'), findsOneWidget);
    expect(
      find.text('Capture and work on GTT-Redmine issues in the field.'),
      findsOneWidget,
    );
    expect(find.text('Continue'), findsOneWidget);
  });

  testWidgets('boots to the connect screen in Japanese', (tester) async {
    await tester.pumpWidget(_app(const Locale('ja')));
    await tester.pumpAndSettle();

    expect(find.bySemanticsLabel('Georeport'), findsOneWidget);
    expect(find.text('GTT-Redmine のチケットを現場から登録・処理できるアプリです。'), findsOneWidget);
    expect(find.text('次へ'), findsOneWidget);
  });

  testWidgets('dialogs and pickers speak the app language', (tester) async {
    await tester.pumpWidget(_app(const Locale('ja')));
    await tester.pumpAndSettle();

    final context = tester.element(find.text('次へ'));
    expect(MaterialLocalizations.of(context).cancelButtonLabel, 'キャンセル');
  });

  testWidgets('packages on the old Material library get the app theme', (
    tester,
  ) async {
    await tester.pumpWidget(_app(const Locale('ja')));
    await tester.pumpAndSettle();

    final context = tester.element(find.text('次へ'));
    expect(
      legacy.Theme.of(context).colorScheme.primary,
      Theme.of(context).colorScheme.primary,
    );
    expect(legacy.MaterialLocalizations.of(context).cancelButtonLabel, 'キャンセル');
  });
}
