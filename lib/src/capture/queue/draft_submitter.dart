import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../api/issue_submit_api.dart';
import '../image_shrink.dart';
import 'draft_store.dart';
import 'queued_draft.dart';

/// Outcome of one submission attempt.
sealed class SubmitResult {
  const SubmitResult();
}

/// The issue exists on the server; the entry can leave the queue.
class SubmitCreated extends SubmitResult {
  const SubmitCreated(this.issueId);
  final int issueId;
}

/// A transient failure; [draft] holds the persisted retry bookkeeping.
class SubmitRetryLater extends SubmitResult {
  const SubmitRetryLater(this.draft);
  final QueuedDraft draft;
}

/// The server rejected the draft permanently; only the user can resolve it.
class SubmitFailed extends SubmitResult {
  const SubmitFailed(this.draft);
  final QueuedDraft draft;
}

/// The user discarded the draft while it was being worked on, before the
/// create request left the device. Nothing was created.
class SubmitDiscarded extends SubmitResult {
  const SubmitDiscarded();
}

/// Clock-skew allowance when asking the server whether an interrupted
/// create actually went through: the dedup window starts this much before
/// the request was sent. Kept small so an identical subject submitted
/// legitimately minutes earlier is not mistaken for this entry.
const _dedupSkew = Duration(minutes: 2);

/// Whether [error] proves that the request never left the device.
///
/// The type alone does not: dio also reports `connectionError` when the
/// server closes the connection before answering, and by then the request
/// has been sent and may well have been carried out. Only a failure to open
/// the socket is proof.
bool neverReachedServer(DioException error) =>
    error.type == DioExceptionType.connectionTimeout ||
    (error.type == DioExceptionType.connectionError &&
        error.error is SocketException);

/// Drives one queued draft toward a created issue. Stateless itself: every
/// transition is persisted through the store before the next side effect,
/// so the app can die at any point and resume where it left off.
///
/// At-most-once creation: the entry is marked [QueuedDraftState.creating]
/// and flushed to disk BEFORE the create request leaves the device. A retry
/// of an entry found in that state first asks the server whether a matching
/// issue (same author, project, subject, created since it was first sent)
/// already exists, and adopts it instead of creating a duplicate.
///
/// Every write goes through [DraftStore.update], so a draft discarded while
/// it is being submitted stays discarded.
class DraftSubmitter {
  DraftSubmitter({
    required this._api,
    required this._store,
    this._shrink = shrinkForUpload,
  });

  final IssueSubmitApi _api;
  final DraftStore _store;
  final ImageShrinker _shrink;

  Future<SubmitResult> process(QueuedDraft draft) async {
    // The server already named the issue; only the cleanup was interrupted.
    if (draft.createdIssueId case final int issueId) {
      return _created(draft, issueId);
    }
    var current = draft;
    final int issueId;
    // Only tokens from an earlier attempt can have gone stale by now.
    final hasOldTokens = draft.photos.any((photo) => photo.token != null);
    try {
      if (current.state == QueuedDraftState.creating) {
        // The dedup probe uses stock /issues.json, OUTSIDE this contract, so
        // a narrow OAuth scope or role can refuse it. A failed probe says
        // nothing about whether the issue exists, so it must not be
        // classified like a failed create: retry later and ask again.
        final int? existing;
        try {
          existing = await _findExisting(current);
          // ignore: avoid_catches_without_on_clauses
        } catch (error) {
          return await _retryLater(current, error);
        }
        if (existing != null) {
          return await _created(current, existing);
        }
        // Provably not created; safe to continue as a normal attempt.
      }
      for (var i = 0; i < current.photos.length; i++) {
        final photo = current.photos[i];
        if (photo.token != null) {
          continue;
        }
        if (!_store.exists(current.id)) {
          return const SubmitDiscarded();
        }
        final bytes = await _store.readPhoto(current, photo);
        final shrunk = await _shrink(bytes, photo.contentType);
        final token = await _api.uploadFile(shrunk, photo.filename);
        final photos = [...current.photos];
        photos[i] = photo.withToken(token);
        current = current.copyWith(photos: photos);
        await _store.update(current);
      }
      final payload = current.payload();
      final DateTime sentAt;
      try {
        // The time of an earlier attempt counts only while its outcome is
        // open. One that never left the device would widen the search to
        // issues that have nothing to do with this draft.
        sentAt = switch (current) {
          QueuedDraft(
            state: QueuedDraftState.creating,
            sentAt: final DateTime earlier,
          ) =>
            earlier,
          _ => await _api.serverTime(),
        };
        // Whatever this says about the server, it is not about the draft.
        // ignore: avoid_catches_without_on_clauses
      } catch (error) {
        return await _retryLater(
          current.copyWith(state: QueuedDraftState.pending),
          error,
        );
      }
      current = current.copyWith(
        state: QueuedDraftState.creating,
        sentAt: sentAt,
      );
      if (!await _store.update(current)) {
        return const SubmitDiscarded();
      }
      try {
        issueId = await _api.createIssue(payload);
      } on DioException {
        rethrow;
        // Anything else means the server answered with something unreadable.
        // The issue may exist, so the next pass has to ask before creating.
        // ignore: avoid_catches_without_on_clauses
      } catch (error) {
        return await _retryLater(current, error);
      }
    } on DioException catch (error) {
      return _classify(current, error, hasOldTokens: hasOldTokens);
      // A non-network failure (missing photo file, undecodable image,
      // malformed server payload) cannot heal through retries; leaving it
      // due would poison the queue and stall every later entry.
      // ignore: avoid_catches_without_on_clauses
    } catch (error) {
      if (!_store.exists(current.id)) {
        // The photos vanished because the user discarded the draft.
        return const SubmitDiscarded();
      }
      return _failWith(current, '$error');
    }
    return _created(current, issueId);
  }

