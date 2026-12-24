import 'dart:io';

import 'package:dio/dio.dart';

import '../../l10n/generated/app_localizations.dart';
import '../api/client_auth.dart';
import '../api/models/answered_user.dart';
import '../api/origin_guard.dart';
import '../api/transport.dart';
import '../auth/token_endpoint.dart';
import '../connections/connection_gate.dart';
import '../connections/connection_sessions.dart';

/// What to tell the user about [error]: in their language where the app knows
/// what went wrong, otherwise in the server's own words (Redmine lists what is
/// wrong with a value). Any other failed request gets a sentence of its own;
/// what did not come from a request is shown as it is.
String errorText(AppLocalizations l10n, Object error) {
  final cause = error is DioException ? error.error : error;
  return switch (cause) {
    // Refused, and the sign-in could not be renewed for this reason.
    DioException() => errorText(l10n, cause),
    ForeignRedirectException(:final origin) => l10n.errorForeignRedirect(
      origin,
    ),
    HttpsRequiredException() => l10n.errorHttpsRequired,
    HttpsNotOfferedException() => l10n.errorHttpsNotOffered,
    _ when isCertificateError(cause) => l10n.errorCertificate,
    SignInExpiredException() ||
    MissingCredentialsException() => l10n.errorSignInAgain,
    SignInNotRenewedException(:final status) => l10n.errorServerStatus(status),
    SignInNotSavedException() => l10n.errorSignInNotSaved,
    UnusableTokenAnswerException() => l10n.errorUnusableAnswer,
    OtherAccountException() => l10n.errorOtherAccount,
    SessionReplacedException() ||
    ConnectionRemovedException() => l10n.errorConnectionReplaced,
    _ => _serverMessage(error) ?? _connectionMessage(l10n, error) ?? '$error',
  };
}

/// For a request without a readable reason: what became of it.
String? _connectionMessage(AppLocalizations l10n, Object error) {
  if (error is! DioException) {
    return switch (error) {
      _ when _isLostConnection(error) => l10n.errorConnection,
      // An answer without the expected content.
      FormatException() || TypeError() => l10n.errorUnusableAnswer,
      _ => null,
    };
  }
  return switch (error.type) {
    DioExceptionType.connectionTimeout ||
    DioExceptionType.connectionError => l10n.errorConnection,
    DioExceptionType.sendTimeout ||
    DioExceptionType.receiveTimeout => l10n.errorTimeout,
    DioExceptionType.badResponse => switch (error.response?.statusCode) {
      401 => l10n.errorNotSignedIn,
      final int status => l10n.errorServerStatus(status),
      _ => l10n.errorUnusableAnswer,
    },
    // A connection that ends before the answer is complete, for example.
    _ when _isLostConnection(error.error) => l10n.errorConnection,
    _ => switch (error.error) {
      // An answer that is not what it claims to be.
      FormatException() => l10n.errorUnusableAnswer,
      // The app stopped the request itself and says why.
      final Exception reason => '$reason',
      _ => l10n.errorUnusableAnswer,
    },
  };
}

bool _isLostConnection(Object? error) =>
    error is SocketException || error is HttpException || error is TlsException;

String? _serverMessage(Object error) {
  final data = error is DioException ? error.response?.data : null;
  if (data is Map<String, dynamic>) {
    if (data['errors'] case final List<dynamic> errors when errors.isNotEmpty) {
      return errors.join('\n');
    }
    if (data['error'] case final String message when message.isNotEmpty) {
      return message;
    }
  }
  return null;
}
