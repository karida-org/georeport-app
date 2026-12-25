import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/base_url.dart';
import '../api/never_sent.dart';
import '../connections/active_connection.dart';
import '../connections/connection_gate.dart';
import 'timers_notifier.dart';
import 'unanswered_time_entry.dart';
import 'unanswered_time_entry_store.dart';
import 'uuid.dart';

final timeEntryLoggerProvider = Provider<TimeEntryLogger>(TimeEntryLogger.new);

enum TimeEntryOutcome {
  logged,

  /// An earlier attempt had logged it, and the entry is no longer there.
  goneSince,
}

/// What became of a time entry. Everyone who waits for the same request gets
/// the same object.
class TimeEntryResult {
  TimeEntryResult(this.outcome, {required this.timerKept});

  final TimeEntryOutcome outcome;

  /// Whether the timer could not be saved, so that it still includes time that
  /// is logged now.
  final bool timerKept;
}

/// Logs time once, also when the answer of the server gets lost.
///
/// On a server that knows the `Idempotency-Key`, every entry is stored with
/// its key before it is sent, and stays stored until the server has said what
/// became of it. On an older server an entry is sent as it always was: the
/// header would be ignored there, and promise something that is not true.
class TimeEntryLogger {
  TimeEntryLogger(this._ref);

  static const capability = 'time_entry_idempotency_key';

  final Ref _ref;

  /// The requests on their way, by key. The sheet can be closed and opened
  /// again meanwhile; it then waits for the same answer.
  final _running = <String, Future<TimeEntryResult>>{};

  Future<TimeEntryResult>? running(UnansweredTimeEntry entry) =>
      _running[entry.key];

  Future<UnansweredTimeEntryStore> get _store =>
      _ref.read(unansweredTimeEntryStoreProvider.future);

  /// Logs a new entry and closes the issue's timer. Throws a
  /// [TimeEntryUnansweredException] when it is not known whether the time was
  /// logged, or when the entry was not sent and is kept for a repeat. A [DioException] means that it was not, except from an older
  /// server, where nobody can tell.
  ///
  /// It takes the place of [replaces], an entry the user did not find on the
  /// server. That one is kept until then: the app can be closed before. An
  /// older server gets the new one without a key, so it is never repeated, but
  /// it is stored: otherwise the old one would be shown in its place.
  Future<TimeEntryResult> log(
    ActiveConnection session, {
    required int issueId,
    required int projectId,
    required Map<String, dynamic> payload,
    UnansweredTimeEntry? replaces,
  }) async {
    final connectionId = session.connection.id;
    final timers = _ref.read(timersProvider.notifier);
    final keyed = session.capabilities.supports(capability);
    try {
      // Right after a start they may still be on their way from the device.
      await _ref.read(timersProvider.future);
    } on Exception catch (error) {
      debugPrint('Logging time without the timers: $error');
    }
    final now = _ref.read(clockProvider)();
    // Taken before sending: one started meanwhile holds other work.
    final timer = timers.timerFor(connectionId, issueId);
    if (!keyed && replaces == null) {
      await session.client.createTimeEntry(issueId, payload);
      final timerSaved =
          timer == null ||
          await _bestEffort(
            () => timers.takeOff(
              connectionId,
              issueId,
              timer.elapsed(now),
              timerId: timer.id,
              stretch: timer.runningSince,
            ),
          );
      return TimeEntryResult(TimeEntryOutcome.logged, timerKept: !timerSaved);
    }
    final entry = UnansweredTimeEntry(
      key: newUuid(),
      connectionId: connectionId,
      issueId: issueId,
      projectId: projectId,
      payload: payload,
      createdAt: now,
      server: _serverOf(session),
      keyed: keyed,
      accountId: session.currentUser?.id,
      timerId: timer?.id,
      timed: timer?.elapsed(now),
    );
    return _track(entry, () async {
      final store = await _store;
      await _ref
          .read(connectionGateProvider)
          .write(connectionId, () => store.put(entry, replaces: replaces?.key));
      return _send(
        session,
        entry,
        repeated: false,
        stretch: timer?.runningSince,
      );
    });
  }

  Future<TimeEntryResult> _track(
    UnansweredTimeEntry entry,
    Future<TimeEntryResult> Function() task,
  ) async {
    final request = _running[entry.key] = task();
    try {
      return await request;
    } finally {
      // Not awaited: it is the request itself, which is done.
      unawaited(_running.remove(entry.key));
      _ref.invalidate(unansweredTimeEntriesProvider);
    }
  }

  /// Whether [entry] can be sent again without logging the time twice.
  bool canRepeat(ActiveConnection? session, UnansweredTimeEntry entry) =>
      session != null &&
      session.connection.id == entry.connectionId &&
      session.capabilities.supports(capability) &&
      entry.isRepeatable(
        server: _serverOf(session),
        accountId: session.currentUser?.id,
        now: _ref.read(clockProvider)(),
      );

  /// Where [entry] was sent, when the connection has moved away from there.
  String? movedFrom(ActiveConnection? session, UnansweredTimeEntry entry) =>
      session == null || entry.isFor(_serverOf(session)) ? null : entry.server;

  /// Where the requests of [session] go. The address of its connection can
  /// already be a new one, while the user is moving it.
  static String _serverOf(ActiveConnection session) =>
      withoutUserInfo(session.client.baseUrl);

  /// Sends [entry] again, unchanged. Throws like [log].
  Future<TimeEntryResult> repeat(
    ActiveConnection session,
    UnansweredTimeEntry entry,
  ) {
    if (!canRepeat(session, entry)) {
      throw StateError('Sending this entry again could log it twice');
    }
    return running(entry) ??
        _track(entry, () => _send(session, entry, repeated: true));
  }

