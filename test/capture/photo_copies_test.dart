import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/capture/photo_copies.dart';

void main() {
  late Directory root;
  late Directory copies;

  setUp(() {
    root = Directory.systemTemp.createTempSync('photo_copies_test');
    copies = Directory('${root.path}/cache')..createSync();
  });

  tearDown(() => root.deleteSync(recursive: true));

  test('a copy is gone once it has been read', () async {
    final copy = File('${copies.path}/shared/a.jpg')
      ..createSync(recursive: true)
      ..writeAsBytesSync([1, 2]);

    expect(await takePhotoCopy(copy.path, copies: copies), [1, 2]);

    expect(copy.existsSync(), isFalse);
  });

  test('a file outside the cache is left alone', () async {
    final original = File('${root.path}/cache-of-someone-else.jpg')
      ..writeAsBytesSync([1, 2]);

    expect(await takePhotoCopy(original.path, copies: copies), [1, 2]);
    expect(
      await takePhotoCopy(
        '${copies.path}/../cache-of-someone-else.jpg',
        copies: copies,
      ),
      [1, 2],
    );

    expect(original.existsSync(), isTrue);
  });

  test('a missing copy is reported as such', () async {
    await expectLater(
      takePhotoCopy('${copies.path}/a.jpg', copies: copies),
      throwsA(isA<FileSystemException>()),
    );
  });
}
