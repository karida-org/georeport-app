import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../brand/brand_logo.dart';

/// One step before the app opens: text that scrolls when it is long, and
/// buttons that always stay in view.
class StepFrame extends StatelessWidget {
  const StepFrame({
    required this.title,
    required this.children,
    required this.actions,
    super.key,
  });

  final String title;
  final List<Widget> children;
  final List<Widget> actions;

  static const _maxWidth = BoxConstraints(maxWidth: 480);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: theme.brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark,
      child: Scaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: _maxWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 40, 24, 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Wordmark(height: 34, withKatakana: true),
                          const SizedBox(height: 32),
                          Semantics(
                            header: true,
                            child: Text(
                              title,
                              style: theme.textTheme.headlineSmall,
                            ),
                          ),
                          const SizedBox(height: 16),
                          ...children,
                        ],
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: actions,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
