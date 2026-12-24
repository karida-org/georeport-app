import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../storage/documents.dart';
import '../../storage/serial_queue.dart';
import '../issue_draft.dart';
import 'queued_draft.dart';

/// The on-disk outbox in the app documents directory.
final draftStoreProvider = FutureProvider<DraftStore>((ref) async {
  final documents = await ref.watch(documentsDirectoryProvider.future);
  return DraftStore(Directory('${documents.path}/outbox'));
});

/// Filesystem persistence for the outbox: one `<id>.json` per queued draft
/// next to a `<id>/` directory holding its photo files. Everything survives
/// app restarts; nothing is kept only in memory.
class DraftStore {
  DraftStore(this._root);

  final Directory _root;

  static final _random = Random.secure();

  static String newId() {
    final suffix = List.generate(
      8,
      (_) => _random.nextInt(16).toRadixString(16),
    ).join();
    return '${DateTime.now().toUtc().millisecondsSinceEpoch}-$suffix';
  }

  File _jsonFile(String id) => File('${_root.path}/$id.json');
  Directory _photoDir(String id) => Directory('${_root.path}/$id');

  /// All queued drafts, oldest first. Unreadable entries are skipped rather
  /// than blocking the rest of the queue.
  Future<List<QueuedDraft>> list() async {
    if (!_root.existsSync()) {
      return const [];
    }
    final drafts = <QueuedDraft>[];
    await for (final entity in _root.list()) {
      if (entity is! File || !entity.path.endsWith('.json')) {
        continue;
      }
      try {
        final decoded = jsonDecode(await entity.readAsString());
        if (decoded is Map<String, dynamic>) {
          drafts.add(QueuedDraft.fromJson(decoded));
        }
        // Catch-all on purpose: a record of an unexpected shape throws
        // TypeError from the casts, and one bad file must not hide the rest.
        // ignore: avoid_catches_without_on_clauses
      } catch (_) {
        continue;
      }
    }
    drafts.sort((a, b) => a.createdAt.compareTo(b.createdAt));
    return drafts;
  }

  /// Persists a new entry: photo bytes become files first, then the JSON
  /// record appears, so a crash in between leaves stray files but never a
  /// record pointing at missing photos.
  Future<QueuedDraft> add(QueuedDraft draft, List<DraftPhoto> photos) async {
    final photoDir = _photoDir(draft.id)..createSync(recursive: true);
    final queuedPhotos = <QueuedPhoto>[];
    for (var i = 0; i < photos.length; i++) {
      final photo = photos[i];
      final storedName = 'photo_$i';
      await File('${photoDir.path}/$storedName')
          .writeAsBytes(photo.bytes, flush: true);
      queuedPhotos.add(
        QueuedPhoto(
          storedName: storedName,
          filename: photo.filename,
          contentType: photo.contentType,
        ),
      );
    }
    final queued = draft.copyWith(photos: queuedPhotos);
    await save(queued);
    return queued;
  }

  /// Atomic: written to a sidecar and renamed into place, so a kill during
  /// the write can never truncate a record (and its upload tokens) away.
  /// The `.tmp` suffix keeps half-written files out of [list]'s json filter.
  Future<void> save(QueuedDraft draft) async {
    _root.createSync(recursive: true);
    final target = _jsonFile(draft.id);
    final temp = File('${target.path}.tmp');
    await temp.writeAsString(jsonEncode(draft.toJson()), flush: true);
    await temp.rename(target.path);
  }

  /// Like [save], but only while the entry is still in the outbox: a draft
  /// the user discarded in the meantime must not come back. Returns whether
  /// the record was written.
  ///
  /// The check and the rename run without an await in between, so no discard
  /// can slip in there.
  Future<bool> update(QueuedDraft draft) async {
    final target = _jsonFile(draft.id);
    if (!target.existsSync()) {
      return false;
    }
    final temp = File('${target.path}.tmp');
    await temp.writeAsString(jsonEncode(draft.toJson()), flush: true);
    if (!target.existsSync()) {
      if (temp.existsSync()) {
        temp.deleteSync();
      }
      return false;
    }
    temp.renameSync(target.path);
    return true;
  }

