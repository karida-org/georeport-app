import '../api/gtt_sync_client.dart';
import '../api/models/capabilities.dart';
import '../api/models/current_user.dart';
import '../api/models/gtt_style_settings.dart';
import 'connection.dart';

/// The live, authenticated session for one saved connection.
class ActiveConnection {
  const ActiveConnection({
    required this.connection,
    required this.client,
    required this.capabilities,
    this.styleSettings = const GttStyleSettings(),
    this.currentUser,
    this.lastAccountId,
    this.newScopes = const [],
    this.signIn = 0,
  });

  final Connection connection;
  final GttSyncClient client;
  final Capabilities capabilities;

  /// Instance styling (status colors, tracker names/icons); defaults when
  /// the instance does not serve it.
  final GttStyleSettings styleSettings;

  /// The signed-in account, when the token or role allows reading it; null
  /// hides identity-scoped features such as "assigned to me".
  final CurrentUser? currentUser;

  /// The account these credentials had the last time, for a session that could
  /// not read its [currentUser]. Tells whose lists are on this device and no
  /// more: nothing may be sent or offered because of it.
  final int? lastAccountId;

  /// Whose lists on this device are the ones of this session.
  int? get listOwnerId => currentUser?.id ?? lastAccountId;

  /// Scopes the server advertises beyond what this session's OAuth grant
  /// carries; non-empty invites a re-authorization (see
  /// `newlyAdvertisedScopes`). Always empty for API-key sessions.
  final List<String> newScopes;

  /// Which sign-in of the connection this session belongs to. Another one can
  /// be of another account, also when neither could read its [currentUser].
  final int signIn;

  ActiveConnection withConnection(Connection renamed) => ActiveConnection(
    connection: renamed,
    client: client,
    capabilities: capabilities,
    styleSettings: styleSettings,
    currentUser: currentUser,
    lastAccountId: lastAccountId,
    newScopes: newScopes,
    signIn: signIn,
  );
}

/// What the UI observes: the saved list and the currently active session.
class ConnectionsState {
  const ConnectionsState({required this.connections, this.active});

  final List<Connection> connections;
  final ActiveConnection? active;

  Connection? saved(String connectionId) =>
      connections.where((c) => c.id == connectionId).firstOrNull;

  /// The same state with [changed] in place of the connection with its id.
  ConnectionsState withSaved(Connection changed) => ConnectionsState(
    connections: [
      for (final connection in connections)
        if (connection.id == changed.id) changed else connection,
    ],
    active: active?.connection.id == changed.id
        ? active?.withConnection(changed)
        : active,
  );
}
