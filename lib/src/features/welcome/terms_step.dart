import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../nav/privacy_policy.dart';
import '../../nav/terms_of_use.dart';
import 'step_frame.dart';

/// The main rules in short, a link to the full terms, and one way on. The
/// rules are here in full sentences so that they can be read offline.
class TermsStep extends StatefulWidget {
  const TermsStep({required this.onAccept, super.key});

  final Future<void> Function() onAccept;

  @override
  State<TermsStep> createState() => _TermsStepState();
}

class _TermsStepState extends State<TermsStep> {
  var _accepting = false;

  Future<void> _accept() async {
    setState(() => _accepting = true);
    await widget.onAccept();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return StepFrame(
      title: l10n.termsStepTitle,
      actions: [
        FilledButton(
          onPressed: _accepting ? null : _accept,
          child: Text(l10n.termsAcceptButton),
        ),
      ],
      children: [
        Text(l10n.termsStepIntro),
        const SizedBox(height: 16),
        _Rule(Icons.handshake_outlined, l10n.termsRuleContent),
        _Rule(Icons.people_outline, l10n.termsRulePeople),
        _Rule(Icons.flag_outlined, l10n.termsRuleReport),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            TextButton(
              onPressed: () => openTermsOfUse(context),
              child: Text(l10n.termsOfUse),
            ),
            TextButton(
              onPressed: () => openPrivacyPolicy(context),
              child: Text(l10n.privacyPolicy),
            ),
          ],
        ),
      ],
    );
  }
}

class _Rule extends StatelessWidget {
  const _Rule(this.icon, this.text);

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 16),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, color: Theme.of(context).colorScheme.primary),
        const SizedBox(width: 16),
        Expanded(child: Text(text)),
      ],
    ),
  );
}
