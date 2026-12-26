import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../brand/brand_logo.dart';
import '../../brand/contours.dart';

/// Shown while the app reads its saved connections. It takes over from the
/// system start screen (the coral spot on dark green) and lets the contours
/// grow from the spot once. It never holds the app back: the next screen
/// replaces it as soon as the connections are known.
class StartScreen extends StatefulWidget {
  const StartScreen({super.key});

  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1850),
  );
  late final _nameOpacity = CurvedAnimation(
    parent: _controller,
    curve: const Interval(0.72, 1, curve: Curves.easeOut),
  );

  var _still = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Android and iOS report the setting in different ways.
    _still =
        MediaQuery.disableAnimationsOf(context) ||
        MediaQuery.of(context).reduceMotion;
    if (_still) {
      _controller.value = 1;
    } else if (!_controller.isAnimating && !_controller.isCompleted) {
      _controller.forward();
    }
  }

  @override
  void dispose() {
    _nameOpacity.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: Stack(
        fit: StackFit.expand,
        children: [
          ContourArt(layout: ContourLayout.start, progress: _controller),
          SafeArea(
            minimum: const EdgeInsets.fromLTRB(32, 32, 32, 56),
            child: Align(
              alignment: Alignment.bottomLeft,
              child: FadeTransition(
                opacity: _nameOpacity,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Wordmark(
                      height: 48,
                      onArtwork: true,
                      withKatakana: true,
                    ),
                    const SizedBox(height: 20),
                    // Says that something still happens if storage is slow.
                    SizedBox.square(
                      dimension: 20,
                      child: _still
                          ? null
                          : const CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
