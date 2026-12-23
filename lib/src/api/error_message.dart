import 'package:dio/dio.dart';

import 'origin_guard.dart';

/// What to tell the user about a failed request: the server's own words when
/// it sent some (Redmine lists what is wrong with a value), otherwise the
/// error as it is.
String errorMessage(Object error) {
  if (error is! DioException) {
    return '$error';
  }
  if (error.error case final ForeignRedirectException cause) {
    return '$cause';
  }
  final data = error.response?.data;
  if (data is Map<String, dynamic>) {
    if (data['errors'] case final List<dynamic> errors when errors.isNotEmpty) {
      return errors.join('\n');
    }
    if (data['error'] case final String message when message.isNotEmpty) {
      return message;
    }
  }
  return '$error';
}
