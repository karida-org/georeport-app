import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../brand/brand_logo.dart';
import '../../brand/contours.dart';

/// Shown while the app reads its saved connections. It takes over from the
/// system start screen (the coral spot on dark green) and lets the contours
/// grow from the spot once. [onDone] is called when the finished picture has
/// been up for a moment, or at once after a tap or without animations.
class StartScreen extends StatefulWidget {
  const StartScreen({this.onDone, super.key});

  final VoidCallback? onDone;

  @override
  State<StartScreen> createState() => _StartScreenState();
}

class _StartScreenState extends State<StartScreen>
    with SingleTickerProviderStateMixin {
  static const _growth = Duration(milliseconds: 1850);

  /// How long the finished picture stays.
  static const _rest = Duration(milliseconds: 900);

  /// The part of the animation in which something moves.
  static final _growthEnd =
      _growth.inMilliseconds / (_growth + _rest).inMilliseconds;

  late final _controller = AnimationController(
    vsync: this,
    duration: _growth + _rest,
  );
  late final _contours = CurvedAnimation(
    parent: _controller,
    curve: Interval(0, _growthEnd),
  );
  late final _nameOpacity = CurvedAnimation(
    parent: _controller,
    curve: Interval(0.72 * _growthEnd, _growthEnd, curve: Curves.easeOut),
  );

  var _still = false;
  var _done = false;

  @override
  void initState() {
    super.initState();
    _controller.addStatusListener((status) {
      if (status.isCompleted) {
        _finish();
      }
    });
  }

  void _finish() {
    if (_done) {
      return;
    }
    _done = true;
    // The animation can also complete while widgets are being built.
    WidgetsBinding.instance
      ..addPostFrameCallback((_) {
        if (mounted) {
          widget.onDone?.call();
        }
      })
      ..ensureVisualUpdate();
  }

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
    _contours.dispose();
    _nameOpacity.dispose();
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: _finish,
        child: Stack(
          fit: StackFit.expand,
          children: [
            ContourArt(layout: ContourLayout.start, progress: _contours),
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
      ),
    );
  }
}