  /// Records the result on the draft first, then in the ledger. In the other
  /// order, a crash in between would leave a draft whose own issue looks
  /// like somebody else's, and the next pass would create it again.
  ///
  /// The issue exists, so a failure to write that down is no failure of the
  /// draft: treating it as one would send the report a second time.
  Future<SubmitCreated> _created(QueuedDraft draft, int issueId) async {
    try {
      if (draft.createdIssueId != issueId) {
        await _store.update(draft.copyWith(createdIssueId: issueId));
      }
      await _store.claimIssue(draft.connectionId, issueId);
    } on Exception catch (error) {
      debugPrint('Could not record a created issue: $error');
    }
    return SubmitCreated(issueId);
  }

  Future<int?> _findExisting(QueuedDraft draft) async {
    // Entries of earlier versions only know the device's time.
    final since =
        draft.sentAt ??
        draft.createdAt.add(
          (await _api.serverTime()).difference(DateTime.now()),
        );
    final candidates = await _api.myIssuesCreatedSince(
      projectId: draft.projectId,
      since: since.subtract(_dedupSkew),
    );
    // Ids this device already created or adopted are spoken for; without
    // this, two same-subject drafts could both resolve to one issue.
    final claimed = await _store.claimedIssues(
      draft.connectionId,
      includeUnowned: draft.sentAt == null,
    );
    for (final candidate in candidates) {
      if (candidate.subject == draft.subject &&
          !claimed.contains(candidate.id)) {
        return candidate.id;
      }
    }
    return null;
  }

  Future<SubmitResult> _classify(
    QueuedDraft draft,
    DioException error, {
    required bool hasOldTokens,
  }) async {
    // The create (if we got that far) did not happen: back to pending, no
    // dedup check needed.
    if (neverReachedServer(error)) {
      return _retryLater(
        draft.copyWith(state: QueuedDraftState.pending),
        error,
      );
    }
    final status = error.response?.statusCode;
    if (status == 422) {
      // A 422 on a payload that carries upload tokens from an earlier
      // attempt may just mean the tokens went stale (Redmine purges
      // unattached uploads). Validation messages are localized, so the
      // condition is detected structurally: reset the tokens and retry once
      // with fresh uploads. Tokens uploaded moments ago cannot be stale, so
      // then a 422 is a real rejection and the user should hear it now.
      if (hasOldTokens && draft.tokenResets == 0) {
        return _retryLater(
          draft.copyWith(
            photos: [for (final photo in draft.photos) photo.withToken(null)],
            tokenResets: 1,
            state: QueuedDraftState.pending,
          ),
          error,
        );
      }
      return _fail(draft, error);
    }
    // Other non-retryable client errors: permission lost (403), project
    // gone (404), malformed request (400), photo over the server's limit
    // (413). Retrying cannot fix these; the user has to act.
    if (const {400, 403, 404, 410, 413}.contains(status)) {
      return _fail(draft, error);
    }
    // Everything else (timeouts after sending, 5xx, lost responses, auth
    // hiccups) leaves the outcome unknown; the state on disk decides
    // whether the next round runs the dedup check first.
    return _retryLater(draft, error);
  }

  Future<SubmitResult> _fail(QueuedDraft draft, DioException error) {
    final errors = _validationErrors(error);
    return _failWith(
      draft,
      errors.isEmpty ? 'HTTP ${error.response?.statusCode}' : errors.join('; '),
    );
  }

  Future<SubmitResult> _failWith(QueuedDraft draft, String message) async {
    final failed = draft.copyWith(
      state: QueuedDraftState.failed,
      lastError: message,
    );
    return await _store.update(failed)
        ? SubmitFailed(failed)
        : const SubmitDiscarded();
  }

  Future<SubmitResult> _retryLater(QueuedDraft draft, Object error) async {
    final attempts = draft.attempts + 1;
    final updated = draft.copyWith(
      attempts: attempts,
      nextAttemptAt: DateTime.now().toUtc().add(retryDelay(attempts)),
      lastError: _reason(error),
    );
    return await _store.update(updated)
        ? SubmitRetryLater(updated)
        : const SubmitDiscarded();
  }

  static String _reason(Object error) => switch (error) {
    // Refused, and the sign-in could not be renewed for this reason.
    DioException(error: final DioException cause) => _reason(cause),
    DioException() => error.message ?? error.type.name,
    _ => '$error',
  };

  static List<String> _validationErrors(DioException error) {
    final data = error.response?.data;
    final errors = data is Map<String, dynamic> ? data['errors'] : null;
    return errors is List ? errors.whereType<String>().toList() : const [];
  }
}

/// Exponential backoff: 30s, 1m, 2m, ... capped at
/// [QueuedDraft.maxRetryDelay].
Duration retryDelay(int attempts) {
  final seconds = 30 * (1 << (attempts - 1).clamp(0, 5));
  return Duration(
    seconds: seconds.clamp(30, QueuedDraft.maxRetryDelay.inSeconds),
  );
}
