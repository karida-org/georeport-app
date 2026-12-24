import '../../l10n/generated/app_localizations.dart';
import '../errors/failure.dart';

/// What to tell the user about [error]: in their language where the app knows
/// what went wrong, otherwise in the server's own words (Redmine lists what is
/// wrong with a value). Any other failed request gets a sentence of its own;
/// what did not come from a request is shown as it is.
String errorText(AppLocalizations l10n, Object error) =>
    failureText(l10n, Failure.of(error));

/// The same for a failure that was sorted, and maybe stored, before.
String failureText(AppLocalizations l10n, Failure failure) =>
    switch (failure.kind) {
      FailureKind.foreignRedirect => l10n.errorForeignRedirect(
        failure.text ?? '',
      ),
      FailureKind.httpsRequired => l10n.errorHttpsRequired,
      FailureKind.httpsNotOffered => l10n.errorHttpsNotOffered,
      FailureKind.certificate => l10n.errorCertificate,
      FailureKind.signInAgain => l10n.errorSignInAgain,
      FailureKind.signInNotSaved => l10n.errorSignInNotSaved,
      FailureKind.connectionReplaced => l10n.errorConnectionReplaced,
      FailureKind.otherAccount => l10n.errorOtherAccount,
      FailureKind.status when failure.status != null => l10n.errorServerStatus(
        failure.status!,
      ),
      FailureKind.notSignedIn => l10n.errorNotSignedIn,
      FailureKind.connection => l10n.errorConnection,
      FailureKind.timeout => l10n.errorTimeout,
      FailureKind.notPrepared => l10n.reportNotPrepared,
      FailureKind.server ||
      FailureKind.other when failure.text != null => failure.text!,
      _ => l10n.errorUnusableAnswer,
    };

/// Like [failureText], for a report that could not be sent: a status that says
/// what the user can do about the report gets its own sentence.
String reportFailureText(AppLocalizations l10n, Failure failure) =>
    switch (failure) {
      Failure(kind: FailureKind.status, status: 403) => l10n.reportNotAllowed,
      Failure(kind: FailureKind.status, status: 404 || 410) =>
        l10n.reportNotFound,
      Failure(kind: FailureKind.status, status: 413) => l10n.reportTooLarge,
      _ => failureText(l10n, failure),
    };
