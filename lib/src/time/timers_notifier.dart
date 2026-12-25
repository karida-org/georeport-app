import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/documents.dart';
import '../storage/serial_queue.dart';
import 'issue_timer.dart';
import 'timer_store.dart';
import 'uuid.dart';

final timerStoreProvider = FutureProvider<TimerStore>((ref) async {
  final documents = await ref.watch(documentsDirectoryProvider.future);
  return TimerStore(File('${documents.path}/timers.json'));
});

/// The wall clock, as a seam so tests can freeze it.
final clockProvider = Provider<DateTime Function()>(
  (ref) =>
      () => DateTime.now().toUtc(),
);

final timersProvider = AsyncNotifierProvider<TimersNotifier, List<IssueTimer>>(
  TimersNotifier.new,
);

/// Owns the per-issue timers under the agreed model: any number of PAUSED
/// timers, at most one RUNNING. Starting (or resuming) a timer pauses the
/// running one, so total tracked time can never exceed wall clock; genuinely
/// parallel work stays a deliberate later feature, not a silent default.
/// Every mutation is persisted before it is reported.
class TimersNotifier extends AsyncNotifier<List<IssueTimer>> {
  TimerStore? _store;

  /// Each change starts from the result of the one before it.
  final _changes = SerialQueue();

  @override
  Future<List<IssueTimer>> build() async {
    final store = await ref.watch(timerStoreProvider.future);
    _store = store;
    return store.load();
  }

  DateTime get _now => ref.read(clockProvider)();

  List<IssueTimer> get _timers => state.value ?? const [];

  IssueTimer? get running =>
      _timers.where((timer) => timer.isRunning).firstOrNull;

  IssueTimer? timerFor(String? connectionId, int issueId) =>
      _timers.where((timer) => _is(timer, connectionId, issueId)).firstOrNull;

  static bool _is(IssueTimer timer, String? connectionId, int issueId) =>
      timer.issueId == issueId && timer.belongsTo(connectionId);

  /// Starts (or resumes) the timer for an issue. Returns the timer
  /// that was auto-paused to keep the one-running rule, so the UI can offer
  /// undo; null when nothing was running. That timer can belong to another
  /// connection.
  Future<IssueTimer?> start({
    required String? connectionId,
    required int issueId,
    required int projectId,
    required String subject,
  }) => _changes.run(() async {
    await future;
    final now = _now;
    final previous = running;
    if (previous != null && _is(previous, connectionId, issueId)) {
      return null; // already running
    }
    var timers = _pauseAll(now);
    if (timerFor(connectionId, issueId) != null) {
      timers = [
        for (final timer in timers)
          if (_is(timer, connectionId, issueId))
            timer.copyWith(connectionId: connectionId, runningSince: now)
          else
            timer,
      ];
    } else {
      timers = [
        ...timers,
        IssueTimer(
          id: newUuid(),
          connectionId: connectionId,
          issueId: issueId,
          projectId: projectId,
          subject: subject,
          startedAt: now,
          runningSince: now,
        ),
      ];
    }
    await _commit(timers);
    return previous;
  });

  /// With [stretch], only a timer that has been running since then.
  Future<void> pause(String? connectionId, int issueId, {DateTime? stretch}) =>
      _changes.run(() async {
        await future;
        final now = _now;
        await _commit([
          for (final timer in _timers)
            if (_is(timer, connectionId, issueId) &&
                timer.isRunning &&
                (stretch == null || timer.runningSince == stretch))
              timer.copyWith(
                accumulated: timer.elapsed(now),
                clearRunning: true,
              )
            else
              timer,
        ]);
      });

  /// Drops the timers of a removed connection; with [includeUnowned] also
  /// those from before timers recorded one.
  Future<void> removeFor(String connectionId, {required bool includeUnowned}) =>
      _changes.run(() async {
        final kept = [
          for (final timer in await future)
            if (timer.connectionId != connectionId &&
                !(includeUnowned && timer.connectionId == null))
              timer,
        ];
        if (kept.length != _timers.length) {
          await _commit(kept);
        }
      });

  /// Removes the timer and returns its total tracked time, for the quick
  /// log prefill. Null when no timer exists for the issue.
  Future<Duration?> stop(String? connectionId, int issueId) =>
      _changes.run(() async {
        await future;
        final timer = timerFor(connectionId, issueId);
        if (timer == null) {
          return null;
        }
        final elapsed = timer.elapsed(_now);
        await _commit([
          for (final t in _timers)
            if (!identical(t, timer)) t,
        ]);
        return elapsed;
      });

  /// Takes time that was [logged] off the timer [timerId], which may have been
  /// used since. One that has replaced it is left alone.
  /// A paused timer goes when no whole minute is left on it; a running one
  /// stays, because the user is working. The exception is the [stretch] that
  /// was logged: a timer running since then ends with it.
  Future<void> takeOff(
    String? connectionId,
    int issueId,
    Duration logged, {
    required String? timerId,
    DateTime? stretch,
  }) => _changes.run(() async {
    await future;
    bool isLogged(IssueTimer timer) =>
        _is(timer, connectionId, issueId) && timer.id == timerId;
    if (!_timers.any(isLogged)) {
      return;
    }
    final now = _now;
    await _commit([
      for (final timer in _timers)
        if (!isLogged(timer))
          timer
        else if (timer.isRunning
            ? stretch == null || timer.runningSince != stretch
            : timer.elapsed(now) - logged >= const Duration(minutes: 1))
          timer.copyWith(
            startedAt: now,
            accumulated: timer.elapsed(now) > logged
                ? timer.elapsed(now) - logged
                : Duration.zero,
            runningSince: timer.isRunning ? now : null,
          ),
    ]);
  });

  List<IssueTimer> _pauseAll(DateTime now) => [
    for (final timer in _timers)
      if (timer.isRunning)
        timer.copyWith(accumulated: timer.elapsed(now), clearRunning: true)
      else
        timer,
  ];

  Future<void> _commit(List<IssueTimer> timers) async {
    // Resolve the store on demand: a mutation racing build() must still
    // persist, or the survives-app-kill invariant silently breaks.
    final TimerStore store =
        _store ?? await ref.read(timerStoreProvider.future);
    _store = store;
    await store.save(timers);
    state = AsyncData(timers);
  }
}
