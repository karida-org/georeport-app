import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/nav/terms_of_use.dart';

void main() {
  test('the address follows the language', () {
    const japanese = 'https://georeport.org/terms/';
    const english = 'https://georeport.org/en/terms/';
    expect('${termsOfUseUrl(const Locale('ja', 'JP'))}', japanese);
    expect('${termsOfUseUrl(const Locale('en'))}', english);
    expect('${termsOfUseUrl(const Locale('de'))}', english);
  });
}
