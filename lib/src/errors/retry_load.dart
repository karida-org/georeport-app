import 'package:dio/dio.dart';
import 'package:flutter_riverpod/misc.dart';

import 'failure.dart';

/// When a load that failed is tried again without asking the user, who sees
/// a progress indicator until then. Null shows the error at once.
///
/// A short gap in the network, or a hiccup of the device, can be over a moment
/// later. Anything else would only delay the error: the server gives the same
/// answer again, and after a time-out the user has waited long enough.
Duration? retryLoad(int retries, Object error) {
  if (retries >= 2 || error is Error || error is ProviderException) {
    return null;
  }
  // The reason can be inside: a request that was refused, and a sign-in that
  // could not be renewed because of a time-out.
  for (Object? cause = error; cause is DioException; cause = cause.error) {
    if (cause.type == DioExceptionType.connectionTimeout) {
      return null;
    }
  }
  return switch (Failure.of(error).kind) {
    FailureKind.connection ||
    FailureKind.storage ||
    FailureKind.other => Duration(milliseconds: 500 * (retries + 1)),
    _ => null,
  };
}
