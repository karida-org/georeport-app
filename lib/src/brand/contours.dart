import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import 'georeport_colors.dart';

/// Where the contours sit on a drawing of a given size.
///
/// A drawing keeps its proportions: [fill] scales it until it covers the
/// whole area, otherwise it follows the height and stays at the right edge,
/// so a wide screen shows more ground instead of a huge spot.
class ContourLayout {
  const ContourLayout({
    required this.size,
    required this.center,
    required this.scale,
    this.fill = false,
    this.rings = const [1.95, 1.5, 1.12, 0.74, 0.47],
  });

  final Size size;
  final Offset center;
  final double scale;
  final bool fill;

  /// Ring sizes relative to [scale], from the outside in.
  final List<double> rings;

  /// The start screen.
  static const start = ContourLayout(
    size: Size(390, 844),
    center: Offset(262, 268),
    scale: 345,
    fill: true,
  );

  /// The top of the connect screen.
  static const banner = ContourLayout(
    size: Size(390, 268),
    center: Offset(304, 72),
    scale: 200,
  );

  /// The top of a card.
  static const card = ContourLayout(
    size: Size(358, 104),
    center: Offset(292, 44),
    scale: 104,
    rings: [1.95, 1.5, 1.12, 0.78, 0.5],
  );
}

/// The contour artwork of the brand: rings of land around the coral spot.
/// Decoration only, so it is hidden from screen readers.
class ContourArt extends StatelessWidget {
  const ContourArt({
    required this.layout,
    this.progress = const AlwaysStoppedAnimation(1),
    super.key,
  });

  final ContourLayout layout;

  /// 0 shows only the spot in the middle, as the system start screen draws
  /// it; 1 is the finished drawing.
  final Animation<double> progress;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRect(
      child: CustomPaint(
        size: Size.infinite,
        painter: _ContourPainter(layout, progress),
      ),
    ),
  );
}

class _ContourPainter extends CustomPainter {
  _ContourPainter(this.layout, this.progress) : super(repaint: progress);

  final ContourLayout layout;
  final Animation<double> progress;

  static const _ringColors = [
    GeoreportColors.forest,
    GeoreportColors.fern,
    GeoreportColors.meadow,
    GeoreportColors.leaf,
    GeoreportColors.lime,
  ];

  /// Size of the spot relative to the layout scale.
  static const _spot = 0.24;

  /// Radius of the spot on the system start screen, in logical pixels.
  static const _systemSpotRadius = 48.0;

  @override
  void paint(Canvas canvas, Size size) {
    final t = progress.value;
    final base = layout.size;
    final zoom = layout.fill
        ? math.max(size.width / base.width, size.height / base.height)
        : size.height / base.height;
    final center = Offset(
      layout.fill
          ? size.width / 2 + (layout.center.dx - base.width / 2) * zoom
          : size.width - (base.width - layout.center.dx) * zoom,
      layout.fill
          ? size.height / 2 + (layout.center.dy - base.height / 2) * zoom
          : layout.center.dy * zoom,
    );
    final scale = layout.scale * zoom;
    canvas.drawColor(GeoreportColors.pine, BlendMode.src);

    // First the spot moves to its place, then the rings grow out from it,
    // the inner ones first.
    for (final (index, ring) in layout.rings.indexed) {
      final order = layout.rings.length - 1 - index;
      final grown = _part(t, 0.25 + order * 0.08, 0.68 + order * 0.08);
      if (grown > 0) {
        canvas.drawPath(
          _blob(center, ring * scale * grown, 0.08, 0.4 + index * 0.33),
          Paint()..color = _ringColors[index],
        );
      }
    }
    final moved = _part(t, 0, 0.45, Curves.easeInOutCubic);
    canvas.drawPath(
      _blob(
        Offset.lerp(size.center(Offset.zero), center, moved)!,
        _lerp(_systemSpotRadius, _spot * scale, moved),
        0.05,
        2,
      ),
      Paint()..color = GeoreportColors.coral,
    );
  }

  static double _lerp(double a, double b, double t) => a + (b - a) * t;

  static double _part(
    double t,
    double from,
    double to, [
    Curve curve = Curves.easeOutCubic,
  ]) => curve.transform(((t - from) / (to - from)).clamp(0, 1).toDouble());

  @override
  bool shouldRepaint(_ContourPainter old) =>
      old.layout != layout || old.progress != progress;
}

/// A closed, slightly uneven round shape. [wobble] and [turn] vary it, so no
/// two rings are parallel. The numbers are those of the logo drawing.
Path _blob(Offset center, double radius, double wobble, double turn) {
  const count = 48;
  Offset point(int index) {
    final angle = 2 * math.pi * (index % count) / count;
    final distance =
        radius *
        (1 +
            wobble * math.cos(2 * angle + 0.6) +
            0.06 * math.cos(3 * angle + turn));
    return center + Offset.fromDirection(angle, distance);
  }

  final path = Path()..moveTo(point(0).dx, point(0).dy);
  for (var i = 0; i < count; i++) {
    final from = point(i);
    final to = point(i + 1);
    final control1 = from + (to - point(i + count - 1)) / 6;
    final control2 = to - (point(i + 2) - from) / 6;
    path.cubicTo(
      control1.dx,
      control1.dy,
      control2.dx,
      control2.dy,
      to.dx,
      to.dy,
    );
  }
  return path..close();
}