  /// The user found [entry] on the server: it needs no answer any more, and
  /// its time comes off the timer. False when the timer could not be saved and
  /// still includes it.
  Future<bool> confirm(UnansweredTimeEntry entry) async {
    final timerSaved = await _settle(entry);
    _ref.invalidate(unansweredTimeEntriesProvider);
    return timerSaved;
  }

  /// [entry] is not on the server. Its time stays on the timer, to be logged
  /// again.
  Future<void> discard(UnansweredTimeEntry entry) async {
    await (await _store).remove(entry.key);
    _ref.invalidate(unansweredTimeEntriesProvider);
  }

  /// [stretch] is when the timer was started that the user is logging now. It
  /// ends with this entry; a timer started since then is other work.
  Future<TimeEntryResult> _send(
    ActiveConnection session,
    UnansweredTimeEntry entry, {
    required bool repeated,
    DateTime? stretch,
  }) async {
    if (entry.notSent) {
      // Not certain any more from here on, also when the app is closed now.
      await (await _store).update(entry.withNotSent(notSent: false));
      _ref.invalidate(unansweredTimeEntriesProvider);
    }
    final first = !repeated || entry.notSent;
    try {
      final outcome = await _deliver(session, entry);
      final timerSaved = await _settle(entry, stretch: stretch);
      return TimeEntryResult(outcome, timerKept: !timerSaved);
    } on DioException catch (error) {
      if (_notLogged(error.response?.statusCode, first: first)) {
        await discard(entry);
        rethrow;
      }
      await _pauseTimer(entry, stretch);
      throw TimeEntryUnansweredException(
        await _noteWhetherSent(entry, sent: !first || !neverSent(error)),
        error,
      );
      // An answer that cannot be read (a login page of the network, say) or a
      // failure after it: only the server knows, and repeating is safe.
      // ignore: avoid_catches_without_on_clauses
    } catch (error) {
      await _pauseTimer(entry, stretch);
      throw TimeEntryUnansweredException(
        entry.withNotSent(notSent: false),
        error,
      );
    }
  }

  /// [entry] as it is after an attempt that was not answered. If this cannot
  /// be stored, the entry counts as sent the next time, which is safe.
  Future<UnansweredTimeEntry> _noteWhetherSent(
    UnansweredTimeEntry entry, {
    required bool sent,
  }) async {
    final noted = entry.withNotSent(notSent: !sent);
    if (!sent) {
      try {
        await (await _store).update(noted);
      } on Exception catch (error) {
        debugPrint('Could not note that an entry was not sent: $error');
      }
    }
    return noted;
  }

  /// 201 for the first attempt that arrives, 200 for a repeated one, and 410
  /// when the entry it logged is no longer there. Without a key, a 410 says
  /// nothing about an entry.
  static Future<TimeEntryOutcome> _deliver(
    ActiveConnection session,
    UnansweredTimeEntry entry,
  ) async {
    try {
      await session.client.createTimeEntry(
        entry.issueId,
        entry.payload,
        idempotencyKey: entry.keyed ? entry.key : null,
      );
      return TimeEntryOutcome.logged;
    } on DioException catch (error) {
      if (entry.keyed && error.response?.statusCode == 410) {
        return TimeEntryOutcome.goneSince;
      }
      rethrow;
    }
  }

  /// Whether an answer rules out that the time was logged.
  ///
  /// A 422 always does: the entry is repeated unchanged, so it cannot be the
  /// one about a key used for something else. Other refusals speak only for
  /// their own request, not for an earlier one without an answer. A 503 says
  /// that the server cannot look at the key now, so it settles nothing.
  static bool _notLogged(int? status, {required bool first}) =>
      status == 422 ||
      (first &&
          status != null &&
          status >= 400 &&
          status < 500 &&
          status != 408);

  /// The entry is on the server, so its time comes off the timer. Without a
  /// timer at that time, one that is there now has nothing to do with it.
  /// False when the timer could not be saved.
  Future<bool> _settle(UnansweredTimeEntry entry, {DateTime? stretch}) async {
    if (!await (await _store).remove(entry.key)) {
      return true; // another attempt got its answer first
    }
    if (entry.timed case final Duration timed) {
      return _bestEffort(
        () => _ref
            .read(timersProvider.notifier)
            .takeOff(
              entry.connectionId,
              entry.issueId,
              timed,
              timerId: entry.timerId,
              stretch: stretch,
            ),
      );
    }
    return true;
  }

  /// The user was done with this [stretch] of work when logging it.
  Future<void> _pauseTimer(UnansweredTimeEntry entry, DateTime? stretch) async {
    if (stretch != null) {
      await _bestEffort(
        () => _ref
            .read(timersProvider.notifier)
            .pause(entry.connectionId, entry.issueId, stretch: stretch),
      );
    }
  }

  /// A timer that cannot be saved must not change what is said about the
  /// entry itself. False when that happened.
  static Future<bool> _bestEffort(Future<void> Function() task) async {
    try {
      await task();
      return true;
    } on Exception catch (error) {
      debugPrint('Could not update the timer of a logged entry: $error');
      return false;
    }
  }
}

/// The server has not said what became of [entry], or it was not sent at all
/// ([UnansweredTimeEntry.notSent]); it is kept for a repeat.
class TimeEntryUnansweredException implements Exception {
  const TimeEntryUnansweredException(this.entry, this.cause);

  final UnansweredTimeEntry entry;
  final Object cause;

  @override
  String toString() => 'No answer for this time entry: $cause';
}
