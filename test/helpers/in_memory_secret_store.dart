import 'package:georeport/src/connections/connection_store.dart';

/// In-memory [SecretStore] for tests; no platform channels involved.
class InMemorySecretStore implements SecretStore {
  final Map<String, String> values = {};

  /// Keys whose writes fail, as when the device's secure storage does.
  bool Function(String key) failWrites = (_) => false;

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async {
    if (failWrites(key)) {
      throw Exception('storage unavailable');
    }
    values[key] = value;
  }

  @override
  Future<void> delete(String key) async => values.remove(key);
}
