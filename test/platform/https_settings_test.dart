import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The native half of "https only": Android and iOS enforce it for the map
/// and other native code.
void main() {
  String read(String path) => File(path).readAsStringSync();
  const config = 'res/xml/network_security_config.xml';

  test('Android allows http in debug builds only', () {
    final permitting = Directory('android/app/src')
        .listSync(recursive: true)
        .whereType<File>()
        .where((file) => file.path.endsWith('.xml'))
        .where(
          (file) =>
              RegExp('cleartextTraffic(Permitted)?="true"')
                  .hasMatch(file.readAsStringSync()),
        )
        .map((file) => file.path);

    expect(permitting, ['android/app/src/debug/$config']);
    expect(
      read('android/app/src/main/$config'),
      contains('<base-config cleartextTrafficPermitted="false">'),
    );
    expect(
      read('android/app/src/main/AndroidManifest.xml'),
      contains('android:networkSecurityConfig="@xml/network_security_config"'),
    );
  });

  test('iOS makes no exception from its https rule', () {
    final plist = read('ios/Runner/Info.plist');

    expect(
      plist,
      matches(RegExp(r'<key>NSAllowsArbitraryLoads</key>\s*<false/>')),
    );
    expect(plist, isNot(contains('NSExceptionDomains')));
    expect(plist, isNot(contains('NSAllowsLocalNetworking')));
    expect(plist, isNot(contains('NSAllowsArbitraryLoadsInWebContent')));
    expect(plist, isNot(contains('NSAllowsArbitraryLoadsForMedia')));
  });
}
