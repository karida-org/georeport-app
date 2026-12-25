import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/api/client_auth.dart';
import 'package:georeport/src/capture/issue_draft.dart';
import 'package:georeport/src/capture/queue/draft_store.dart';
import 'package:georeport/src/capture/queue/draft_submitter.dart';
import 'package:georeport/src/capture/queue/queued_draft.dart';
import 'package:georeport/src/errors/failure.dart';

import '../helpers/fake_submit_api.dart';

void main() {
  late Directory root;
  late DraftStore store;
  late FakeSubmitApi api;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('outbox_test');
    store = DraftStore(root);
    api = FakeSubmitApi();
  });

  tearDown(() async {
    if (root.existsSync()) {
      await root.delete(recursive: true);
    }
  });

  /// A submitter whose image shrinking is a no-op, so the tests are about the
  /// state machine rather than image codecs.
  DraftSubmitter submitter() =>
      DraftSubmitter(api: api, store: store, shrink: (bytes, _) async => bytes);

  Future<QueuedDraft> queue({
    String subject = 'Pothole on Main Street',
    List<DraftPhoto> photos = const [],
    DateTime? createdAt,
  }) {
    return store.add(
      QueuedDraft(
        id: DraftStore.newId(),
        connectionId: 'conn-1',
        createdAt: createdAt ?? DateTime.now().toUtc(),
        projectId: 4,
        trackerId: 2,
        subject: subject,
      ),
      photos,
    );
  }

  DraftPhoto photo(String name) => DraftPhoto(
    filename: name,
    bytes: Uint8List.fromList([0xFF, 0xD8, 0xFF]),
    contentType: 'image/jpeg',
  );

  group('a clean run', () {
    test('uploads each photo, creates the issue, claims the id', () async {
      final draft = await queue(photos: [photo('a.jpg'), photo('b.jpg')]);

      final result = await submitter().process(draft);

      expect(result, isA<SubmitCreated>());
      expect((result as SubmitCreated).issueId, 100);
      expect(api.uploadedFilenames, ['a.jpg', 'b.jpg']);
      expect(api.creates, 1);
      expect(
        await store.claimedIssues('conn-1'),
        contains(100),
        reason: 'a claimed id must not be adopted by another draft later',
      );
    });

    test('does not re-upload a photo that already has a token', () async {
      // A run interrupted after some uploads must not pay for them twice, on
      // a connection that was poor enough to interrupt it in the first place.
      final draft = await queue(photos: [photo('a.jpg'), photo('b.jpg')]);
      final withOneToken = draft.copyWith(
        photos: [draft.photos.first.withToken('already'), draft.photos.last],
      );
      await store.save(withOneToken);

      await submitter().process(withOneToken);

      expect(api.uploadedFilenames, ['b.jpg']);
    });
  });

  group('exactly-once creation', () {
    test('adopts an issue the interrupted attempt already created', () async {
      // The entry died between "create sent" and "response received". The
      // issue exists; creating a second one would be a duplicate report.
      final draft = await queue();
      final interrupted = draft.copyWith(state: QueuedDraftState.creating);
      await store.save(interrupted);
      api.existing = [(id: 77, subject: 'Pothole on Main Street')];

      final result = await submitter().process(interrupted);

      expect(result, isA<SubmitCreated>());
      expect((result as SubmitCreated).issueId, 77);
      expect(api.creates, 0, reason: 'must not create a duplicate');
      expect(await store.claimedIssues('conn-1'), contains(77));
    });

    test('ignores an issue this device already claimed', () async {
      // Two drafts with the same subject: the first one\'s issue is spoken
      // for, so the second must create its own rather than adopt it.
      final first = await queue();
      await submitter().process(first);
      expect(await store.claimedIssues('conn-1'), contains(100));

      final second = await queue();
      final interrupted = second.copyWith(state: QueuedDraftState.creating);
      await store.save(interrupted);
      api
        ..existing = [(id: 100, subject: 'Pothole on Main Street')]
        ..issueId = 101;

      final result = await submitter().process(interrupted);

      expect((result as SubmitCreated).issueId, 101);
      expect(api.creates, 2, reason: 'the claimed id was not available');
    });

    test('creates when the probe finds nothing matching', () async {
      final draft = await queue();
      final interrupted = draft.copyWith(state: QueuedDraftState.creating);
      await store.save(interrupted);
      api.existing = [(id: 55, subject: 'A different issue')];

      final result = await submitter().process(interrupted);

      expect((result as SubmitCreated).issueId, 100);
      expect(api.creates, 1);
    });

    test('retries rather than creating when the probe is refused', () async {
      // The probe uses stock /issues.json, outside the contract, so a narrow
      // OAuth scope or role can refuse it. A refused probe says nothing about
      // whether the issue exists: creating now risks a duplicate.
      final draft = await queue();
      final interrupted = draft.copyWith(state: QueuedDraftState.creating);
      await store.save(interrupted);
      api.lookupError = dioError(status: 403);

      final result = await submitter().process(interrupted);

      expect(result, isA<SubmitRetryLater>());
      expect(api.creates, 0);
      expect(
        (result as SubmitRetryLater).draft.state,
        QueuedDraftState.creating,
        reason: 'still unresolved, so the next round must probe again',
      );
    });
  });

  group('classifying a failure', () {
    test('a connection error goes back to pending, provably unsent', () async {
      final draft = await queue();
      api.createError = dioError(
        type: DioExceptionType.connectionError,
        cause: const SocketException('Connection refused'),
      );

      final result = await submitter().process(draft);

      expect(result, isA<SubmitRetryLater>());
      final retried = (result as SubmitRetryLater).draft;
      expect(
        retried.state,
        QueuedDraftState.pending,
        reason: 'the request never reached the server, so no dedup is needed',
      );
      expect(retried.attempts, 1);
      expect(retried.nextAttemptAt, isNotNull);
    });

    test('a connection closed before the answer leaves the outcome open, '
        'so the next pass adopts the issue', () async {
      // dio files this under connectionError as well, but by then the server
      // has received the whole request.
      final draft = await queue();
      api.createError = dioError(
        type: DioExceptionType.connectionError,
        cause: const HttpException(
          'Connection closed before full header was received',
        ),
      );

      final result = await submitter().process(draft);
      final retried = (result as SubmitRetryLater).draft;
      expect(retried.state, QueuedDraftState.creating);

      api
        ..createError = null
        ..existing = [(id: 42, subject: draft.subject)];
      final second = await submitter().process(retried);

      expect((second as SubmitCreated).issueId, 42);
      expect(api.creates, 1);
    });

    test('an unreadable answer to the create is not a rejection', () async {
      final draft = await queue();
      api.createError = const FormatException('no id');

      final result = await submitter().process(draft);

      expect(
        (result as SubmitRetryLater).draft.state,
        QueuedDraftState.creating,
      );
    });

    test('an unreadable answer to the probe never leads to a create', () async {
      final draft = await queue();
      final interrupted = draft.copyWith(state: QueuedDraftState.creating);
      await store.save(interrupted);
      api.lookupError = const FormatException('not a list');

      expect(await submitter().process(interrupted), isA<SubmitRetryLater>());
      expect(api.creates, 0);
    });

    test('says what a waiting report waits for', () async {
      final options = RequestOptions(path: '/issues.json');
      for (final (error, kind) in [
        (
          DioException.connectionError(
            requestOptions: options,
            reason: 'lost',
            error: const SocketException('lost'),
          ),
          FailureKind.connection,
        ),
        (
          DioException.receiveTimeout(
            timeout: const Duration(seconds: 30),
            requestOptions: options,
          ),
          FailureKind.timeout,
        ),
        (dioError(status: 503), FailureKind.status),
        (Exception('no id'), FailureKind.unusableAnswer),
      ]) {
        api = FakeSubmitApi(createError: error);
        final result = await submitter().process(await queue());

        expect((result as SubmitRetryLater).draft.failure?.kind, kind);
      }
    });

    test('a 500 stays in creating, since the outcome is unknown', () async {
      // The server may have created the issue before failing to answer. The
      // state on disk is what makes the next round probe first.
      final draft = await queue();
      api.createError = dioError(status: 500);

      final result = await submitter().process(draft);

      expect(
        (result as SubmitRetryLater).draft.state,
        QueuedDraftState.creating,
      );
    });

    test('a 401 keeps the reason why the sign-in was not renewed', () async {
      final refused = dioError(status: 401);
      final draft = await queue();
      api.createError = refused.copyWith(
        error: DioException(
          requestOptions: refused.requestOptions,
          error: const SignInExpiredException(),
          message: '${const SignInExpiredException()}',
        ),
      );

      final result = await submitter().process(draft);

      expect(
        (result as SubmitRetryLater).draft.failure?.kind,
        FailureKind.signInAgain,
      );
    });

    test('403, 404, 400 and 410 fail rather than retrying forever', () async {
      for (final status in [400, 403, 404, 410, 413]) {
        api = FakeSubmitApi(createError: dioError(status: status));
        final draft = await queue(subject: 'Subject $status');

        final result = await submitter().process(draft);

        expect(
          result,
          isA<SubmitFailed>(),
          reason: 'retrying cannot fix a $status; the user has to act',
        );
        final failure = (result as SubmitFailed).draft.failure;
        expect(failure?.kind, FailureKind.status);
        expect(failure?.status, status);
      }
    });

    test('a 422 surfaces the server validation messages', () async {
      final draft = await queue();
      api.createError = dioError(
        status: 422,
        data: {
          'errors': ['Subject cannot be blank', 'Tracker is invalid'],
        },
      );

      final result = await submitter().process(draft);

      expect(
        (result as SubmitFailed).draft.failure?.text,
        'Subject cannot be blank\nTracker is invalid',
      );
    });
  });

  group('interruptions after the issue exists', () {
    test('a draft that knows its issue is never created again', () async {
      // The app died after the id was recorded and claimed, but before the
      // draft left the outbox. Its own issue is in the ledger by now.
      final draft = await queue();
      final done = draft.copyWith(
        state: QueuedDraftState.creating,
        createdIssueId: 77,
      );
      await store.save(done);
      await store.claimIssue('conn-1', 77);
      api.existing = [(id: 77, subject: draft.subject)];

      final result = await submitter().process((await store.list()).single);

      expect((result as SubmitCreated).issueId, 77);
      expect(api.creates, 0);
      expect(api.lookupCalls, 0);
    });

    test('the id is on the record before the queue removes it', () async {
      final draft = await queue();

      await submitter().process(draft);

      expect((await store.list()).single.createdIssueId, 100);
    });
  });

  group('the time the create request went out', () {
    test('is kept in server time and used for the check', () async {
      // The phone is ten minutes fast, and corrected before the check.
      api
        ..clockOffset = const Duration(minutes: -10)
        ..createError = dioError(type: DioExceptionType.receiveTimeout);
      final draft = await queue(
        createdAt: DateTime.now().toUtc().add(const Duration(minutes: 10)),
      );
      await submitter().process(draft);
      final sent = (await store.list()).single;
      expect(sent.state, QueuedDraftState.creating);

      api
        ..clockOffset = Duration.zero
        ..existing = [(id: 77, subject: draft.subject)];
      final result = await submitter().process(sent);

      expect((result as SubmitCreated).issueId, 77);
      expect(api.lookupSince!.isBefore(sent.sentAt!), isTrue);
      expect(sent.sentAt!.isBefore(DateTime.now().toUtc()), isTrue);
    });

    test('starts anew when the first request never went out', () async {
      api.createError = dioError(
        type: DioExceptionType.connectionError,
        cause: const SocketException('offline'),
      );
      await submitter().process(await queue());
      final waiting = (await store.list()).single;
      expect(waiting.state, QueuedDraftState.pending);

      api
        ..clockOffset = const Duration(hours: 3)
        ..createError = dioError(type: DioExceptionType.receiveTimeout);
      await submitter().process(waiting);

      final sent = (await store.list()).single.sentAt!;
      expect(sent.difference(waiting.sentAt!).inHours, greaterThanOrEqualTo(2));
    });

    test('has to be known before anything is created', () async {
      api.timeError = dioError(type: DioExceptionType.receiveTimeout);

      final result = await submitter().process(await queue());

      expect(result, isA<SubmitRetryLater>());
      expect((await store.list()).single.state, QueuedDraftState.pending);
      expect(api.creates, 0);
    });
  });

  test('a storage error after the create is no failure of the draft', () async {
    final draft = await queue();
    // A directory in the place of the ledger makes writing it fail.
    Directory('${root.path}/claimed_issues.ledger').createSync();

    final result = await submitter().process(draft);

    expect((result as SubmitCreated).issueId, 100);
    expect((await store.list()).single.createdIssueId, 100);
  });

  test('an issue claimed on another instance does not count', () async {
    await store.claimIssue('conn-2', 77);
    final interrupted = (await queue()).copyWith(
      state: QueuedDraftState.creating,
    );
    await store.save(interrupted);
    api.existing = [(id: 77, subject: interrupted.subject)];

    final result = await submitter().process(interrupted);

    expect((result as SubmitCreated).issueId, 77);
    expect(api.creates, 0);
  });

  group('a draft discarded while it is being submitted', () {
    test('is not created and does not come back', () async {
      final draft = await queue(photos: [photo('a.jpg'), photo('b.jpg')]);
      final discarding = DraftSubmitter(
        api: api,
        store: store,
        shrink: (bytes, _) async {
          await store.remove(draft.id);
          return bytes;
        },
      );

      expect(await discarding.process(draft), isA<SubmitDiscarded>());
      expect(api.creates, 0);
      expect(await store.list(), isEmpty);
    });

    test('stays discarded when the create fails afterwards', () async {
      final draft = await queue();
      final slow = _DiscardingApi(() => store.remove(draft.id));

      final result = await DraftSubmitter(
        api: slow,
        store: store,
      ).process(draft);

      expect(result, isA<SubmitDiscarded>());
      expect(await store.list(), isEmpty);
    });
  });

  group('stale upload tokens', () {
    test('a 422 with tokens resets them and retries once', () async {
      // Redmine purges unattached uploads, so a 422 on a payload carrying
      // tokens may just mean they expired. Validation messages are localized,
      // so the condition is detected structurally rather than by text.
      final draft = await queue(photos: [photo('a.jpg')]);
      final uploadedEarlier = draft.copyWith(
        photos: [draft.photos.single.withToken('old')],
      );
      await store.save(uploadedEarlier);
      api.createError = dioError(status: 422);

      final result = await submitter().process(uploadedEarlier);

      expect(result, isA<SubmitRetryLater>());
      final reset = (result as SubmitRetryLater).draft;
      expect(reset.photos.single.token, isNull, reason: 'upload again');
      expect(reset.tokenResets, 1);
      expect(reset.state, QueuedDraftState.pending);
    });

    test('a 422 right after uploading is a real rejection', () async {
      final draft = await queue(photos: [photo('a.jpg')]);
      api.createError = dioError(
        status: 422,
        data: {
          'errors': ['Inspector cannot be blank'],
        },
      );

      final result = await submitter().process(draft);

      expect(
        (result as SubmitFailed).draft.failure?.text,
        'Inspector cannot be blank',
      );
      expect(api.uploads, 1);
    });

    test('a second 422 is a real rejection', () async {
      final draft = await queue(photos: [photo('a.jpg')]);
      final alreadyReset = draft.copyWith(tokenResets: 1);
      await store.save(alreadyReset);
      api.createError = dioError(status: 422);

      final result = await submitter().process(alreadyReset);

      expect(result, isA<SubmitFailed>());
    });

    test('a 422 with no photos fails immediately', () async {
      final draft = await queue();
      api.createError = dioError(status: 422);

      expect(await submitter().process(draft), isA<SubmitFailed>());
    });
  });

  group('failures that cannot heal', () {
    test('a non-network error fails instead of poisoning the queue', () async {
      // A missing photo file or an undecodable image will never succeed.
      // Leaving it due would stall every entry queued behind it.
      final draft = await queue(photos: [photo('a.jpg')]);
      final missing = DraftSubmitter(
        api: api,
        store: store,
        shrink: (bytes, _) async => throw const FormatException('not an image'),
      );

      final result = await missing.process(draft);

      expect(result, isA<SubmitFailed>());
      expect(
        (result as SubmitFailed).draft.failure?.kind,
        FailureKind.notPrepared,
      );
    });

    test(
      'an upload without a token is an answer that cannot be used',
      () async {
        final draft = await queue(photos: [photo('a.jpg')]);
        final submitter = DraftSubmitter(
          api: _NoToken(),
          store: store,
          shrink: (bytes, _) async => bytes,
        );

        final result = await submitter.process(draft);

        expect(
          (result as SubmitFailed).draft.failure?.kind,
          FailureKind.unusableAnswer,
        );
      },
    );
  });

  group('retryDelay', () {
    test('doubles from 30s and caps at 15 minutes on the sixth attempt', () {
      // Written out rather than computed, so a change to the curve has to be
      // stated here rather than following whatever the code now does.
      expect(retryDelay(1), const Duration(seconds: 30));
      expect(retryDelay(2), const Duration(minutes: 1));
      expect(retryDelay(3), const Duration(minutes: 2));
      expect(retryDelay(4), const Duration(minutes: 4));
      expect(retryDelay(5), const Duration(minutes: 8));
      expect(
        retryDelay(6),
        const Duration(minutes: 15),
        reason: 'the sixth would be 16 minutes; the cap takes effect here',
      );
      expect(
        retryDelay(20),
        const Duration(minutes: 15),
        reason: 'a device offline all day must not back off past 15 minutes',
      );
    });

    test('never returns less than the first delay', () {
      // attempts is 1-based; a 0 would otherwise shift the whole curve.
      expect(retryDelay(0), const Duration(seconds: 30));
    });
  });
}

/// Discards the draft while its create request is on the way, then loses the
/// response.
class _DiscardingApi extends FakeSubmitApi {
  _DiscardingApi(this.discard);

  final Future<void> Function() discard;

  @override
  Future<int> createIssue(Map<String, dynamic> payload) async {
    await discard();
    throw dioError(type: DioExceptionType.receiveTimeout);
  }
}

class _NoToken extends FakeSubmitApi {
  @override
  Future<String> uploadFile(List<int> bytes, String filename) =>
      throw StateError('Upload returned no token');
}
