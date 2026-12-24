import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../api/base_url.dart';
import '../../api/transport.dart';

enum TextPromptKind { apiKey, rename, address }

/// A one-field prompt owning its controller's lifecycle. API-key mode
/// obscures input and disables autocorrect/suggestions so the secret never
/// enters keyboard learning. Address mode accepts only what can be connected
/// to over https.
class TextPromptDialog extends StatefulWidget {
  const TextPromptDialog.apiKey({super.key})
    : initial = '',
      kind = TextPromptKind.apiKey;

  const TextPromptDialog.rename({required this.initial, super.key})
    : kind = TextPromptKind.rename;

  const TextPromptDialog.address({required this.initial, super.key})
    : kind = TextPromptKind.address;

  final String initial;
  final TextPromptKind kind;

  @override
  State<TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<TextPromptDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit(AppLocalizations l10n) {
    final text = _controller.text.trim();
    if (widget.kind == TextPromptKind.address) {
      final problem = !isUsableBaseUrl(text)
          ? l10n.connectInvalidUrl
          : isPlainHttp(normalizeBaseUrl(text))
          ? l10n.connectHttpsRequired
          : null;
      if (problem != null) {
        setState(() => _error = problem);
        return;
      }
    }
    Navigator.pop(context, text);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final isName = widget.kind == TextPromptKind.rename;
    final (title, label, button) = switch (widget.kind) {
      TextPromptKind.apiKey => (
        l10n.connectNewApiKeyTitle,
        l10n.connectApiKeyLabel,
        l10n.connectReauthAction,
      ),
      TextPromptKind.rename => (
        l10n.connectRenameTitle,
        l10n.connectRenameLabel,
        l10n.saveButton,
      ),
      TextPromptKind.address => (
        l10n.connectChangeAddressTitle,
        l10n.connectInstanceUrlLabel,
        l10n.connectContinueButton,
      ),
    };
    return AlertDialog(
      title: Text(title),
      content: TextField(
        controller: _controller,
        autofocus: true,
        obscureText: widget.kind == TextPromptKind.apiKey,
        autocorrect: isName,
        enableSuggestions: isName,
        keyboardType: widget.kind == TextPromptKind.address
            ? TextInputType.url
            : null,
        decoration: InputDecoration(
          labelText: label,
          helperText: widget.kind == TextPromptKind.address
              ? l10n.connectChangeAddressHelp
              : null,
          helperMaxLines: 5,
          errorText: _error,
          errorMaxLines: 5,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancelButton),
        ),
        FilledButton(onPressed: () => _submit(l10n), child: Text(button)),
      ],
    );
  }
}
