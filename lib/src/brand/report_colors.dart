import 'package:material_ui/material_ui.dart';

/// Coral, which means one thing in the app: a report. Used for the Report
/// button and for the place of a report on its own map, never for errors
/// (those have their own red in the color scheme).
class ReportColors extends ThemeExtension<ReportColors> {
  const ReportColors({required this.ink, required this.fill});

  /// For icons and text; readable on the bars of the theme.
  final Color ink;

  /// For filled shapes.
  final Color fill;

  static ReportColors of(BuildContext context) =>
      Theme.of(context).extension<ReportColors>()!;

  @override
  ReportColors copyWith({Color? ink, Color? fill}) =>
      ReportColors(ink: ink ?? this.ink, fill: fill ?? this.fill);

  @override
  ReportColors lerp(ReportColors? other, double t) => other == null
      ? this
      : ReportColors(
          ink: Color.lerp(ink, other.ink, t)!,
          fill: Color.lerp(fill, other.fill, t)!,
        );
}
