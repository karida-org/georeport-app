import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/connections/connection_store.dart';

void main() {
  final messenger =
      TestWidgetsFlutterBinding.ensureInitialized().defaultBinaryMessenger;
  const channel = MethodChannel('plugins.it_nomads.com/flutter_secure_storage');

  test('names a refusal of the device, whatever was asked', () async {
    messenger.setMockMethodCallHandler(
      channel,
      (_) async => throw PlatformException(code: 'Exception encountered'),
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final store = SecureSecretStore();

    for (final attempt in [
      () => store.read('a'),
      () => store.write('a', 'b'),
      () => store.delete('a'),
    ]) {
      await expectLater(attempt(), throwsA(isA<SecretStoreException>()));
    }
  });
}
