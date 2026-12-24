import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/serial_queue.dart';

final connectionGateProvider = Provider<ConnectionGate>(
  (ref) => ConnectionGate(),
);

/// Orders everything written for a connection against its removal, and against
/// a new sign-in.
///
/// A request can be in flight while its connection is removed, and what it
/// brings back (renewed tokens, a schema, the issue list) must not be stored
/// again afterwards. Checking first and writing then is not enough, since the
/// removal can happen in between. So every such write runs through [write]:
/// [close] waits for the ones that have started and refuses all later ones.
///
/// A new sign-in can be another account's, so what the session before still
/// brings back must not be stored either. Such a write names its [signInOf].
class ConnectionGate {
  final _closed = <String>{};
  final _queues = <String, SerialQueue>{};
  final _signIns = <String, int>{};

  /// How often the user has signed in since the app started. A session keeps
  /// the number it was opened with.
  int signInOf(String connectionId) => _signIns[connectionId] ?? 0;

  /// To be called from within the [write] that stores the new credentials.
  void signedIn(String connectionId) =>
      _signIns[connectionId] = signInOf(connectionId) + 1;

  bool isClosed(String connectionId) => _closed.contains(connectionId);

  /// Runs [task] unless the connection has been removed, in which case it
  /// throws a [ConnectionRemovedException], or the user has signed in again
  /// since [signIn]: then it throws a [SessionReplacedException]. Keep [task]
  /// to the storage work itself: a removal waits for it.
  Future<T> write<T>(
    String connectionId,
    Future<T> Function() task, {
    int? signIn,
  }) => _queue(connectionId).run(() {
    if (isClosed(connectionId)) {
      throw const ConnectionRemovedException();
    }
    if (signIn != null && signIn != signInOf(connectionId)) {
      throw const SessionReplacedException();
    }
    return task();
  });

  /// Refuses writes from now on and completes when none is running.
  Future<void> close(String connectionId) {
    _closed.add(connectionId);
    return _queue(connectionId).run(() async {});
  }

  /// Takes a [close] back, for a removal that could not be carried out.
  void reopen(String connectionId) => _closed.remove(connectionId);

  SerialQueue _queue(String connectionId) =>
      _queues.putIfAbsent(connectionId, SerialQueue.new);
}

class ConnectionRemovedException implements Exception {
  const ConnectionRemovedException();

  @override
  String toString() => 'This connection has been removed.';
}

/// The user signed in again while an older session was still at work.
class SessionReplacedException implements Exception {
  const SessionReplacedException();

  @override
  String toString() => 'This session was replaced by a newer sign-in.';
}
