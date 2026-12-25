import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/l10n/generated/app_localizations_en.dart';
import 'package:georeport/l10n/generated/app_localizations_ja.dart';
import 'package:georeport/src/api/client_auth.dart';
import 'package:georeport/src/api/client_errors.dart';
import 'package:georeport/src/auth/token_endpoint.dart';
import 'package:georeport/src/connections/active_client.dart';
import 'package:georeport/src/connections/connection_gate.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/connections/connection_store.dart';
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

  test('never shows the text of an unknown error', () {
    for (final error in [
      Exception('bad'),
      StateError('bad'),
      PlatformException(code: 'bad', message: 'bad'),
    ]) {
      expect(errorText(l10n, error), l10n.errorUnexpected);
    }
  });

  test('explains what the app itself found', () {
    for (final (error, text) in [
      (NotConnectedError(), l10n.errorNotConnected),
      (CredentialsRefusedError(), l10n.errorNotSignedIn),
      (UnusableAnswerError('no id'), l10n.errorUnusableAnswer),
      (const FileSystemException('full', '/data/x'), l10n.errorStorage),
      (const SecretStoreException('keystore'), l10n.errorStorage),
    ]) {
      expect(errorText(l10n, error), text);
    }
  });

  test('finds the reason behind a failed provider', () {
    final container = ProviderContainer(
      overrides: [
        connectionManagerProvider.overrideWithBuild(
          (_, _) => const ConnectionsState(connections: []),
        ),
      ],
    );
    addTearDown(container.dispose);

    Object? thrown;
    try {
      container.read(activeClientProvider);
      // ignore: avoid_catches_without_on_clauses
    } catch (error) {
      thrown = error;
    }

    expect(thrown, isA<ProviderException>());
    expect(errorText(l10n, thrown!), l10n.errorNotConnected);
  });

  test('explains a sign-in in the browser that did not work', () {
    String text(SignInProblem problem) =>
        errorText(l10n, OAuthFlowException('words', problem: problem));

    expect(text(SignInProblem.notOffered), l10n.errorSignInNotOffered);
    expect(text(SignInProblem.notOpened), l10n.errorSignInNotOpened);
    expect(text(SignInProblem.timedOut), l10n.errorSignInTimedOut);
    expect(text(SignInProblem.declined), l10n.errorSignInDeclined);
    expect(text(SignInProblem.incomplete), l10n.errorSignInIncomplete);
    expect(text(SignInProblem.saidByServer), 'words');
    expect(
      errorText(l10n, const UnusableTokenAnswerException('no token')),
      l10n.errorUnusableAnswer,
    );
  });

  test('says why a photo could not be added', () {
    PlatformException refused(String code) =>
        PlatformException(code: code, message: 'technical');

    for (final (error, text) in [
      (refused('camera_access_denied'), l10n.photoCameraNotAllowed),
      (refused('camera_access_restricted'), l10n.photoCameraNotAllowed),
      (refused('photo_access_denied'), l10n.photoLibraryNotAllowed),
      (refused('photo_access_restricted'), l10n.photoLibraryNotAllowed),
      (refused('no_available_camera'), l10n.photoNoCamera),
      (refused('invalid_image'), l10n.photoUnreadable),
      (const FileSystemException('gone', '/a.jpg'), l10n.photoUnreadable),
      (refused('multiple_request'), l10n.errorUnexpected),
    ]) {
      expect(photoErrorText(l10n, error), text);
    }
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
      failed(
        DioExceptionType.unknown,
        const HandshakeException('Connection terminated during handshake'),
      ),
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
      l10n.errorUnexpected,
    );
  });

  test('a server with faulty https is not a network problem', () {
    for (final reason in [
      'WRONG_VERSION_NUMBER',
      'SSLV3_ALERT_HANDSHAKE_FAILURE',
      'TLSV1_ALERT_PROTOCOL_VERSION',
      'TLSV1_ALERT_UNRECOGNIZED_NAME',
    ]) {
      final error = DioException.connectionError(
        requestOptions: RequestOptions(),
        reason: reason,
        error: HandshakeException(
          'Handshake error in client',
          OSError('\t$reason(tls_record.cc:127)'),
        ),
      );
      expect(errorText(l10n, error), l10n.errorHandshake);
    }
    const expired = HandshakeException(
      'Handshake error in client',
      OSError('CERTIFICATE_VERIFY_FAILED: certificate has expired'),
    );
    expect(errorText(l10n, expired), l10n.errorCertificate);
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
