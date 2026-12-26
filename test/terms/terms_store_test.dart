import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/terms/terms_acceptance.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

void main() {
  test('the accepted version survives a restart', () async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    expect(await TermsStore().acceptedVersion(), 0);

    await TermsStore().accept(currentTermsVersion);

    expect(await TermsStore().acceptedVersion(), currentTermsVersion);
  });
}
