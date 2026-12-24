import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:georeport/src/api/gtt_sync_client.dart';
import 'package:georeport/src/api/models/capabilities.dart';
import 'package:georeport/src/api/models/current_user.dart';
import 'package:georeport/src/connections/connection.dart';
import 'package:georeport/src/connections/connection_manager.dart';

import 'scripted_adapter.dart';

/// Lets a test decide which connection is active, and switch it.
class FakeConnectionManager extends ConnectionManager {
  FakeConnectionManager(this.initial);

  final ActiveConnection? initial;

  @override
  Future<ConnectionsState> build() async => _stateFor(initial);

  void switchTo(ActiveConnection? active) =>
      state = AsyncData(_stateFor(active));

  ConnectionsState _stateFor(ActiveConnection? active) => ConnectionsState(
    connections: [if (active != null) active.connection],
    active: active,
  );
}

/// Answers the question for the server's time outside the script, so that
/// tests script only what they are about.
class _SessionAdapter extends ScriptedAdapter {
  _SessionAdapter(super.replies);

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async => options.uri.path == '/gtt_sync/capabilities'
      ? ResponseBody.fromString(
          '{}',
          200,
          headers: {
            Headers.contentTypeHeader: [Headers.jsonContentType],
          },
        )
      : super.fetch(options, requestStream, cancelFuture);
}

/// A session on [baseUrl], or `https://<id>.example.org`, whose server answers
/// [replies].
({ActiveConnection connection, ScriptedAdapter adapter}) scriptedSession(
  String id,
  List<ScriptedReply> replies, {
  String? baseUrl,
  Map<String, Object> features = const {},
  CurrentUser? currentUser,
  int signIn = 0,
}) {
  final adapter = _SessionAdapter(replies);
  baseUrl ??= 'https://$id.example.org';
  return (
    adapter: adapter,
    connection: ActiveConnection(
      connection: Connection(
        id: id,
        label: id,
        baseUrl: baseUrl,
        authKind: ConnectionAuthKind.apiKey,
      ),
      client: GttSyncClient(
        baseUrl: baseUrl,
        dio: Dio(BaseOptions(baseUrl: baseUrl))..httpClientAdapter = adapter,
      ),
      capabilities: Capabilities.fromJson({'capabilities': features}),
      currentUser: currentUser,
      signIn: signIn,
    ),
  );
}
