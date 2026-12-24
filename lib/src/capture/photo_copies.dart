import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

/// The bytes of a photo from the camera or the gallery, see [takePhotoCopy].
/// In a browser there is no file to delete.
Future<Uint8List> takePickedPhoto(XFile image) =>
    kIsWeb ? image.readAsBytes() : takePhotoCopy(image.path);

/// Reads a photo the platform handed over as a copy in the app's cache, and
/// deletes that copy: the form holds the bytes from here on, and a photo
/// with its position in it should not lie around until the system clears
/// the cache.
///
/// Only files in the app's own temporary folders are deleted, never a user's
/// original.
Future<Uint8List> takePhotoCopy(String path) async {
  final file = File(path);
  try {
    return await file.readAsBytes();
  } finally {
    await _deleteCopy(file);
  }
}

Future<void> _deleteCopy(File file) async {
  try {
    final target = await file.resolveSymbolicLinks();
    // Two places: Android keeps the copies in its cache folder, which is not
    // the system's temporary one, and iOS has it the other way round.
    for (final folder in [
      Directory.systemTemp,
      await getTemporaryDirectory(),
    ]) {
      final root = await folder.resolveSymbolicLinks();
      if (target.startsWith('$root${Platform.pathSeparator}')) {
        await file.delete();
        return;
      }
    }
  } on Exception catch (error) {
    debugPrint('Could not delete a photo copy: $error');
  }
}
