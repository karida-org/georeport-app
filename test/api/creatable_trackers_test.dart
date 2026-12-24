import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/api/models/project_schema.dart';

void main() {
  ProjectSchema parse([Map<String, Object?> more = const {}]) =>
      ProjectSchema.fromJson({
        'trackers': [
          {'id': 1, 'name': 'Order'},
          {'id': 2, 'name': 'Problem'},
          {'id': 3, 'name': 'Request'},
        ],
        ...more,
      });

  Iterable<int> offered(ProjectSchema schema) =>
      schema.trackersForNewIssue.map((tracker) => tracker.id);

  test('an older server offers every tracker', () {
    expect(offered(parse()), [1, 2, 3]);
    expect(parse().trackerForNewIssue([null, 3]), 3);
    expect(parse().trackerForNewIssue([null, null]), 1);
  });

  test('a new issue takes one of the trackers the user may use', () {
    final schema = parse({
      'creatable_trackers': [
        {'id': 2, 'name': 'Problem'},
        {'id': 3, 'name': 'Request'},
      ],
    });

    expect(offered(schema), [2, 3]);
    expect(schema.trackers, hasLength(3), reason: 'the names stay known');
    expect(schema.trackerForNewIssue([3, 2]), 3);
    expect(schema.trackerForNewIssue([1, 3]), 3, reason: '1 is not allowed');
    expect(schema.trackerForNewIssue([1, 1]), 2);
  });

  test('an empty list means that no issue can be created', () {
    final schema = parse({'creatable_trackers': <Object>[]});

    expect(offered(schema), isEmpty);
    expect(schema.trackerForNewIssue([1]), isNull);
  });

  test('a list of an unexpected shape counts as none', () {
    expect(offered(parse({'creatable_trackers': 'all'})), [1, 2, 3]);
  });
}
