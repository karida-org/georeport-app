import 'package:dio/dio.dart';

import '../../l10n/generated/app_localizations.dart';
import '../api/client_auth.dart';
import '../api/origin_guard.dart';
import '../connections/connection_sessions.dart';

/// What to tell the user about [error], in their language where the app knows
/// what went wrong, and without the HTTP client's wrapping.
String errorText(AppLocalizations l10n, Object error) {
  final cause = error is DioException ? error.error : error;
  return switch (cause) {
    ForeignRedirectException(:final origin) => l10n.errorForeignRedirect(
      origin,
    ),
    SignInExpiredException() ||
    MissingCredentialsException() => l10n.errorSignInAgain,
    _ => '$error',
  };
}
