import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations_en.dart';
import 'package:georeport/l10n/generated/app_localizations_ja.dart';
import 'package:georeport/src/api/client_auth.dart';
import 'package:georeport/src/connections/connection_gate.dart';
import 'package:georeport/src/widgets/error_text.dart';

void main() {
  final l10n = AppLocalizationsEn();

  DioException answered(Object? body, {int status = 422}) {
    final options = RequestOptions(path: '/issues/1.json');
    return DioException.badResponse(
      statusCode: status,
      requestOptions: options,
      response: Response(
        requestOptions: options,
        statusCode: status,
        data: body,
      ),
    );
  }

  test('says what the server says is wrong', () {
    expect(
      errorText(
        l10n,
        answered({
          'errors': ['Subject cannot be blank', 'Due date is invalid'],
        }),
      ),
      'Subject cannot be blank\nDue date is invalid',
    );
    expect(
      errorText(l10n, answered({'error': 'You are not allowed to log time.'})),
      'You are not allowed to log time.',
    );
  });

  test('falls back to the error itself', () {
    expect(errorText(l10n, Exception('bad')), contains('bad'));
  });

  test('explains an answer without the expected content', () {
    for (final error in [const FormatException('bad'), TypeError()]) {
      expect(errorText(l10n, error), l10n.errorUnusableAnswer);
    }
  });

  test('explains a request that got no usable answer', () {
    final options = RequestOptions(path: '/issues/1.json');
    DioException failed(DioExceptionType type, [Object? cause]) =>
        DioException(requestOptions: options, type: type, error: cause);

    for (final error in [
      failed(DioExceptionType.connectionError),
      failed(DioExceptionType.connectionTimeout),
      failed(DioExceptionType.unknown, const HttpException('closed early')),
      failed(DioExceptionType.unknown, const HandshakeException('eof')),
      const SocketException('Failed host lookup'),
    ]) {
      expect(errorText(l10n, error), l10n.errorConnection);
    }
    for (final type in [
      DioExceptionType.sendTimeout,
      DioExceptionType.receiveTimeout,
    ]) {
      expect(errorText(l10n, failed(type)), l10n.errorTimeout);
    }
    expect(errorText(l10n, answered('<html>')), l10n.errorServerStatus(422));
    expect(errorText(l10n, answered('', status: 401)), l10n.errorNotSignedIn);
    for (final cause in [const FormatException('at offset 1'), null]) {
      expect(
        errorText(l10n, failed(DioExceptionType.unknown, cause)),
        l10n.errorUnusableAnswer,
      );
    }
    for (final cause in const [
      SessionReplacedException(),
      ConnectionRemovedException(),
    ]) {
      expect(
        errorText(l10n, failed(DioExceptionType.unknown, cause)),
        l10n.errorConnectionReplaced,
      );
    }
    expect(
      errorText(l10n, failed(DioExceptionType.unknown, Exception('stopped'))),
      contains('stopped'),
    );
  });

  test('explains an expired sign-in in the language of the user', () {
    final error = DioException(
      requestOptions: RequestOptions(),
      error: const SignInExpiredException(),
    );
    expect(errorText(l10n, error), l10n.errorSignInAgain);
    final ja = AppLocalizationsJa();
    expect(errorText(ja, error), ja.errorSignInAgain);
  });
}
