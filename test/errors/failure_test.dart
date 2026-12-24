import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations_en.dart';
import 'package:georeport/src/errors/failure.dart';
import 'package:georeport/src/widgets/error_text.dart';

void main() {
  final l10n = AppLocalizationsEn();
  Failure? stored(Failure failure) =>
      Failure.fromJson(jsonDecode(jsonEncode(failure.toJson())));

  test('every kind survives being stored and has a text', () {
    for (final kind in FailureKind.values) {
      final failure = Failure(kind, status: 500, text: 'words');
      final again = stored(failure)!;
      expect(again.kind, kind);
      expect(again.status, 500);
      expect(again.text, 'words');
      expect(failureText(l10n, again), failureText(l10n, failure));
      expect(failureText(l10n, Failure(kind)), isNotEmpty);
    }
  });

  test('what this version does not know is no failure', () {
    for (final json in [
      null,
      'connection',
      {'kind': 'invented'},
      {'status': 500},
    ]) {
      expect(Failure.fromJson(json), isNull);
    }
    final odd = Failure.fromJson(const {'kind': 'status', 'status': 'x'})!;
    expect(failureText(l10n, odd), l10n.errorUnusableAnswer);
  });

  test('a report gets its own words where the user can act', () {
    String text(int status) =>
        reportFailureText(l10n, Failure(FailureKind.status, status: status));

    expect(text(403), l10n.reportNotAllowed);
    expect(text(404), l10n.reportNotFound);
    expect(text(410), l10n.reportNotFound);
    expect(text(413), l10n.reportTooLarge);
    expect(text(500), l10n.errorServerStatus(500));
    expect(
      reportFailureText(
        l10n,
        const Failure(FailureKind.server, text: 'Subject cannot be blank'),
      ),
      'Subject cannot be blank',
    );
  });
}
