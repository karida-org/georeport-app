import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../api/transport.dart';

/// [httpAllowed], as a seam: tests run as debug builds and have to see what
/// a release build does.
final httpAllowedProvider = Provider<bool>((ref) => httpAllowed);
