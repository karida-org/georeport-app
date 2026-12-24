import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../capture/capture_defaults.dart';
import '../capture/queue/draft_store.dart';
import '../capture/schema_cache.dart';
import '../issues/issues_cache.dart';
import '../location/location_sharing_preference.dart';
import '../storage/documents.dart';
import '../time/timers_notifier.dart';
import '../time/unanswered_time_entry_store.dart';
import 'connection_meta_cache.dart';
import 'scope_drift.dart';

final connectionLocalDataProvider = Provider<ConnectionLocalData>(
  ConnectionLocalData.new,
);

/// Everything the app keeps on the device for a connection besides its
/// credentials: caches, reports waiting to be sent, timers and preferences.
/// A new kind of per-connection data has to be added to [clear].
class ConnectionLocalData {
  ConnectionLocalData(this._ref);

  final Ref _ref;

  /// Deletes all of it. One part failing does not keep the others; the first
  /// failure is thrown at the end, and calling this again is safe.
  ///
  /// [isLast] says no other connection is left, so timers from before the
  /// connection was recorded can only have been this one's.
  Future<void> clear(String connectionId, {required bool isLast}) async {
    final documents = await _ref.read(documentsDirectoryProvider.future);
    final parts = <String, Future<void> Function()>{
      'session cache': () => ConnectionMetaCache(documents).clear(connectionId),
      'issues cache': () =>
          IssuesCache(IssuesCache.fileFor(documents, connectionId)).clear(),
      'schema cache': () async =>
          (await _ref.read(schemaCacheProvider.future)).clear(connectionId),
      'outbox': () async =>
          (await _ref.read(draftStoreProvider.future)).removeFor(connectionId),
      'timers': () => _ref
          .read(timersProvider.notifier)
          .removeFor(connectionId, includeUnowned: isLast),
      'unanswered time entries': () async =>
          (await _ref.read(unansweredTimeEntryStoreProvider.future))
              .removeFor(connectionId),
      'dismissed prompts': () =>
          _ref.read(scopeDriftDismissalsProvider).clear(connectionId),
      'capture defaults': () => CaptureDefaults(connectionId).clear(),
      'location choice': () =>
          _ref.read(locationSharingPreferenceProvider).clear(connectionId),
    };
    (Object, StackTrace)? failure;
    for (final MapEntry(key: name, value: clearPart) in parts.entries) {
      try {
        await clearPart();
        // Whatever goes wrong in one part, the others still have to go.
        // ignore: avoid_catches_without_on_clauses
      } catch (error, stack) {
        debugPrint('Could not clear the $name of a removed connection: $error');
        failure ??= (error, stack);
      }
    }
    if (failure case (final error, final stack)) {
      Error.throwWithStackTrace(error, stack);
    }
  }
}
