import 'package:dio/dio.dart';

import 'transport.dart';

/// Keeps a connection's credentials on the instance they were entered for.
///
/// Every request must go to the origin of the client's base URL. Redirects
/// are followed here rather than by the HTTP client, which would send the
/// API key header along to wherever the redirect points:
///
/// - within the origin (or from http to https on the same host) the request
///   is repeated with its credentials
/// - to another origin, only file downloads are followed, without any
///   credentials: attachments can live in separate object storage
/// - anything else fails with a [ForeignRedirectException]
///
/// Outside debug builds, nothing goes over http at any step.
class OriginGuard extends Interceptor {
  OriginGuard(this._dio, {Dio? foreign, this.allowHttp = httpAllowed})
    : _foreign = foreign ?? _foreignDio();

  static const _hops = 'georeport.redirects';
  static const _maxHops = 5;

  final Dio _dio;

  /// Carries no credentials and no connection-specific headers.
  final Dio _foreign;

  final bool allowHttp;

  static Dio _foreignDio() => Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 15),
      receiveTimeout: const Duration(seconds: 30),
    ),
  );

  @override
  void onRequest(RequestOptions options, RequestInterceptorHandler handler) {
    if (!allowHttp && !options.uri.isScheme('https')) {
      return handler.reject(HttpsOnly.refused(options));
    }
    if (!_mayCarryCredentials(options.uri)) {
      return handler.reject(_refused(options, options.uri));
    }
    options.followRedirects = false;
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions;
    final target = _redirectTarget(err.response);
    final hops = options.extra[_hops] as int? ?? 0;
    if (target == null || hops >= _maxHops) {
      return handler.next(err);
    }
    if (!allowHttp && !target.isScheme('https')) {
      return handler.next(HttpsOnly.refused(options));
    }
    if (_mayCarryCredentials(target)) {
      _followUpgrade(target);
      final next = options.copyWith(
        path: target.toString(),
        queryParameters: const {},
        extra: {...options.extra, _hops: hops + 1},
      );
      try {
        return handler.resolve(await _dio.fetch<dynamic>(next));
      } on DioException catch (error) {
        return handler.next(error);
      }
    }
    if (options.responseType == ResponseType.bytes &&
        (target.isScheme('https') || options.uri.isScheme('http'))) {
      try {
        return handler.resolve(
          await _download(target, mayUseHttp: options.uri.isScheme('http')),
        );
      } on DioException catch (error) {
        // Past the other interceptors: what that server says is neither
        // about the credentials nor about the instance's clock.
        return handler.reject(error);
      }
    }
    handler.next(_refused(options, target, err.response));
  }

  /// Fetches a file kept elsewhere. Redirects are followed step by step, so
  /// that none of them leaves https.
  Future<Response<List<int>>> _download(
    Uri target, {
    required bool mayUseHttp,
  }) async {
    var next = target;
    for (var hop = 0; ; hop++) {
      final response = await _foreign.getUri<List<int>>(
        next,
        options: Options(
          responseType: ResponseType.bytes,
          followRedirects: false,
          validateStatus: (status) =>
              status != null && status >= 200 && status < 400,
        ),
      );
      if (response.statusCode! < 300) {
        return response;
      }
      final further = _redirectTarget(response);
      if (further == null || hop >= _maxHops) {
        throw DioException.badResponse(
          statusCode: response.statusCode!,
          requestOptions: response.requestOptions,
          response: response,
        );
      }
      if (!further.isScheme('https') && !(allowHttp && mayUseHttp)) {
        throw HttpsOnly.refused(response.requestOptions);
      }
      next = further;
    }
  }

  /// An address saved as http whose server moves everything to https: go
  /// there directly from now on. Writes do not follow redirects, so they
  /// would never arrive otherwise, and the key travels encrypted.
  void _followUpgrade(Uri target) {
    final base = Uri.parse(_dio.options.baseUrl);
    if (base.isScheme('http') && target.isScheme('https')) {
      _dio.options.baseUrl = Uri(
        scheme: 'https',
        host: base.host,
        path: base.path,
      ).toString();
    }
  }

  /// Where [response] redirects a GET, or null when it does not. Writes are
  /// never repeated against a second address.
  Uri? _redirectTarget(Response<dynamic>? response) {
    if (response == null ||
        !const {301, 302, 303, 307, 308}.contains(response.statusCode) ||
        response.requestOptions.method != 'GET') {
      return null;
    }
    final location = Uri.tryParse(response.headers.value('location') ?? '');
    if (location == null || location.toString().isEmpty) {
      return null;
    }
    final target = response.requestOptions.uri.resolveUri(location);
    return target.isScheme('http') || target.isScheme('https') ? target : null;
  }

  bool _mayCarryCredentials(Uri target) {
    final base = Uri.parse(_dio.options.baseUrl);
    if (target.host != base.host) {
      return false;
    }
    return (target.scheme == base.scheme && target.port == base.port) ||
        // The usual upgrade of an address typed as http.
        (base.isScheme('http') &&
            base.port == 80 &&
            target.isScheme('https') &&
            target.port == 443);
  }

  DioException _refused(
    RequestOptions options,
    Uri target, [
    Response<dynamic>? response,
  ]) => DioException(
    requestOptions: options,
    response: response,
    type: response == null
        ? DioExceptionType.unknown
        : DioExceptionType.badResponse,
    error: ForeignRedirectException(target),
  );
}

/// The server pointed to another address, and following it there would have
/// taken the credentials along.
class ForeignRedirectException implements Exception {
  ForeignRedirectException(Uri target)
    : origin = Uri(
        scheme: target.scheme,
        host: target.host,
        port: target.hasPort ? target.port : null,
      ).toString();

  /// Scheme, host and port only: the rest of the address can carry a token.
  final String origin;

  @override
  String toString() =>
      'The server redirected to $origin. If that is the right address, '
      'connect to it directly.';
}
