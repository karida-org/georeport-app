import 'package:dio/dio.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../widgets/error_text.dart';

/// Explains an entry the server has not confirmed, and lets the user say
/// whether it is there after all.
class UnansweredNotice extends StatelessWidget {
  const UnansweredNotice({
    required this.canRepeat,
    required this.onResolved,
    this.movedFrom,
    super.key,
  });

  final bool canRepeat;

  /// The server to look at, when it is no longer the connection's.
  final String? movedFrom;
  final void Function(bool isThere)? onResolved;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final resolve = onResolved;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(canRepeat ? l10n.timeUnanswered : l10n.timeUnansweredCheck),
        if (movedFrom case final server?)
          Text(l10n.timeUnansweredServer(server)),
        Wrap(
          children: [
            TextButton(
              onPressed: resolve == null ? null : () => resolve(true),
              child: Text(l10n.timeUnansweredIsThere),
            ),
            TextButton(
              onPressed: resolve == null ? null : () => resolve(false),
              child: Text(l10n.timeUnansweredIsMissing),
            ),
          ],
        ),
      ],
    );
  }
}

/// Why an entry was not confirmed.
String unansweredCause(AppLocalizations l10n, Object cause) =>
    cause is DioException && cause.response?.statusCode == 503
    ? l10n.timeServerNotReady
    : errorText(l10n, cause);
