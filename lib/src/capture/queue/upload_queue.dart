import 'dart:async';
import 'dart:io';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/client_errors.dart';
import '../../connections/connection_gate.dart';
import '../../connections/connection_manager.dart';
import '../../errors/failure.dart';
import '../issue_draft.dart';
import 'draft_store.dart';
import 'draft_submitted_signal.dart';
import 'draft_submitter.dart';
import 'queued_draft.dart';

/// Connectivity changes; a provider seam so tests can inject a quiet stream.
final connectivityChangesProvider = StreamProvider<List<ConnectivityResult>>(
  (ref) => Connectivity().onConnectivityChanged,
);

final uploadQueueProvider =
    AsyncNotifierProvider<UploadQueue, List<QueuedDraft>>(UploadQueue.new);

/// Outbox entries belonging to the active connection: the slice the UI
/// shows and the queue processes. Entries of other saved connections wait
/// on disk until their connection becomes active again.
final activeOutboxEntriesProvider = Provider.autoDispose<List<QueuedDraft>>((
  ref,
) {
  final activeId = ref
      .watch(connectionManagerProvider)
      .value
      ?.active
      ?.connection
      .id;
  final entries = ref.watch(uploadQueueProvider).value ?? const [];
  return [
    for (final entry in entries)
      if (entry.connectionId == activeId) entry,
  ];
});

/// Owns the outbox lifecycle: entries enter on submit, get processed with
/// backoff whenever the app starts, connectivity returns, or the user asks,
/// and leave once the issue exists on the server.
class UploadQueue extends AsyncNotifier<List<QueuedDraft>> {
  DraftStore? _store;
  bool _processing = false;
  Timer? _timer;

  @override
  Future<List<QueuedDraft>> build() async {
    final store = await ref.watch(draftStoreProvider.future);
    ref.listen(connectivityChangesProvider, (previous, next) {
      final results = next.value;
      if (results != null &&
          results.any((result) => result != ConnectivityResult.none)) {
        unawaited(process());
      }
    });
    // Drafts wait on disk until their connection is active again, which is
    // also how a restart begins: the session usually comes up after this.
    ref.listen(
      connectionManagerProvider.select(
        (state) => state.value?.active?.connection.id,
      ),
      (previous, next) {
        if (next != null) {
          unawaited(process());
        }
      },
    );
    ref.onDispose(() => _timer?.cancel());
    await store.sweepOrphans();
    final initial = await store.list();
    // Only now: a pass during the sweep could lose the file it is writing.
    _store = store;
    // Entries left over from a previous run start moving right away. An
    // event-queue task runs after Riverpod has committed the build result,
    // so process() never touches state mid-build.
    unawaited(Future(process));
    return initial;
  }

  String? get _activeConnectionId =>
      ref.read(connectionManagerProvider).value?.active?.connection.id;

  /// Submits a fresh draft: persist first, then try immediately.
  /// Returns the new issue id when it went through right now, or null when
  /// the entry stays parked in the outbox for automatic retry.
  ///
  /// Permanent rejections throw a [QueueSubmitException]. The rejected entry
  /// stays in the outbox: the user may have left the form while the report
  /// was being sent, and then this is the only copy. A form that is still
  /// open holds the draft itself and discards the entry.
  Future<int?> submit(IssueDraft draft) async {
    // Building sweeps leftovers from the outbox directory; adding photos
    // before that is done would have them swept away too.
    await future;
    final store = _store;
    final active = ref.read(connectionManagerProvider).value?.active;
    if (store == null || active == null) {
      throw NotConnectedError();
    }
    final queued = QueuedDraft(
      id: DraftStore.newId(),
      connectionId: active.connection.id,
      createdAt: DateTime.now().toUtc(),
      projectId: draft.projectId,
      trackerId: draft.trackerId,
      subject: draft.subject,
      description: draft.description,
      location: draft.location,
      customFieldValues: draft.customFieldValues,
    );
    // After a new sign-in that could not be opened, the session before goes
    // on. The outbox would send its report with the new credentials later,
    // which can be another account's.
    final entry = await ref
        .read(connectionGateProvider)
        .write(
          queued.connectionId,
          signIn: active.signIn,
          () => store.add(queued, draft.photos),
        );
    final SubmitResult? result;
    try {
      await _refresh();
      result = await _processOne(entry);
    } on FileSystemException {
      // The draft is saved. An error would invite the user to send it again.
      _scheduleNextRun();
      return null;
    }
    switch (result) {
      case SubmitCreated(:final issueId):
        return issueId;
      case SubmitRetryLater():
        _scheduleNextRun();
        return null;
      case SubmitFailed(draft: final rejected):
        throw QueueSubmitException(
          rejected.failure ?? const Failure(FailureKind.unusableAnswer),
          draftId: rejected.id,
        );
      case SubmitDiscarded():
        return null;
      case null:
        // Another pass holds the lock; it works from an older snapshot, so
        // make sure this new entry gets a timer of its own.
        _scheduleNextRun();
        return null;
    }
  }

