import 'dart:io';

import 'package:georeport/src/time/unanswered_time_entry.dart';
import 'package:georeport/src/time/unanswered_time_entry_store.dart';

/// For widget tests, where real files do not get their turn.
class InMemoryUnansweredStore extends UnansweredTimeEntryStore {
  InMemoryUnansweredStore() : super(File(''));

  final entries = <UnansweredTimeEntry>[];

  @override
  Future<List<UnansweredTimeEntry>> list() async => List.of(entries);

  @override
  Future<void> put(UnansweredTimeEntry entry, {String? replaces}) async =>
      entries
        ..removeWhere(
          (e) =>
              e.key == replaces ||
              (e.connectionId == entry.connectionId &&
                  e.issueId == entry.issueId &&
                  e.accountId == entry.accountId),
        )
        ..add(entry);

  @override
  Future<void> update(UnansweredTimeEntry entry) async {
    final at = entries.indexWhere((other) => other.key == entry.key);
    if (at >= 0) {
      entries[at] = entry;
    }
  }

  @override
  Future<bool> remove(String key) async {
    final before = entries.length;
    entries.removeWhere((entry) => entry.key == key);
    return entries.length < before;
  }
}
