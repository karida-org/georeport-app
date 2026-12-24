import 'package:material_ui/material_ui.dart';

/// Coral, which means one thing in the app: a report. Used for the Report
/// button and for the place of a report on its own map, never for errors
/// (those have their own red in the color scheme).
class ReportColors extends ThemeExtension<ReportColors> {
  const ReportColors({required this.ink});

  /// For icons and text; readable on the bars of the theme.
  final Color ink;

  static ReportColors of(BuildContext context) =>
      Theme.of(context).extension<ReportColors>()!;

  @override
  ReportColors copyWith({Color? ink}) => ReportColors(ink: ink ?? this.ink);

  @override
  ReportColors lerp(ReportColors? other, double t) =>
      other == null ? this : ReportColors(ink: Color.lerp(ink, other.ink, t)!);
}
