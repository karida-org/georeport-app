import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../api/models/project_schema.dart';
import '../../capture/schema_cache.dart';
import '../../connections/active_client.dart';
import '../../connections/connection_gate.dart';
import '../../connections/connection_manager.dart';
import '../../storage/documents.dart';

/// Loads the schema again after it failed. What it needs from the device keeps
/// its own error, so that has to be tried again first.
void retryProjectSchema(WidgetRef ref, int projectId) {
  if (ref.read(documentsDirectoryProvider).hasError) {
    ref.invalidate(documentsDirectoryProvider);
  }
  if (ref.read(schemaCacheProvider).hasError) {
    ref.invalidate(schemaCacheProvider);
  }
  ref.invalidate(projectSchemaProvider(projectId));
}

/// The editing schema for one project, driving the create form. Successful
/// fetches refresh the on-disk cache; in a dead spot the last-known schema
/// keeps the capture form usable.
final projectSchemaProvider = FutureProvider.autoDispose
    .family<ProjectSchema, int>((ref, projectId) async {
      final client = ref.watch(activeClientProvider);
      final active = ref.watch(connectionManagerProvider).value?.active;
      final connectionId = active?.connection.id;
      final cache = await ref.watch(schemaCacheProvider.future);

      Future<ProjectSchema?> fromCache() async {
        final cached = connectionId == null
            ? null
            : await cache.read(connectionId, projectId);
        return cached == null ? null : ProjectSchema.fromJson(cached);
      }

      try {
        final json = await client.projectSchemaJson(projectId);
        final schema = ProjectSchema.fromJson(json);
        // A trackerless schema is what a captive portal's 200-with-HTML
        // answer parses to: never let it replace a known-good cache, and
        // prefer the cache over an unusable form.
        if (schema.trackers.isEmpty) {
          return await fromCache() ?? schema;
        }
        if (connectionId != null) {
          // Best effort: the form works without a copy. After a new sign-in
          // that could not be opened, the session before goes on, and may not
          // store anything.
          try {
            await ref
                .read(connectionGateProvider)
                .write(
                  connectionId,
                  signIn: active?.signIn,
                  () => cache.write(connectionId, projectId, json),
                );
          } on Exception catch (error) {
            debugPrint('Schema cache write failed (ignored): $error');
          }
        }
        return schema;
        // The fallback must also cover parse failures on an unexpected
        // response shape, which throw TypeError, not DioException.
        // ignore: avoid_catches_without_on_clauses
      } catch (_) {
        final cached = await fromCache();
        if (cached != null) {
          return cached;
        }
        rethrow;
      }
    });
