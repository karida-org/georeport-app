import 'package:dio/dio.dart';

import '../auth/token_manager.dart';
import 'never_sent.dart';

/// How a [GttSyncClient] authenticates: Redmine API key or OAuth bearer
/// tokens. Both ride the same `accept_api_auth` server surface.
sealed class ClientAuth {
  const ClientAuth();

  void install(Dio dio);
}

class ApiKeyAuth extends ClientAuth {
  const ApiKeyAuth(this.apiKey);

  final String apiKey;

  @override
  void install(Dio dio) {
    dio.options.headers['X-Redmine-API-Key'] = apiKey;
  }
}

class OAuthAuth extends ClientAuth {
  const OAuthAuth(this.manager);

  final TokenManager manager;

  @override
  void install(Dio dio) {
    dio.interceptors.add(_BearerInterceptor(manager, dio));
  }
}

/// Sets the bearer header per request (refreshing near expiry) and retries a
/// request exactly once after a 401 by forcing a refresh, so a token expiring
/// mid-session heals invisibly. A second 401 propagates: the session needs a
/// real re-authorization.
class _BearerInterceptor extends Interceptor {
  _BearerInterceptor(this._manager, this._dio);

  static const _retried = 'georeport.auth.retried';

  final TokenManager _manager;
  final Dio _dio;

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    final String token;
    try {
      token = await _manager.accessToken();
    } on Exception catch (error) {
      markHeldBack(options);
      return handler.reject(_notRenewed(options, error));
    }
    options.headers['Authorization'] = 'Bearer $token';
    handler.next(options);
  }

  /// A failed renewal, as a failure of [options] that has no response: what
  /// the token endpoint answered says nothing about the request itself.
  static DioException _notRenewed(RequestOptions options, Exception error) {
    if (error is! DioException) {
      return DioException(
        requestOptions: options,
        error: error,
        message: '$error',
      );
    }
    final status = error.response?.statusCode;
    final refused = const {400, 401, 403}.contains(status);
    return DioException(
      requestOptions: options,
      type: error.response == null ? error.type : DioExceptionType.unknown,
      error: refused
          ? const SignInExpiredException()
          : error.error ??
                (status == null
                    ? error.message
                    : SignInNotRenewedException(status)),
      message: refused ? '${const SignInExpiredException()}' : error.message,
    );
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    if (err.response?.statusCode != 401 || options.extra[_retried] == true) {
      return handler.next(err);
    }
    final sent = options.headers['Authorization'];
    try {
      if (!await _manager.forceRefresh(
        rejected: sent is String ? sent.replaceFirst('Bearer ', '') : null,
      )) {
        return handler.next(err);
      }
    } on Exception catch (error) {
      // The answer stays, since it is certain that the request was refused.
      // Why the sign-in could not be renewed is what the user has to know.
      return handler.next(err.copyWith(error: _notRenewed(options, error)));
    }
    options.extra[_retried] = true;
    try {
      final response = await _dio.fetch<dynamic>(options);
      return handler.resolve(response);
    } on DioException catch (retryError) {
      return handler.next(retryError);
    }
  }
}

/// The instance no longer renews this sign-in; the user has to sign in again.
class SignInExpiredException implements Exception {
  const SignInExpiredException();

  @override
  String toString() => 'The sign-in has expired. Sign in again.';
}

/// The sign-in was renewed, but this device could not save it. The next request
/// tries again.
class SignInNotSavedException implements Exception {
  const SignInNotSavedException();

  @override
  String toString() => 'The renewed sign-in could not be saved.';
}

/// The instance answered the renewal with an error of its own. The sign-in
/// may still be good, so trying again later can help.
class SignInNotRenewedException implements Exception {
  const SignInNotRenewedException(this.status);

  final int status;

  @override
  String toString() => 'The sign-in could not be renewed (code $status).';
}
