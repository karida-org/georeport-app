import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../connections/active_client.dart';

/// Last-used capture defaults of one connection, kept across restarts so the
/// next capture starts where the previous one left off: the last project,
/// and the last tracker per project. Per connection, because the same number
/// is another project on another instance.
class CaptureDefaults {
  CaptureDefaults(String connectionId, [SharedPreferencesAsync? prefs])
    : _prefix = 'capture.$connectionId.',
      _prefs = prefs ?? SharedPreferencesAsync();

  final String _prefix;
  final SharedPreferencesAsync _prefs;

  String get _projectKey => '${_prefix}lastProject';
  String _trackerKey(int projectId) => '${_prefix}lastTracker.$projectId';

  Future<int?> lastProject() => _prefs.getInt(_projectKey);

  Future<int?> lastTracker(int projectId) =>
      _prefs.getInt(_trackerKey(projectId));

  Future<void> remember({
    required int projectId,
    required int trackerId,
  }) async {
    await _prefs.setInt(_projectKey, projectId);
    await _prefs.setInt(_trackerKey(projectId), trackerId);
  }

  /// Forgets everything remembered: the last project and every per-project
  /// tracker. The next capture starts from a clean slate.
  Future<void> clear() async {
    for (final key in await _prefs.getKeys()) {
      // Earlier versions kept one set for all connections; nothing reads it.
      if (key.startsWith(_prefix) || key.startsWith('capture.last')) {
        await _prefs.remove(key);
      }
    }
  }
}

final captureDefaultsProvider = Provider<CaptureDefaults>(
  (ref) => CaptureDefaults(ref.watch(activeConnectionIdProvider) ?? ''),
);

final lastProjectProvider = FutureProvider<int?>(
  (ref) => ref.watch(captureDefaultsProvider).lastProject(),
);

final lastTrackerProvider = FutureProvider.family<int?, int>(
  (ref, projectId) => ref.watch(captureDefaultsProvider).lastTracker(projectId),
);
