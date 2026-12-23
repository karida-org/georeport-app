import 'dart:io';

import 'package:georeport/src/storage/documents.dart';

/// For widget tests, where file access never completes: storage reports a
/// failure, and nothing touches the real documents directory of the machine.
final noDocuments = documentsDirectoryProvider.overrideWith(
  (ref) => throw const FileSystemException('not in this test'),
);
