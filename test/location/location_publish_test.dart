import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/capture/device_location.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/features/location/location_sharing.dart';
import 'package:georeport/src/location/location_sharing_preference.dart';
import 'package:georeport/src/net/connectivity.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences_platform_interface/in_memory_shared_preferences_async.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_async_platform_interface.dart';

import '../helpers/fake_connection_manager.dart';
import '../helpers/scripted_adapter.dart';

/// What may happen between asking for a position and sending it.
void main() {
  final binding = TestWidgetsFlutterBinding.ensureInitialized();
  final a = scriptedSession('a', const [ScriptedReply(200)]);
  final b = scriptedSession('b', const [ScriptedReply(200)]);
  late Completer<LatLng?> fix;
  late FakeConnectionManager manager;
  late LocationSharingPreference preference;

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 20));

  /// Waits for something that has to happen, however busy the machine is.
  Future<void> until(bool Function() reached) async {
    for (var i = 0; i < 500 && !reached(); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  setUp(() async {
    SharedPreferencesAsyncPlatform.instance =
        InMemorySharedPreferencesAsync.empty();
    preference = LocationSharingPreference();
    a.adapter.requests.clear();
    b.adapter.requests.clear();
    fix = Completer();
    var asked = false;
    binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    manager = FakeConnectionManager(a.connection);
    final container = ProviderContainer(
      overrides: [
        connectionManagerProvider.overrideWith(() => manager),
        isOnlineProvider.overrideWithValue(true),
        deviceLocationProvider.overrideWithValue(() {
          asked = true;
          return fix.future;
        }),
      ],
    );
    addTearDown(container.dispose);
    addTearDown(
      () => binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed),
    );
    await preference.setEnabled('a', enabled: true);
    await container.read(connectionManagerProvider.future);
    // Sharing is on, so starting asks for a first position right away.
    container.listen(locationSharingProvider, (_, _) {});
    await until(() => asked);
  });

  Future<void> fixArrives() {
    fix.complete(const LatLng(35.68, 139.76));
    return settle();
  }

  test('sends the position to the connection it was shared with', () async {
    await fixArrives();
    await until(() => a.adapter.requests.isNotEmpty);
    expect(
      a.adapter.requests.single.uri.toString(),
      'https://a.example.org/gtt_sync/users/me/location',
    );
  });

  test('sends nothing once the app has left the foreground', () async {
    binding
      ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
      ..handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await fixArrives();
    expect(a.adapter.requests, isEmpty);
  });

  test('sends nothing after switching to another connection', () async {
    manager.switchTo(b.connection);
    await fixArrives();
    expect(a.adapter.requests, isEmpty);
    expect(b.adapter.requests, isEmpty);
  });

  test('sends nothing after sharing was turned off', () async {
    await preference.setEnabled('a', enabled: false);
    await fixArrives();
    expect(a.adapter.requests, isEmpty);
  });
}