  Future<Uint8List> readPhoto(QueuedDraft draft, QueuedPhoto photo) =>
      File('${_photoDir(draft.id).path}/${photo.storedName}').readAsBytes();

  /// Cheap existence check (one stat), used by the queue to honor a
  /// discard that happened after its pass snapshot was taken.
  bool exists(String id) => _jsonFile(id).existsSync();

  Future<void> remove(String id) async {
    // Synchronous, so an [update] sees either the record or its absence.
    final json = _jsonFile(id);
    if (json.existsSync()) {
      json.deleteSync();
    }
    final photos = _photoDir(id);
    if (photos.existsSync()) {
      await photos.delete(recursive: true);
    }
  }

  /// Drops every entry of a connection, photos included.
  Future<void> removeFor(String connectionId) async {
    for (final draft in await list()) {
      if (draft.connectionId == connectionId) {
        await remove(draft.id);
      }
    }
    await _ledgerChanges.run(() async {
      final ledger = await _ledger();
      final others = [
        for (final entry in ledger)
          if (!entry.startsWith('$connectionId:')) entry,
      ];
      if (others.length < ledger.length) {
        await _writeLedger(others);
      }
    });
  }

  /// Reclaims photo directories and half-written records left behind by an
  /// interrupted [add], [save] or [remove]; photos are large, so orphans must
  /// not accumulate. Only safe while nothing is being written.
  Future<void> sweepOrphans() async {
    if (!_root.existsSync()) {
      return;
    }
    await for (final entity in _root.list()) {
      if (entity is Directory &&
          !_jsonFile(entity.path.split(Platform.pathSeparator).last)
              .existsSync()) {
        await entity.delete(recursive: true);
      } else if (entity is File && entity.path.endsWith('.tmp')) {
        await entity.delete();
      }
    }
  }

  /// Uploads and removals change the ledger at the same time.
  final _ledgerChanges = SerialQueue();

  File get _claimedFile => File('${_root.path}/claimed_issues.ledger');

  /// Issue ids this device already created or adopted. The dedup check for
  /// an interrupted create must never adopt one of these, otherwise two
  /// same-subject drafts could both resolve to the same issue and one
  /// report would silently vanish. Ids repeat between instances, so each is
  /// kept with its connection.
  ///
  /// Earlier versions wrote bare ids that do not say whose they are. They
  /// count only with [includeUnowned], for drafts of that time.
  Future<Set<int>> claimedIssues(
    String connectionId, {
    bool includeUnowned = false,
  }) async {
    final prefix = '$connectionId:';
    return {
      for (final entry in await _ledger())
        if (entry.startsWith(prefix))
          ?int.tryParse(entry.substring(prefix.length))
        else if (includeUnowned)
          ?int.tryParse(entry),
    };
  }

  Future<List<String>> _ledger() async {
    try {
      if (!_claimedFile.existsSync()) {
        return const [];
      }
      final decoded = jsonDecode(await _claimedFile.readAsString());
      return decoded is List
          ? [for (final entry in decoded) '$entry']
          : const [];
    } on Exception {
      return const [];
    }
  }

  Future<void> claimIssue(String connectionId, int issueId) =>
      _ledgerChanges.run(() async {
        _root.createSync(recursive: true);
        final claimed = await _ledger();
        final entry = '$connectionId:$issueId';
        if (claimed.contains(entry)) {
          return;
        }
        // Only recent ids matter (the dedup window is minutes); keep it
        // bounded.
        await _writeLedger(
          [...claimed, entry].reversed.take(200).toList().reversed.toList(),
        );
      });

  Future<void> _writeLedger(List<String> entries) async {
    final temp = File('${_claimedFile.path}.tmp');
    await temp.writeAsString(jsonEncode(entries), flush: true);
    await temp.rename(_claimedFile.path);
  }
}
