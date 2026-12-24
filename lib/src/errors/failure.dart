import 'dart:io';

import 'package:dio/dio.dart';

import '../api/client_auth.dart';
import '../api/models/answered_user.dart';
import '../api/origin_guard.dart';
import '../api/transport.dart';
import '../auth/token_endpoint.dart';
import '../connections/connection_gate.dart';
import '../connections/connection_sessions.dart';

/// What can go wrong with a request, as far as the user is concerned. The
/// names are stored with unsent reports, so they must not change.
enum FailureKind {
  /// The server leads to another address, given as the text.
  foreignRedirect,
  httpsRequired,
  httpsNotOffered,
  certificate,
  signInAgain,
  signInNotSaved,
  connectionReplaced,
  otherAccount,

  /// The server says itself what is wrong, given as the text.
  server,

  /// An error of the server without a readable reason, only a status.
  status,
  notSignedIn,
  connection,
  timeout,
  unusableAnswer,

  /// A report could not be put together on this device.
  notPrepared,

  /// Anything else, with the error as the text.
  other,
}

/// A failure without its wording, so that it can be stored and still be shown
/// in the language the user has by then.
class Failure {
  const Failure(this.kind, {this.status, this.text});

  /// Sorts [error] into one of the kinds.
  factory Failure.of(Object error) {
    final cause = error is DioException ? error.error : error;
    return switch (cause) {
      // Refused, and the sign-in could not be renewed for this reason.
      DioException() => Failure.of(cause),
      ForeignRedirectException(:final origin) => Failure(
        FailureKind.foreignRedirect,
        text: origin,
      ),
      HttpsRequiredException() => const Failure(FailureKind.httpsRequired),
      HttpsNotOfferedException() => const Failure(FailureKind.httpsNotOffered),
      _ when isCertificateError(cause) => const Failure(
        FailureKind.certificate,
      ),
      SignInExpiredException() ||
      MissingCredentialsException() => const Failure(FailureKind.signInAgain),
      SignInNotRenewedException(:final status) => Failure(
        FailureKind.status,
        status: status,
      ),
      SignInNotSavedException() => const Failure(FailureKind.signInNotSaved),
      UnusableTokenAnswerException() => const Failure(
        FailureKind.unusableAnswer,
      ),
      OtherAccountException() => const Failure(FailureKind.otherAccount),
      SessionReplacedException() || ConnectionRemovedException() =>
        const Failure(FailureKind.connectionReplaced),
      _ =>
        _saidByServer(error) ??
            _ofConnection(error) ??
            Failure(FailureKind.other, text: '$error'),
    };
  }

  /// Null when [json] is not a failure this version knows.
  static Failure? fromJson(Object? json) {
    if (json is! Map<String, dynamic>) {
      return null;
    }
    final kind = FailureKind.values.asNameMap()[json['kind']];
    final status = json['status'];
    final text = json['text'];
    return kind == null
        ? null
        : Failure(
            kind,
            status: status is int ? status : null,
            text: text is String ? text : null,
          );
  }

  final FailureKind kind;

  /// The HTTP status, for [FailureKind.status].
  final int? status;

  /// The words that belong to the kind, see there.
  final String? text;

  Map<String, dynamic> toJson() => {
    'kind': kind.name,
    'status': ?status,
    'text': ?text,
  };

  @override
  String toString() => [kind.name, ?status, ?text].join(' ');

  static Failure? _saidByServer(Object error) {
    final data = error is DioException ? error.response?.data : null;
    if (data is Map<String, dynamic>) {
      if (data['errors'] case final List<dynamic> errors
          when errors.isNotEmpty) {
        return Failure(FailureKind.server, text: errors.join('\n'));
      }
      if (data['error'] case final String message when message.isNotEmpty) {
        return Failure(FailureKind.server, text: message);
      }
    }
    return null;
  }

  /// For a request without a readable reason: what became of it.
  static Failure? _ofConnection(Object error) {
    const lost = Failure(FailureKind.connection);
    const late = Failure(FailureKind.timeout);
    const unusable = Failure(FailureKind.unusableAnswer);
    if (error is! DioException) {
      return switch (error) {
        _ when _isLostConnection(error) => lost,
        // An answer without the expected content.
        FormatException() || TypeError() => unusable,
        _ => null,
      };
    }
    return switch (error.type) {
      DioExceptionType.connectionTimeout ||
      DioExceptionType.connectionError => lost,
      DioExceptionType.sendTimeout || DioExceptionType.receiveTimeout => late,
      DioExceptionType.badResponse => switch (error.response?.statusCode) {
        401 => const Failure(FailureKind.notSignedIn),
        final int status => Failure(FailureKind.status, status: status),
        _ => unusable,
      },
      // A connection that ends before the answer is complete, for example.
      _ when _isLostConnection(error.error) => lost,
      _ => switch (error.error) {
        // An answer that is not what it claims to be.
        FormatException() => unusable,
        // The app stopped the request itself and says why.
        final Exception reason => Failure(FailureKind.other, text: '$reason'),
        _ => unusable,
      },
    };
  }

  static bool _isLostConnection(Object? error) =>
      error is SocketException ||
      error is HttpException ||
      error is TlsException;
}
