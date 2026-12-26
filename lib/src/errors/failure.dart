import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/misc.dart';

import '../api/client_auth.dart';
import '../api/client_errors.dart';
import '../api/gtt_sync_client.dart';
import '../api/models/answered_user.dart';
import '../api/origin_guard.dart';
import '../api/transport.dart';
import '../auth/token_endpoint.dart';
import '../connections/connection_gate.dart';
import '../connections/connection_sessions.dart';
import '../connections/connection_store.dart';

/// What can go wrong with a request, as far as the user is concerned. The
/// names are stored with unsent reports, so they must not change.
enum FailureKind {
  /// The server leads to another address, given as the text.
  foreignRedirect,
  httpsRequired,
  httpsNotOffered,
  certificate,

  /// No encrypted connection came about, for another reason.
  handshake,
  signInAgain,
  signInNotSaved,
  connectionReplaced,
  otherAccount,

  /// Nothing at this address answers for the plugin the app talks to.
  noGttSync,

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
  notConnected,

  /// This device could not read or write its own files.
  storage,
  signInNotOffered,
  signInNotOpened,
  signInTimedOut,
  signInDeclined,
  signInIncomplete,

  /// Anything else. The error itself goes to the log, not to the user.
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
      // Thrown while a provider was built that another one needs.
      ProviderException(:final exception) => Failure.of(exception),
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
      _ when isHandshakeRefused(cause) => const Failure(FailureKind.handshake),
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
      OAuthFlowException(:final problem, :final message) => switch (problem) {
        SignInProblem.notOffered => const Failure(FailureKind.signInNotOffered),
        SignInProblem.notOpened => const Failure(FailureKind.signInNotOpened),
        SignInProblem.timedOut => const Failure(FailureKind.signInTimedOut),
        SignInProblem.declined => const Failure(FailureKind.signInDeclined),
        SignInProblem.saidByServer => Failure(
          FailureKind.server,
          text: message,
        ),
        SignInProblem.incomplete => const Failure(FailureKind.signInIncomplete),
      },
      CredentialsRefusedError() => const Failure(FailureKind.notSignedIn),
      UnusableAnswerError() => const Failure(FailureKind.unusableAnswer),
      NotConnectedError() => const Failure(FailureKind.notConnected),
      FileSystemException() ||
      SecretStoreException() => const Failure(FailureKind.storage),
      OtherAccountException() => const Failure(FailureKind.otherAccount),
      SessionReplacedException() || ConnectionRemovedException() =>
        const Failure(FailureKind.connectionReplaced),
      // Before the server's own words: Redmine only says "Not Found" here.
      _ when _isWithoutGttSync(error) => const Failure(FailureKind.noGttSync),
      _ => _saidByServer(error) ?? _ofConnection(error) ?? _unknown(error),
    };
  }

  static Failure _unknown(Object error) {
    debugPrint('Shown without details: $error');
    return const Failure(FailureKind.other);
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

  /// Only for the capabilities: a 404 for anything else is about that thing.
  static bool _isWithoutGttSync(Object error) =>
      error is DioException &&
      error.response?.statusCode == 404 &&
      // Not `path`: after a redirect that is the whole address.
      error.requestOptions.uri.path.endsWith(GttSyncClient.capabilitiesPath);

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
        // The app stopped the request itself.
        final Exception reason => _unknown(reason),
        _ => unusable,
      },
    };
  }

  static bool _isLostConnection(Object? error) =>
      error is SocketException ||
      error is HttpException ||
      error is TlsException;
}
