import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../app_info.dart';
import '../../nav/support_mail.dart';

/// Offers what a person may want to write to the makers of the app about.
/// Each choice opens an email; the app itself sends nothing.
Future<void> showFeedbackSheet(BuildContext context) => showModalBottomSheet(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  useSafeArea: true,
  builder: (context) => const FeedbackSheet(),
);

class FeedbackSheet extends ConsumerWidget {
  const FeedbackSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    // Watched here so that the version is known by the time of the tap.
    final info = ref.watch(packageInfoProvider).value;
    final app = info == null
        ? l10n.appTitle
        : '${l10n.appTitle} ${info.version} (${info.buildNumber})';

    Widget choice(IconData icon, String title, {String? subtitle}) => ListTile(
      leading: Icon(icon),
      title: Text(title),
      subtitle: subtitle == null ? null : Text(subtitle),
      onTap: () => _write(context, subject: title, footer: app),
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.feedbackTitle, style: theme.textTheme.titleLarge),
                const SizedBox(height: 4),
                Text(l10n.feedbackIntro(supportAddress)),
              ],
            ),
          ),
          choice(Icons.bug_report_outlined, l10n.feedbackAppProblem),
          choice(
            Icons.flag_outlined,
            l10n.feedbackConduct,
            subtitle: l10n.feedbackConductHint,
          ),
          choice(Icons.lightbulb_outline, l10n.feedbackIdea),
        ],
      ),
    );
  }

  Future<void> _write(
    BuildContext context, {
    required String subject,
    required String footer,
  }) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    final opened = await openSupportMail(subject: subject, footer: footer);
    // Closed in both cases: the message below would be hidden by the sheet.
    if (context.mounted) {
      navigator.pop();
    }
    if (!opened) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.feedbackNoMailApp(supportAddress))),
      );
    }
  }
}
