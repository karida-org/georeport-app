import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// The name "Georeport" as drawn in the logo. Screen readers read it as
/// text.
class Wordmark extends StatelessWidget {
  const Wordmark({
    required this.height,
    this.onArtwork = false,
    this.withKatakana = false,
    super.key,
  });

  /// Height of the name alone. The Katakana line adds to it, so the name has
  /// the same size in every language.
  final double height;

  /// White, for use on the contour artwork in both themes.
  final bool onArtwork;

  /// Adds ジオレポート below the name when the app is in Japanese. Only for
  /// places with enough room, not for the app bar.
  final bool withKatakana;

  /// How much taller the drawing with Katakana is (142.31 to 89.77 units).
  static const _katakanaScale = 142.31 / 89.77;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final variant = onArtwork ? '-white' : (dark ? '-dark' : '');
    final katakana =
        withKatakana && Localizations.localeOf(context).languageCode == 'ja';
    return SvgPicture.asset(
      'assets/brand/wordmark${katakana ? '-ja' : ''}$variant.svg',
      height: katakana ? height * _katakanaScale : height,
      semanticsLabel: 'Georeport',
    );
  }
}

/// Symbol and name side by side, for the app bar.
class BrandLockup extends StatelessWidget {
  const BrandLockup({super.key});

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        SvgPicture.asset(
          'assets/brand/symbol-small.svg',
          height: 30,
          excludeFromSemantics: true,
        ),
        const SizedBox(width: 10),
        const Wordmark(height: 22),
      ],
    );
  }
}
