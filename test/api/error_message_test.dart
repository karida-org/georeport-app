import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/api/error_message.dart';

void main() {
  DioException answered(Object? body) {
    final options = RequestOptions(path: '/issues/1.json');
    return DioException.badResponse(
      statusCode: 422,
      requestOptions: options,
      response: Response(requestOptions: options, statusCode: 422, data: body),
    );
  }

  test('says what the server says is wrong', () {
    expect(
      errorMessage(
        answered({
          'errors': ['Subject cannot be blank', 'Due date is invalid'],
        }),
      ),
      'Subject cannot be blank\nDue date is invalid',
    );
    expect(
      errorMessage(answered({'error': 'You are not allowed to log time.'})),
      'You are not allowed to log time.',
    );
  });

  test('falls back to the error itself', () {
    expect(errorMessage(answered('<html>')), contains('422'));
    expect(errorMessage(const FormatException('bad')), contains('bad'));
  });
}
