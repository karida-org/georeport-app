import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../api/transport.dart';
import '../../connections/connection_manager.dart';
import '../../connections/http_allowed_provider.dart';

/// Shown while a connection saved with http works offline because its server
/// has not answered over https yet. A firewall that drops the https port
/// looks the same as having no network, so the user has to hear of it here.
class NeedsHttpsCard extends ConsumerWidget {
  const NeedsHttpsCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final address = ref.watch(
      connectionManagerProvider.select(
        (state) => state.value?.active?.connection.baseUrl,
      ),
    );
    if (address == null ||
        !isPlainHttp(address) ||
        ref.watch(httpAllowedProvider)) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    return Card(
      color: scheme.tertiaryContainer,
      child: ListTile(
        iconColor: scheme.onTertiaryContainer,
        textColor: scheme.onTertiaryContainer,
        leading: const Icon(Icons.lock_open),
        title: Text(AppLocalizations.of(context).homeNeedsHttps),
      ),
    );
  }
}
