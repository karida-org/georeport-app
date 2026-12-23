import 'dart:io';

import 'package:flutter/foundation.dart';

/// Reads a photo the platform handed over as a copy in the app's cache, and
/// deletes that copy: the form holds the bytes from here on, and a photo
/// with its position in it should not lie around until the system clears
/// the cache.
///
/// Only files below [copies] are deleted, never a user's original.
Future<Uint8List> takePhotoCopy(String path, {Directory? copies}) async {
  final file = File(path);
  try {
    return await file.readAsBytes();
  } finally {
    await _deleteCopy(file, copies ?? Directory.systemTemp);
  }
}

Future<void> _deleteCopy(File file, Directory copies) async {
  try {
    final root = await copies.resolveSymbolicLinks();
    final target = await file.resolveSymbolicLinks();
    if (target.startsWith('$root${Platform.pathSeparator}')) {
      await file.delete();
    }
  } on FileSystemException catch (error) {
    debugPrint('Could not delete a photo copy: $error');
  }
}
