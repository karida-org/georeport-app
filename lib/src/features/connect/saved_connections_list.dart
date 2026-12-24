import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../capture/queue/upload_queue.dart';
import '../../connections/connection.dart';
import '../../connections/connection_manager.dart';
import '../../time/timers_notifier.dart';
import '../../widgets/error_text.dart';

enum _ConnectionAction { rename, reauthenticate, remove }

/// The saved instances on the connect screen: tap to use one; the menu
/// renames, re-authenticates in place (dead sessions keep their identity),
/// or forgets it (which also wipes its stored credentials).
class SavedConnectionsList extends ConsumerWidget {
  const SavedConnectionsList({required this.connections, super.key});

  final List<Connection> connections;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Column(
      children: [
        for (final connection in connections)
          _ConnectionTile(connection: connection),
      ],
    );
  }
}

class _ConnectionTile extends ConsumerWidget {
  const _ConnectionTile({required this.connection});

  final Connection connection;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context);
    return Card(
      child: ListTile(
        leading: Icon(
          connection.authKind == ConnectionAuthKind.oauth
              ? Icons.account_circle
              : Icons.key,
        ),
        title: Text(connection.label),
        subtitle: Text(connection.baseUrl),
        trailing: PopupMenuButton<_ConnectionAction>(
          onSelected: (action) => switch (action) {
            _ConnectionAction.rename => _rename(context, ref),
            _ConnectionAction.reauthenticate => _reauthenticate(context, ref),
            _ConnectionAction.remove => _remove(context, ref),
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: _ConnectionAction.rename,
              child: Text(l10n.connectRenameAction),
            ),
            PopupMenuItem(
              value: _ConnectionAction.reauthenticate,
              child: Text(l10n.connectReauthAction),
            ),
            PopupMenuItem(
              value: _ConnectionAction.remove,
              child: Text(l10n.connectRemoveTooltip),
            ),
          ],
        ),
        onTap: () => _activate(context, ref),
      ),
    );
  }

  /// A failed activation (dead session, offline) keeps the saved list and
  /// offers to sign in again instead of silently doing nothing.
  Future<void> _activate(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    try {
      await ref
          .read(connectionManagerProvider.notifier)
          .activate(connection.id);
      // Offline, revoked token, rotated key: user-visible situations.
      // ignore: avoid_catches_without_on_clauses
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.connectFailed(errorText(l10n, error))),
          action: SnackBarAction(
            label: l10n.connectReauthAction,
            onPressed: () {
              if (context.mounted) {
                _reauthenticate(context, ref);
              }
            },
          ),
        ),
      );
    }
  }

  Future<void> _reauthenticate(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final manager = ref.read(connectionManagerProvider.notifier);
    try {
      if (connection.authKind == ConnectionAuthKind.oauth) {
        await manager.reauthenticateOAuth(connection.id);
      } else {
        final apiKey = await _promptApiKey(context, l10n);
        if (apiKey == null || apiKey.isEmpty) {
          return;
        }
        await manager.reauthenticateApiKey(connection.id, apiKey);
      }
      // The browser flow or the key validation failed; nothing was changed.
      // ignore: avoid_catches_without_on_clauses
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.connectFailed(errorText(l10n, error)))),
      );
    }
  }

  Future<String?> _promptApiKey(BuildContext context, AppLocalizations l10n) {
    return showDialog<String>(
      context: context,
      builder: (context) => const _TextPromptDialog.apiKey(),
    );
  }

  Future<void> _rename(BuildContext context, WidgetRef ref) async {
    final label = await showDialog<String>(
      context: context,
      builder: (context) => _TextPromptDialog.rename(initial: connection.label),
    );
    if (label != null && label.trim().isNotEmpty) {
      await ref
          .read(connectionManagerProvider.notifier)
          .rename(connection.id, label);
    }
  }

  Future<void> _remove(BuildContext context, WidgetRef ref) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final manager = ref.read(connectionManagerProvider.notifier);
    final (:reports, :timers) = await _unfinishedWork(ref);
    if (!context.mounted) {
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(l10n.connectRemoveTitle),
        content: Text(
          [
            l10n.connectRemoveMessage(connection.label),
            if (reports > 0) l10n.connectRemoveReports(reports),
            if (timers > 0) l10n.connectRemoveTimers(timers),
          ].join('\n\n'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(l10n.cancelButton),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: Text(l10n.connectRemoveConfirm),
          ),
        ],
      ),
    );
    if (!(confirmed ?? false)) {
      return;
    }
    try {
      if (!await manager.remove(connection.id)) {
        messenger.showSnackBar(
          SnackBar(content: Text(l10n.connectRemoveIncomplete)),
        );
      }
      // Storage that refuses to be written: nothing was removed.
      // ignore: avoid_catches_without_on_clauses
    } catch (error) {
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.connectRemoveFailed('$error'))),
      );
    }
  }

  /// What would be lost with the connection. A store that cannot be read
  /// must not stand in the way of removing it.
  Future<({int reports, int timers})> _unfinishedWork(WidgetRef ref) async {
    try {
      final drafts = await ref.read(uploadQueueProvider.future);
      final timers = await ref.read(timersProvider.future);
      // Timers of earlier versions name no connection and go with the last.
      final connections = ref.read(connectionManagerProvider).value;
      final isLast = (connections?.connections.length ?? 0) <= 1;
      return (
        reports: drafts.where((d) => d.connectionId == connection.id).length,
        timers: timers
            .where(
              (t) =>
                  t.connectionId == connection.id ||
                  (isLast && t.connectionId == null),
            )
            .length,
      );
      // ignore: avoid_catches_without_on_clauses
    } catch (_) {
      return (reports: 0, timers: 0);
    }
  }
}

/// A one-field prompt owning its controller's lifecycle. API-key mode
/// obscures input and disables autocorrect/suggestions so the secret never
/// enters keyboard learning.
class _TextPromptDialog extends StatefulWidget {
  const _TextPromptDialog.apiKey() : initial = '', isSecret = true;

  const _TextPromptDialog.rename({required this.initial}) : isSecret = false;

  final String initial;
  final bool isSecret;

  @override
  State<_TextPromptDialog> createState() => _TextPromptDialogState();
}

class _TextPromptDialogState extends State<_TextPromptDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initial,
  );

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AlertDialog(
      title: Text(
        widget.isSecret ? l10n.connectNewApiKeyTitle : l10n.connectRenameTitle,
      ),
      content: TextField(
        controller: _controller,
        autofocus: true,
        obscureText: widget.isSecret,
        autocorrect: !widget.isSecret,
        enableSuggestions: !widget.isSecret,
        decoration: InputDecoration(
          labelText: widget.isSecret
              ? l10n.connectApiKeyLabel
              : l10n.connectRenameLabel,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(l10n.cancelButton),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, _controller.text.trim()),
          child: Text(
            widget.isSecret ? l10n.connectReauthAction : l10n.saveButton,
          ),
        ),
      ],
    );
  }
}
