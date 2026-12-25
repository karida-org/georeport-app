import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/client_errors.dart';
import '../api/gtt_sync_client.dart';
import 'connection_manager.dart';

/// The active connection's client; throws when nothing is connected, which
/// only happens if a data screen is reached without a session.
///
/// Lives with the connection rather than with any one feature: every feature
/// that talks to the server needs it, and so do shared widgets such as the
/// authenticated image loader.
final activeClientProvider = Provider.autoDispose<GttSyncClient>((ref) {
  final client = ref.watch(connectionManagerProvider).value?.active?.client;
  if (client == null) {
    throw NotConnectedError();
  }
  return client;
});

/// The id of the active connection, or null while nothing is connected. Data
/// kept on the device is filed under it.
final activeConnectionIdProvider = Provider.autoDispose<String?>(
  (ref) => ref.watch(
    connectionManagerProvider.select(
      (state) => state.value?.active?.connection.id,
    ),
  ),
);

/// The sign-in that the active session belongs to, see
/// [ActiveConnection.signIn].
final activeSignInProvider = Provider.autoDispose<int>(
  (ref) => ref.watch(
    connectionManagerProvider.select(
      (state) => state.value?.active?.signIn ?? 0,
    ),
  ),
);

/// The id of the account whose lists the active session may use; null when
/// nobody could tell so far. See [ActiveConnection.listOwnerId].
final listOwnerIdProvider = Provider.autoDispose<int?>(
  (ref) => ref.watch(
    connectionManagerProvider.select(
      (state) => state.value?.active?.listOwnerId,
    ),
  ),
);