  /// Processes every due entry of the active connection, oldest first.
  /// One bad entry never blocks the rest, and the next run is always
  /// scheduled, whatever happens.
  Future<void> process() async {
    final store = _store;
    if (store == null || _processing) {
      return;
    }
    _processing = true;
    var createdAny = false;
    try {
      final activeId = _activeConnectionId;
      if (activeId == null) {
        return;
      }
      final now = DateTime.now().toUtc();
      for (final snapshot in await store.list()) {
        if (snapshot.connectionId != activeId ||
            snapshot.state == QueuedDraftState.failed ||
            !snapshot.isDue(now)) {
          continue;
        }
        // The user can discard an entry from the outbox while this pass
        // runs; one stat per entry honors that without rescanning the
        // whole store.
        if (!store.exists(snapshot.id)) {
          continue;
        }
        try {
          final result = await _processOne(
            snapshot,
            ownsLock: true,
            announceSubmission: false,
          );
          createdAny = createdAny || result is SubmitCreated;
          // The submitter classifies everything it can; anything that still
          // escapes must not take the rest of the queue down with it.
          // ignore: avoid_catches_without_on_clauses
        } catch (_) {
          continue;
        }
      }
    } finally {
      _processing = false;
      if (createdAny) {
        ref.read(draftSubmittedProvider.notifier).announce();
      }
      _scheduleNextRun();
    }
  }

  /// Manual retry from the outbox UI; also revives failed entries.
  Future<void> retry(String id) async {
    final store = _store;
    if (store == null) {
      return;
    }
    // Taken before reading the entry: a pass that starts in between would
    // send it, and the older copy written here would lose track of that.
    final ownsLock = !_processing;
    _processing = true;
    try {
      final entry = (await store.list()).where((d) => d.id == id).firstOrNull;
      // Never submit a draft to a connection it was not captured for.
      if (entry == null || entry.connectionId != _activeConnectionId) {
        return;
      }
      final failed = entry.state == QueuedDraftState.failed;
      if (!ownsLock && !failed) {
        // The running pass takes care of it. It leaves failed ones alone, so
        // those can be revived meanwhile.
        return;
      }
      final next = failed
          ? entry.revived()
          : entry.copyWith(clearNextAttempt: true);
      await store.update(next);
      await _refresh();
      if (ownsLock) {
        await _processOne(next, ownsLock: true);
      }
    } finally {
      if (ownsLock) {
        _processing = false;
      }
      _scheduleNextRun();
    }
  }

  /// Drops an entry and its photos. Returns true when its create request had
  /// already been sent, so the issue may exist on the server anyway.
  Future<bool> discard(String id) async {
    final store = _store;
    if (store == null) {
      return false;
    }
    final entry = (await store.list()).where((d) => d.id == id).firstOrNull;
    await store.remove(id);
    await _refresh();
    return entry?.state == QueuedDraftState.creating;
  }

  Future<SubmitResult?> _processOne(
    QueuedDraft entry, {
    bool ownsLock = false,
    // A batch announces once at the end instead of per entry, so a run that
    // lands ten drafts does not make the issue list reload ten times.
    bool announceSubmission = true,
  }) async {
    final store = _store;
    final active = ref.read(connectionManagerProvider).value?.active;
    // The active connection can change while a pass is running; a draft only
    // ever goes to the instance it was captured for.
    if (store == null ||
        active == null ||
        active.connection.id != entry.connectionId) {
      return null;
    }
    if (!ownsLock) {
      if (_processing) {
        return null;
      }
      _processing = true;
    }
    try {
      final submitter = DraftSubmitter(api: active.client, store: store);
      final result = await submitter.process(entry);
      if (result is SubmitCreated) {
        try {
          await store.remove(entry.id);
        } on FileSystemException catch (error) {
          // The draft knows its issue; the next pass removes it.
          debugPrint('Could not remove a sent draft: $error');
        }
        if (announceSubmission) {
          ref.read(draftSubmittedProvider.notifier).announce();
        }
      }
      await _refresh();
      return result;
    } finally {
      if (!ownsLock) {
        _processing = false;
      }
    }
  }

  Future<void> _refresh() async {
    final store = _store;
    if (store != null) {
      state = AsyncData(await store.list());
    }
  }

  void _scheduleNextRun() {
    _timer?.cancel();
    final activeId = _activeConnectionId;
    final now = DateTime.now().toUtc();
    final entries = state.value ?? const [];
    final due = [
      for (final entry in entries)
        if (entry.state != QueuedDraftState.failed &&
            entry.connectionId == activeId)
          entry.isDue(now) ? now : entry.nextAttemptAt!,
    ];
    if (due.isEmpty) {
      return;
    }
    due.sort();
    var wait = due.first.difference(now);
    if (wait < const Duration(seconds: 5)) {
      wait = const Duration(seconds: 5);
    }
    _timer = Timer(wait, () => unawaited(process()));
  }
}

/// A permanent server-side rejection of a submitted draft.
class QueueSubmitException implements Exception {
  const QueueSubmitException(this.failure, {required this.draftId});
  final Failure failure;

  /// The rejected entry, still in the outbox.
  final String draftId;

  @override
  String toString() => '$failure';
}
