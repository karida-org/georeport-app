import 'dart:convert';

import 'package:maplibre/maplibre.dart';

import '../brand/georeport_colors.dart';
import 'bundle_sources.dart';
import 'issue_style.dart';

/// Style source and layer ids for the issue data, shared between the layer
/// wiring here and the tap handling in the map view.
const issuePointsSource = 'issues-points';
const issueLinesSource = 'issues-lines';
const issuePolygonsSource = 'issues-polygons';

const issueTappableLayers = [
  'issues-points-circle',
  'issues-lines-line',
  'issues-polygons-fill',
];

/// Adds the three GeoJSON sources for a bundle to a freshly loaded style.
Future<void> addIssueSources(
  StyleController style,
  BundleSources sources,
) async {
  await style.addSource(
    GeoJsonSource(id: issuePolygonsSource, data: jsonEncode(sources.polygons)),
  );
  await style.addSource(
    GeoJsonSource(id: issueLinesSource, data: jsonEncode(sources.lines)),
  );
  await style.addSource(
    GeoJsonSource(id: issuePointsSource, data: jsonEncode(sources.points)),
  );
}

/// Replaces the source data after a bundle refresh.
Future<void> updateIssueSources(
  StyleController style,
  BundleSources sources,
) async {
  await style.updateGeoJsonSource(
    id: issuePolygonsSource,
    data: jsonEncode(sources.polygons),
  );
  await style.updateGeoJsonSource(
    id: issueLinesSource,
    data: jsonEncode(sources.lines),
  );
  await style.updateGeoJsonSource(
    id: issuePointsSource,
    data: jsonEncode(sources.points),
  );
}

/// Adds the issue style layers: polygon fill and outline, lines, and the
/// status-colored point circles, all driven by `status_id`. Instance-defined
/// [statusColors] win over the built-in fallbacks.
Future<void> addIssueLayers(
  StyleController style, {
  Map<int, String>? statusColors,
}) async {
  await _addIssueLayers(style, statusColorExpression(statusColors ?? const {}));
}

/// Adds the same layers for a map that shows a single report: everything in
/// coral, with a soft halo around a point.
Future<void> addReportLayers(StyleController style) async {
  final coral = hexColor(GeoreportColors.lightReportFill);
  for (final (id, radius, opacity) in [
    ('report-halo-outer', 40.0, 0.16),
    ('report-halo-inner', 27.0, 0.26),
  ]) {
    await style.addLayer(
      CircleStyleLayer(
        id: id,
        sourceId: issuePointsSource,
        paint: {
          'circle-radius': radius,
          'circle-color': coral,
          'circle-opacity': opacity,
        },
      ),
    );
  }
  await _addIssueLayers(style, coral);
}

Future<void> _addIssueLayers(StyleController style, Object color) async {
  await style.addLayer(
    FillStyleLayer(
      id: 'issues-polygons-fill',
      sourceId: issuePolygonsSource,
      paint: {'fill-color': color, 'fill-opacity': 0.25},
    ),
  );
  await style.addLayer(
    LineStyleLayer(
      id: 'issues-polygons-outline',
      sourceId: issuePolygonsSource,
      paint: {'line-color': color, 'line-width': 2.0},
    ),
  );
  await style.addLayer(
    LineStyleLayer(
      id: 'issues-lines-line',
      sourceId: issueLinesSource,
      paint: {'line-color': color, 'line-width': 4.0},
    ),
  );
  await style.addLayer(
    CircleStyleLayer(
      id: 'issues-points-circle',
      sourceId: issuePointsSource,
      paint: {
        'circle-radius': 11.0,
        'circle-color': color,
        'circle-stroke-color': '#FFFFFF',
        'circle-stroke-width': 2.0,
      },
    ),
  );
}
