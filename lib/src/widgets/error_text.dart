import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../../l10n/generated/app_localizations.dart';
import '../errors/failure.dart';

/// What to tell the user about [error]: in their language where the app knows
/// what went wrong, otherwise in the server's own words (Redmine lists what is
/// wrong with a value). The text of any other error is for developers, so it
/// is never shown.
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
      FailureKind.handshake => l10n.errorHandshake,
      FailureKind.signInAgain => l10n.errorSignInAgain,
      FailureKind.signInNotSaved => l10n.errorSignInNotSaved,
      FailureKind.connectionReplaced => l10n.errorConnectionReplaced,
      FailureKind.otherAccount => l10n.errorOtherAccount,
      FailureKind.noGttSync => l10n.errorNoGttSync,
      FailureKind.status when failure.status != null => l10n.errorServerStatus(
        failure.status!,
      ),
      FailureKind.notSignedIn => l10n.errorNotSignedIn,
      FailureKind.connection => l10n.errorConnection,
      FailureKind.timeout => l10n.errorTimeout,
      FailureKind.notPrepared => l10n.reportNotPrepared,
      FailureKind.notConnected => l10n.errorNotConnected,
      FailureKind.storage => l10n.errorStorage,
      FailureKind.signInNotOffered => l10n.errorSignInNotOffered,
      FailureKind.signInNotOpened => l10n.errorSignInNotOpened,
      FailureKind.signInTimedOut => l10n.errorSignInTimedOut,
      FailureKind.signInDeclined => l10n.errorSignInDeclined,
      FailureKind.signInIncomplete => l10n.errorSignInIncomplete,
      FailureKind.other => l10n.errorUnexpected,
      FailureKind.server when failure.text != null => failure.text!,
      _ => l10n.errorUnusableAnswer,
    };

/// Like [failureText], for a report that was rejected: a status that says
/// what the user can do about the report gets its own sentence.
String reportFailureText(AppLocalizations l10n, Failure failure) =>
    switch (failure) {
      Failure(kind: FailureKind.status, status: 403) => l10n.reportNotAllowed,
      Failure(kind: FailureKind.status, status: 404 || 410) =>
        l10n.reportNotFound,
      Failure(kind: FailureKind.status, status: 413) => l10n.reportTooLarge,
      _ => failureText(l10n, failure),
    };

/// Why a photo could not be added. The codes are those of the image_picker
/// plugin, which gives no other way to tell a denied permission.
String photoErrorText(AppLocalizations l10n, Object error) {
  debugPrint('Could not add a photo: $error');
  return switch (error) {
    PlatformException(
      code: 'camera_access_denied' || 'camera_access_restricted',
    ) =>
      l10n.photoCameraNotAllowed,
    PlatformException(
      code: 'photo_access_denied' || 'photo_access_restricted',
    ) =>
      l10n.photoLibraryNotAllowed,
    PlatformException(code: 'no_available_camera') => l10n.photoNoCamera,
    PlatformException(code: 'invalid_image') ||
    FileSystemException() => l10n.photoUnreadable,
    _ => errorText(l10n, error),
  };
}
