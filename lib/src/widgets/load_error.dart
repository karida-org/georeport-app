import 'package:material_ui/material_ui.dart';

import '../../l10n/generated/app_localizations.dart';
import 'error_text.dart';

/// Takes the place of a screen's content when it could not be loaded.
class LoadError extends StatelessWidget {
  const LoadError(this.error, {super.key});

  final Object error;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          l10n.issuesLoadFailed(errorText(l10n, error)),
          textAlign: TextAlign.center,
        ),
      ),
    );
  }
}
