import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/issues/missing_issues.dart';

void main() {
  final start = DateTime(2026, 12, 24, 9);
  late MissingIssues missing;

  setUp(() => missing = MissingIssues());

  bool check(Set<int> visible, List<int> held, Duration after) =>
      missing.needReload(visible: visible, held: held, now: start.add(after));

  test('nothing is missing while the ids agree', () {
    expect(check({1, 2}, [1, 2], Duration.zero), isFalse);
    expect(check({1, 2}, [1, 2], const Duration(hours: 1)), isFalse);
  });

  test('a new issue gets time to arrive through the feed', () {
    expect(check({1, 2}, [1], Duration.zero), isFalse);
    expect(check({1, 2}, [1, 2], const Duration(minutes: 1)), isFalse);
    // The next new one starts its own wait.
    expect(check({1, 2, 3}, [1, 2], const Duration(minutes: 2)), isFalse);
  });

  test('an issue that stays missing asks for a reload', () {
    check({1, 2}, [1], Duration.zero);

    expect(check({1, 2}, [1], const Duration(minutes: 1)), isTrue);
  });

  test('what a reload did not bring is not asked for again', () {
    check({1, 2}, [1], Duration.zero);
    check({1, 2}, [1], const Duration(minutes: 1));
    missing.reloaded(held: [1]);

    expect(check({1, 2}, [1], const Duration(minutes: 2)), isFalse);
    expect(check({1, 2}, [1], const Duration(minutes: 9)), isFalse);
  });
}
