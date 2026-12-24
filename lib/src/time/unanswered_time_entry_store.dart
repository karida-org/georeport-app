import 'dart:convert';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../storage/documents.dart';
import '../storage/serial_queue.dart';
import 'unanswered_time_entry.dart';

final unansweredTimeEntryStoreProvider =
    FutureProvider<UnansweredTimeEntryStore>((ref) async {
      final documents = await ref.watch(documentsDirectoryProvider.future);
      return UnansweredTimeEntryStore(
        File('${documents.path}/unanswered-time-entries.json'),
      );
    });

/// The stored entries, for showing them. The logger refreshes it.
final unansweredTimeEntriesProvider = FutureProvider<List<UnansweredTimeEntry>>(
  (ref) async =>
      (await ref.watch(unansweredTimeEntryStoreProvider.future)).list(),
);

/// The time entries still waiting for an answer, at most one per issue and
/// account: one JSON file, written atomically (sidecar + rename) like the timers.
class UnansweredTimeEntryStore {
  UnansweredTimeEntryStore(this._file);

  final File _file;
  final _changes = SerialQueue();

  Future<List<UnansweredTimeEntry>> list() => _changes.run(_load);

  Future<UnansweredTimeEntry?> find(
    String connectionId,
    int issueId, {
    int? accountId,
  }) async => (await list())
      .where(
        (e) => e.issueId == issueId && e.belongsTo(connectionId, accountId),
      )
      .firstOrNull;

  /// Stores [entry] in the place of the one with the key [replaces], which can
  /// be of an older version that did not keep the account.
  Future<void> put(UnansweredTimeEntry entry, {String? replaces}) =>
      _changes.run(
        () async => _save([
          for (final other in await _load())
            if (other.key != replaces &&
                (other.connectionId != entry.connectionId ||
                    other.issueId != entry.issueId ||
                    other.accountId != entry.accountId))
              other,
          entry,
        ]),
      );

  /// Stores [entry] in the place of its earlier version, if that is still
  /// there.
  Future<void> update(UnansweredTimeEntry entry) => _changes.run(
    () async => _save([
      for (final other in await _load()) other.key == entry.key ? entry : other,
    ]),
  );

  /// Returns whether the entry with this [key] was still there.
  Future<bool> remove(String key) => _removeWhere((entry) => entry.key == key);

  Future<void> removeFor(String connectionId) =>
      _removeWhere((entry) => entry.connectionId == connectionId);

  Future<bool> _removeWhere(bool Function(UnansweredTimeEntry) test) =>
      _changes.run(() async {
        final entries = await _load();
        final kept = [
          for (final entry in entries)
            if (!test(entry)) entry,
        ];
        if (kept.length == entries.length) {
          return false;
        }
        await _save(kept);
        return true;
      });

  Future<List<UnansweredTimeEntry>> _load() async {
    final entries = <UnansweredTimeEntry>[];
    if (!await _file.exists()) {
      return entries;
    }
    final Object? decoded;
    try {
      decoded = jsonDecode(await _file.readAsString());
    } on FormatException {
      return entries;
    }
    for (final json in decoded is List ? decoded : const <Object>[]) {
      try {
        entries.add(UnansweredTimeEntry.fromJson(json as Map<String, dynamic>));
        // One record of an unexpected shape must not hide the others.
        // ignore: avoid_catches_without_on_clauses
      } catch (_) {
        continue;
      }
    }
    return entries;
  }

  Future<void> _save(List<UnansweredTimeEntry> entries) async {
    await _file.parent.create(recursive: true);
    final sidecar = File('${_file.path}.tmp');
    await sidecar.writeAsString(
      jsonEncode([for (final entry in entries) entry.toJson()]),
      flush: true,
    );
    await sidecar.rename(_file.path);
  }
}
