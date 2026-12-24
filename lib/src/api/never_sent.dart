import 'dart:io';

import 'package:dio/dio.dart';

/// Whether [error] proves that the request never left the device.
///
/// The type alone does not: dio also reports `connectionError` when the
/// server closes the connection before answering, and by then the request
/// has been sent and may well have been carried out. Only a failure to open
/// the socket is proof.
bool neverReachedServer(DioException error) =>
    error.type == DioExceptionType.connectionTimeout ||
    (error.type == DioExceptionType.connectionError &&
        error.error is SocketException);

const _heldBack = 'georeport.heldBack';

/// Notes that the app itself held back the request of [options], because it
/// could not renew the sign-in for it.
void markHeldBack(RequestOptions options) => options.extra[_heldBack] = true;

/// Like [neverReachedServer], and also true for a request the app held back.
bool neverSent(DioException error) =>
    neverReachedServer(error) || error.requestOptions.extra[_heldBack] == true;
