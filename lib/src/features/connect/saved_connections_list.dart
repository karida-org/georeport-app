import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../api/transport.dart';
import '../../capture/queue/upload_queue.dart';
import '../../connections/connection.dart';
import '../../connections/connection_manager.dart';
import '../../connections/http_allowed_provider.dart';
import '../../time/timers_notifier.dart';
import '../../time/unanswered_time_entry_store.dart';
import '../../widgets/error_text.dart';
import 'text_prompt_dialog.dart';

enum _ConnectionAction { rename, changeAddress, reauthenticate, remove }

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
    final needsHttps =
        isPlainHttp(connection.baseUrl) && !ref.watch(httpAllowedProvider);
    return Card(
      child: ListTile(
        leading: Icon(
          connection.authKind == ConnectionAuthKind.oauth
              ? Icons.account_circle
              : Icons.key,
        ),
        title: Text(connection.label),
        subtitle: Text(
          needsHttps
              ? '${connection.baseUrl}\n${l10n.connectSavedWithoutHttps}'
              : connection.baseUrl,
        ),
        trailing: PopupMenuButton<_ConnectionAction>(
          onSelected: (action) => switch (action) {
            _ConnectionAction.rename => _rename(context, ref),
            _ConnectionAction.changeAddress => _changeAddress(context, ref),
            _ConnectionAction.reauthenticate => _reauthenticate(context, ref),
            _ConnectionAction.remove => _remove(context, ref),
          },
          itemBuilder: (context) => [
            PopupMenuItem(
              value: _ConnectionAction.rename,
              child: Text(l10n.connectRenameAction),
            ),
            PopupMenuItem(
              value: _ConnectionAction.changeAddress,
              child: Text(l10n.connectChangeAddressAction),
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
      final needsAddress = error is HttpsNotOfferedException;
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.connectFailed(errorText(l10n, error))),
          action: SnackBarAction(
            label: needsAddress
                ? l10n.connectChangeAddressAction
                : l10n.connectReauthAction,
            onPressed: () {
              if (context.mounted) {
                needsAddress
                    ? _changeAddress(context, ref)
                    : _reauthenticate(context, ref);
              }
            },
          ),
        ),
      );
    }
  }

  /// The server may offer https under another name or port. Signing in there
  /// keeps the connection, and with it the reports that are still unsent.
  Future<void> _changeAddress(BuildContext context, WidgetRef ref) async {
    final address = await showDialog<String>(
      context: context,
      builder: (context) =>
          TextPromptDialog.address(initial: withHttps(connection.baseUrl)),
    );
    if (address != null && context.mounted) {
      await _reauthenticate(context, ref, newAddress: address);
    }
  }

  Future<void> _reauthenticate(
    BuildContext context,
    WidgetRef ref, {
    String? newAddress,
  }) async {
    final l10n = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.of(context);
    final manager = ref.read(connectionManagerProvider.notifier);
    try {
      if (connection.authKind == ConnectionAuthKind.oauth) {
        await manager.reauthenticateOAuth(
          connection.id,
          newAddress: newAddress,
        );
      } else {
        final apiKey = await _promptApiKey(context, l10n);
        if (apiKey == null || apiKey.isEmpty) {
          return;
        }
        await manager.reauthenticateApiKey(
          connection.id,
          apiKey,
          newAddress: newAddress,
        );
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
      builder: (context) => const TextPromptDialog.apiKey(),
    );
  }

  Future<void> _rename(BuildContext context, WidgetRef ref) async {
    final label = await showDialog<String>(
      context: context,
      builder: (context) => TextPromptDialog.rename(initial: connection.label),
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
    final timeEntries = await _unansweredTimeEntries(ref);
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
            if (timeEntries > 0) l10n.connectRemoveTimeEntries(timeEntries),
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
      debugPrint('Could not remove a connection: $error');
      messenger.showSnackBar(
        SnackBar(content: Text(l10n.connectRemoveFailed(l10n.errorStorage))),
      );
    }
  }

  Future<int> _unansweredTimeEntries(WidgetRef ref) async {
    try {
      final store = await ref.read(unansweredTimeEntryStoreProvider.future);
      final entries = await store.list();
      return entries.where((e) => e.connectionId == connection.id).length;
      // Like below: it must not stand in the way.
      // ignore: avoid_catches_without_on_clauses
    } catch (_) {
      return 0;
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
