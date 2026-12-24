import 'package:material_ui/material_ui.dart';

import 'brand/georeport_colors.dart';
import 'brand/report_colors.dart';

// Fonts: IBM Plex Sans + IBM Plex Sans JP (OFL), bundled as app fonts.
const _font = 'IBMPlexSans';
const _fontFallback = ['IBMPlexSansJP'];

// A style given to a component replaces its default, including the font, so
// these name the font again.
const _buttonText = TextStyle(
  fontFamily: _font,
  fontFamilyFallback: _fontFallback,
  fontSize: 15,
  fontWeight: FontWeight.w600,
);
const _chipText = TextStyle(
  fontFamily: _font,
  fontFamilyFallback: _fontFallback,
  fontSize: 14,
  fontWeight: FontWeight.w500,
);

final georeportLightTheme = _theme(
  ColorScheme.fromSeed(
    seedColor: GeoreportColors.lightPrimary,
    primary: GeoreportColors.lightPrimary,
    onPrimary: GeoreportColors.lightOnPrimary,
    primaryContainer: GeoreportColors.lightSelected,
    onPrimaryContainer: GeoreportColors.lightOnSelected,
    secondary: GeoreportColors.forest,
    secondaryContainer: GeoreportColors.lightSelected,
    onSecondaryContainer: GeoreportColors.lightOnSelected,
    surface: GeoreportColors.lightSurface,
    onSurface: GeoreportColors.lightText,
    onSurfaceVariant: GeoreportColors.lightTextMuted,
    surfaceContainer: GeoreportColors.lightSurfaceContainer,
    outline: GeoreportColors.lightOutline,
    outlineVariant: GeoreportColors.lightDivider,
    error: GeoreportColors.lightError,
  ),
  background: GeoreportColors.lightBackground,
  report: const ReportColors(ink: GeoreportColors.lightReport),
);

final georeportDarkTheme = _theme(
  ColorScheme.fromSeed(
    seedColor: GeoreportColors.lightPrimary,
    brightness: Brightness.dark,
    primary: GeoreportColors.darkPrimary,
    onPrimary: GeoreportColors.darkOnPrimary,
    primaryContainer: GeoreportColors.darkSelected,
    onPrimaryContainer: GeoreportColors.darkOnSelected,
    secondary: GeoreportColors.leaf,
    secondaryContainer: GeoreportColors.darkSelected,
    onSecondaryContainer: GeoreportColors.darkOnSelected,
    surface: GeoreportColors.darkSurface,
    onSurface: GeoreportColors.darkText,
    onSurfaceVariant: GeoreportColors.darkTextMuted,
    surfaceContainer: GeoreportColors.darkSurfaceContainer,
    outline: GeoreportColors.darkOutline,
    outlineVariant: GeoreportColors.darkDivider,
    error: GeoreportColors.darkError,
  ),
  background: GeoreportColors.darkBackground,
  report: const ReportColors(ink: GeoreportColors.darkReport),
);

ThemeData _theme(
  ColorScheme scheme, {
  required Color background,
  required ReportColors report,
}) {
  final buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.circular(12),
  );
  return ThemeData(
    colorScheme: scheme,
    scaffoldBackgroundColor: background,
    fontFamily: _font,
    fontFamilyFallback: _fontFallback,
    textTheme: const TextTheme(
      titleLarge: TextStyle(fontWeight: FontWeight.w600),
    ),
    extensions: [report],
    appBarTheme: AppBarTheme(
      backgroundColor: scheme.surface,
      foregroundColor: scheme.onSurface,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    cardTheme: CardThemeData(
      color: scheme.surface,
      elevation: 0,
      // Lines up with fields and buttons at the sides.
      margin: const EdgeInsets.symmetric(vertical: 4),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: scheme.outlineVariant),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(shape: buttonShape, textStyle: _buttonText),
    ),
    // Outlined buttons are the neutral secondary action: text color on an
    // outline. Primary actions carry the brand color through FilledButton.
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: scheme.onSurface,
        iconColor: scheme.primary,
        side: BorderSide(color: scheme.outline),
        shape: buttonShape,
        textStyle: _buttonText,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    ),
    chipTheme: ChipThemeData(
      selectedColor: scheme.secondaryContainer,
      labelStyle: _chipText.copyWith(color: scheme.onSurface),
      side: BorderSide(color: scheme.outline),
      shape: const StadiumBorder(),
    ),
    dividerTheme: DividerThemeData(color: scheme.outlineVariant),
  );
}
