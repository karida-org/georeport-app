import 'package:dio/dio.dart';

import '../../l10n/generated/app_localizations.dart';
import '../api/client_auth.dart';
import '../api/models/answered_user.dart';
import '../api/origin_guard.dart';
import '../api/transport.dart';
import '../connections/connection_sessions.dart';

/// What to tell the user about [error]: in their language where the app knows
/// what went wrong, otherwise in the server's own words (Redmine lists what is
/// wrong with a value), otherwise the error as it is.
String errorText(AppLocalizations l10n, Object error) {
  final cause = error is DioException ? error.error : error;
  return switch (cause) {
    ForeignRedirectException(:final origin) => l10n.errorForeignRedirect(
      origin,
    ),
    HttpsRequiredException() => l10n.errorHttpsRequired,
    HttpsNotOfferedException() => l10n.errorHttpsNotOffered,
    _ when isCertificateError(cause) => l10n.errorCertificate,
    SignInExpiredException() ||
    MissingCredentialsException() => l10n.errorSignInAgain,
    OtherAccountException() => l10n.errorOtherAccount,
    _ => _serverMessage(error) ?? '$error',
  };
}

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
