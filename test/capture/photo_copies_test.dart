import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/capture/photo_copies.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  late Directory cache;

  setUp(() {
    // Not below the system's temporary folder, like the cache on Android.
    root = Directory('build/photo_copies_test')..createSync(recursive: true);
    cache = Directory('${root.path}/cache')..createSync();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (_) async => cache.path,
        );
  });

  tearDown(() => root.deleteSync(recursive: true));

  test('a copy in the cache is gone once it has been read', () async {
    final copy = File('${cache.path}/shared/a.jpg')
      ..createSync(recursive: true)
      ..writeAsBytesSync([1, 2]);

    expect(await takePhotoCopy(copy.path), [1, 2]);

    expect(copy.existsSync(), isFalse);
  });

  test('so is one in the system temporary folder', () async {
    final temp = Directory.systemTemp.createTempSync('photo_copies_test');
    addTearDown(() => temp.deleteSync(recursive: true));
    final copy = File('${temp.path}/a.jpg')..writeAsBytesSync([1, 2]);

    expect(await takePhotoCopy(copy.path), [1, 2]);

    expect(copy.existsSync(), isFalse);
  });

  test('a file outside the cache is left alone', () async {
    final original = File('${root.path}/cache-of-someone-else.jpg')
      ..writeAsBytesSync([1, 2]);

    expect(await takePhotoCopy(original.path), [1, 2]);
    expect(await takePhotoCopy('${cache.path}/../cache-of-someone-else.jpg'), [
      1,
      2,
    ]);

    expect(original.existsSync(), isTrue);
  });

  test('a missing copy is reported as such', () async {
    await expectLater(
      takePhotoCopy('${cache.path}/a.jpg'),
      throwsA(isA<FileSystemException>()),
    );
  });
}
