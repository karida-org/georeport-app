import '../api/transport.dart';

/// The MapLibre style every map in the app renders with.
///
/// Overridable at build time, e.g. for a self-hosted style or a local dev
/// proxy: `flutter run --dart-define=GEOREPORT_MAP_STYLE=<url>`.
///
/// One declaration on purpose. Anyone pointing the app at their own tile
/// server should have a single place to look.
///
/// Only a debug build uses a style over http; any other falls back to the
/// default.
final mapStyleUrl = mapStyleFor(
  const String.fromEnvironment(
    'GEOREPORT_MAP_STYLE',
    defaultValue: _defaultStyle,
  ),
);

const _defaultStyle = 'https://tiles.openfreemap.org/styles/liberty';

String mapStyleFor(String configured, {bool allowHttp = httpAllowed}) =>
    allowHttp || (Uri.tryParse(configured)?.isScheme('https') ?? false)
    ? configured
    : _defaultStyle;
