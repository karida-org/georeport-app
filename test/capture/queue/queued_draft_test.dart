import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/capture/queue/queued_draft.dart';
import 'package:georeport/src/errors/failure.dart';
import 'package:latlong2/latlong.dart';

QueuedDraft sampleDraft() => QueuedDraft(
  id: 'abc-123',
  connectionId: 'conn-1',
  createdAt: DateTime.utc(2026, 8, 12, 5, 0),
  projectId: 1,
  trackerId: 4,
  subject: 'Broken light',
  description: 'Near the gate',
  location: const LatLng(34.6864, 135.1959),
  customFieldValues: const {
    3: '1',
    5: ['Web', 'Phone'],
  },
  photos: const [
    QueuedPhoto(
      storedName: 'photo_0',
      filename: 'IMG_1.jpg',
      contentType: 'image/jpeg',
      token: 'tok-1',
    ),
    QueuedPhoto(storedName: 'photo_1', filename: 'IMG_2.jpg'),
  ],
  state: QueuedDraftState.creating,
  attempts: 2,
  tokenResets: 1,
  nextAttemptAt: DateTime.utc(2026, 8, 12, 5, 5),
  failure: const Failure(FailureKind.status, status: 503),
);

void main() {
  test('survives a JSON roundtrip', () {
    final draft = sampleDraft();
    final revived = QueuedDraft.fromJson(
      jsonDecode(jsonEncode(draft.toJson())) as Map<String, dynamic>,
    );

    expect(revived.id, draft.id);
    expect(revived.connectionId, draft.connectionId);
    expect(revived.createdAt, draft.createdAt);
    expect(revived.subject, draft.subject);
    expect(revived.location, draft.location);
    expect(revived.customFieldValues[3], '1');
    expect(revived.customFieldValues[5], ['Web', 'Phone']);
    expect(revived.photos, hasLength(2));
    expect(revived.photos.first.token, 'tok-1');
    expect(revived.photos.last.token, isNull);
    expect(revived.state, QueuedDraftState.creating);
    expect(revived.attempts, 2);
    expect(revived.tokenResets, 1);
    expect(revived.nextAttemptAt, draft.nextAttemptAt);
    expect(revived.failure?.kind, FailureKind.status);
    expect(revived.failure?.status, 503);
  });

  group('a reason that an earlier version stored as text', () {
    Failure? read(QueuedDraftState state, String text) => QueuedDraft.fromJson({
      ...sampleDraft().copyWith(state: state, clearFailure: true).toJson(),
      'last_error': text,
    }).failure;

    test('is kept for a rejected draft', () {
      final said = read(QueuedDraftState.failed, 'Subject cannot be blank');
      expect(said?.kind, FailureKind.server);
      expect(said?.text, 'Subject cannot be blank');
      const aboutField = 'Exception cannot be blank';
      final field = read(QueuedDraftState.failed, aboutField);
      expect(field?.kind, FailureKind.server);
      expect(field?.text, aboutField);
      final status = read(QueuedDraftState.failed, 'HTTP 413');
      expect(status?.kind, FailureKind.status);
      expect(status?.status, 413);
    });

    test('is not taken for the words of the server when it is technical', () {
      for (final (text, kind) in [
        (
          "PathNotFoundException: Cannot open file, path = '/a/photo_0'",
          FailureKind.notPrepared,
        ),
        ('Exception: Invalid image', FailureKind.notPrepared),
        ('Exception', FailureKind.notPrepared),
        ('PlatformException(error, , null)', FailureKind.notPrepared),
        ('Bad state: Upload returned no token', FailureKind.unusableAnswer),
        ("type 'int' is not a subtype of 'String'", FailureKind.unusableAnswer),
      ]) {
        expect(read(QueuedDraftState.failed, text)?.kind, kind);
      }
    });

    test('is left out for a waiting one, which finds it again', () {
      for (final state in [
        QueuedDraftState.pending,
        QueuedDraftState.creating,
      ]) {
        expect(read(state, 'The connection errored: lost'), isNull);
      }
    });
  });

  test('payload carries only uploaded photos and the geojson feature', () {
    final payload = sampleDraft().payload();
    final issue = payload['issue'] as Map<String, dynamic>;

    expect(issue['subject'], 'Broken light');
    expect(issue['geojson'], contains('135.1959'));
    final uploads = issue['uploads'] as List;
    expect(uploads, hasLength(1));
    expect((uploads.single as Map)['token'], 'tok-1');
  });

  test('a retry planned by a clock that ran ahead is due', () {
    final now = DateTime.utc(2026, 6);
    QueuedDraft planned(Duration ahead) => QueuedDraft(
      id: '1',
      connectionId: 'a',
      createdAt: now,
      projectId: 1,
      trackerId: 1,
      subject: 's',
      nextAttemptAt: now.add(ahead),
    );

    expect(planned(const Duration(minutes: 10)).isDue(now), isFalse);
    expect(planned(Duration.zero).isDue(now), isTrue);
    expect(planned(const Duration(days: 1)).isDue(now), isTrue);
  });

  test('reviving a rejected draft uploads its photos again', () {
    final revived = QueuedDraft(
      id: '1',
      connectionId: 'a',
      createdAt: DateTime.utc(2026),
      projectId: 1,
      trackerId: 1,
      subject: 's',
      photos: const [
        QueuedPhoto(storedName: '0', filename: 'a.jpg', token: 'old'),
      ],
      state: QueuedDraftState.failed,
      tokenResets: 1,
    ).revived();

    expect(revived.state, QueuedDraftState.pending);
    expect(revived.photos.single.token, isNull);
    expect(revived.tokenResets, 0);
  });

  test('withToken(null) clears an uploaded photo back to pending', () {
    final photo = sampleDraft().photos.first.withToken(null);
    expect(photo.token, isNull);
    expect(photo.filename, 'IMG_1.jpg');
  });
}
