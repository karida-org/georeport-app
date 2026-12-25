import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import 'error_text.dart';

/// Takes the place of a screen's content when it could not be loaded.
class LoadError extends StatelessWidget {
  const LoadError(
    this.error, {
    required this.onRetry,
    required this.retrying,
    super.key,
  });

  final Object error;
  final VoidCallback onRetry;

  /// Whether another attempt is on its way. The error stays until it ends.
  final bool retrying;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              l10n.issuesLoadFailed(errorText(l10n, error)),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: retrying ? null : onRetry,
              child: retrying
                  ? const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : Text(l10n.retryButton),
            ),
          ],
        ),
      ),
    );
  }
}
