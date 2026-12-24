import 'package:dio/dio.dart';

import '../../l10n/generated/app_localizations.dart';
import '../api/client_auth.dart';
import '../api/origin_guard.dart';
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
    SignInExpiredException() ||
    MissingCredentialsException() => l10n.errorSignInAgain,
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
