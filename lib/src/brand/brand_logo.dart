import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// The name "Georeport" as drawn in the logo. Screen readers read it as
/// text.
class Wordmark extends StatelessWidget {
  const Wordmark({required this.height, this.onArtwork = false, super.key});

  final double height;

  /// White, for use on the contour artwork in both themes.
  final bool onArtwork;

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    final variant = onArtwork ? '-white' : (dark ? '-dark' : '');
    return SvgPicture.asset(
      'assets/brand/wordmark$variant.svg',
      height: height,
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
