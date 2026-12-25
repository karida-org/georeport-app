import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/features/time/time_providers.dart';

import '../helpers/fake_connection_manager.dart';
import '../helpers/scripted_adapter.dart';

void main() {
  test('sums up to today, not entries logged ahead', () async {
    final session = scriptedSession('a', [
      const ScriptedReply(200, {'time_entries': <Object>[], 'total_hours': 1}),
    ]);
    final container = ProviderContainer(
      overrides: [
        connectionManagerProvider.overrideWith(
          () => FakeConnectionManager(session.connection),
        ),
      ],
    );
    addTearDown(container.dispose);
    await container.read(connectionManagerProvider.future);
    final summary = myTimeSummaryProvider(session.connection.client);
    container.listen(summary, (_, _) {});
    await container.read(summary.future);

    final now = DateTime.now();
    final today = DateTime(
      now.year,
      now.month,
      now.day,
    ).toIso8601String().split('T').first;
    expect(session.adapter.requests, hasLength(2));
    for (final request in session.adapter.requests) {
      expect(request.uri.queryParameters['to'], today);
    }
  });
}
