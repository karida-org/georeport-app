import 'dart:ui';

import '../brand/georeport_colors.dart';

/// Fallback colors per Redmine status id, used when the instance does not
/// define its own. Unknown statuses fall back to the app primary tone.
///
/// The map is light in both themes, so it always uses the light set; lists
/// and chips use the dark set on a dark background.
const _light = {
  1: GeoreportColors.lightStatusNew,
  2: GeoreportColors.lightStatusInProgress,
  3: GeoreportColors.lightStatusResolved,
  4: GeoreportColors.lightStatusFeedback,
  5: GeoreportColors.lightStatusClosed,
  6: GeoreportColors.lightStatusRejected,
};

const _dark = {
  1: GeoreportColors.darkStatusNew,
  2: GeoreportColors.darkStatusInProgress,
  3: GeoreportColors.darkStatusResolved,
  4: GeoreportColors.darkStatusFeedback,
  5: GeoreportColors.darkStatusClosed,
  6: GeoreportColors.darkStatusRejected,
};

/// A MapLibre style-spec `match` expression coloring features by their
/// `status_id` property. Instance-defined colors win over the fallbacks.
List<Object> statusColorExpression([Map<int, String> serverColors = const {}]) {
  final colors = {
    for (final entry in _light.entries) entry.key: hexColor(entry.value),
    ...serverColors,
  };
  return [
    'match',
    ['get', 'status_id'],
    for (final entry in colors.entries) ...[entry.key, entry.value],
    hexColor(GeoreportColors.lightPrimary),
  ];
}

/// The color for one status in a list or a chip.
Color statusColorFor(
  int statusId, {
  Map<int, String> serverColors = const {},
  Brightness brightness = Brightness.light,
}) {
  final dark = brightness == Brightness.dark;
  final fallback =
      (dark ? _dark : _light)[statusId] ??
      (dark ? GeoreportColors.darkPrimary : GeoreportColors.lightPrimary);
  final server = serverColors[statusId];
  return server == null ? fallback : _parseHex(server) ?? fallback;
}

Color? _parseHex(String hex) {
  final value = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
  return value == null ? null : Color(0xFF000000 | value);
}

/// `#rrggbb`, as the map style wants it.
String hexColor(Color color) =>
    '#${(color.toARGB32() & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';
