import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../l10n/generated/app_localizations.dart';
import '../../api/base_url.dart';
import '../../api/models/capabilities.dart';
import '../../api/transport.dart';
import '../../auth/oauth_config.dart';
import '../../auth/oauth_flow.dart';
import '../../brand/brand_logo.dart';
import '../../brand/contours.dart';
import '../../brand/georeport_colors.dart';
import '../../connections/connection.dart';
import '../../connections/connection_manager.dart';
import '../../connections/http_allowed_provider.dart';
import '../../nav/privacy_policy.dart';
import '../../widgets/error_text.dart';
import 'saved_connections_list.dart';
import 'start_screen.dart';

/// Onboarding and instance switching: probe an instance from its URL, then
/// sign in with the browser (when the instance advertises a mobile OAuth
/// application) or with a pasted API key. Saved instances are offered first.
class ConnectScreen extends ConsumerStatefulWidget {
  const ConnectScreen({super.key});

  // Bounds on a whole step, not on one request. Dio already times out each
  // call; these exist because a step can also stall outside the network, in
  // platform secure storage, which blocks indefinitely on a device with a
  // broken keystore.
  //
  // Each is set above what the step can legitimately take, because failing a
  // working connection is worse than waiting. What they rule out is waiting
  // for ever.

  /// One request.
  static const probeTimeout = Duration(seconds: 60);

  /// Up to five requests (capabilities, credential check, settings, user,
  /// bundle) at up to 30s of receive time each, plus the secret write.
  static const apiKeyConnectTimeout = Duration(minutes: 3);

  /// The browser sign-in waits on a person, and [OAuthFlow.browserTimeout]
  /// already bounds that with a message about sign-in specifically. This is
  /// only a backstop for a stall elsewhere in the step, so it must stay above
  /// that inner bound and should never be the one to fire.
  static const oauthConnectTimeout = Duration(minutes: 10);

  @override
  ConsumerState<ConnectScreen> createState() => _ConnectScreenState();
}

class _ConnectScreenState extends ConsumerState<ConnectScreen> {
  final _urlController = TextEditingController();
  final _apiKeyController = TextEditingController();
  Capabilities? _probed;
  bool _busy = false;
  bool _showApiKey = false;
  String? _error;

  /// Whether the app is still opening the saved connection. When that works,
  /// the start screen stays until the home screen covers it.
  late bool _starting = ref.read(connectionManagerProvider).isLoading;

  /// Whether the start screen has been up long enough to be seen.
  bool _introDone = false;

  @override
  void dispose() {
    _urlController.dispose();
    _apiKeyController.dispose();
    super.dispose();
  }

  /// Runs a connect step with the busy flag, a bound, and a readable failure.
  ///
  /// [failureMessage] turns whatever went wrong into what the user reads.
  Future<void> _run(
    Future<void> Function() action, {
    required String Function(Object error) failureMessage,
    required String timeoutMessage,
    required Duration timeout,
  }) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action().timeout(
        timeout,
        onTimeout: () => throw TimeoutException(timeoutMessage),
      );
    } on TimeoutException catch (timeout) {
      if (mounted) {
        setState(() => _error = timeout.message ?? timeoutMessage);
      }
      // Catch everything: a malformed probe response surfaces as a TypeError
      // (an Error, not an Exception), and a silent no-op would strand the
      // user on an idle-looking screen.
      // ignore: avoid_catches_without_on_clauses
    } catch (error) {
      if (mounted) {
        setState(() => _error = failureMessage(error));
      }
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  /// Rejects an address that cannot be a URL or may not be used before any
  /// request is made, so a typo reads as an instruction rather than as a
  /// parser diagnostic.
  bool _rejectUnusableUrl(AppLocalizations l10n) {
    final address = _urlController.text;
    if (!isUsableBaseUrl(address)) {
      setState(() => _error = l10n.connectInvalidUrl);
      return true;
    }
    if (isPlainHttp(normalizeBaseUrl(address)) &&
        !ref.read(httpAllowedProvider)) {
      setState(() => _error = l10n.connectHttpsRequired);
      return true;
    }
    return false;
  }

  Future<void> _probe(AppLocalizations l10n) async {
    if (_rejectUnusableUrl(l10n)) {
      return;
    }
    await _run(
      () async {
        final capabilities = await ref
            .read(connectionManagerProvider.notifier)
            .probe(normalizeBaseUrl(_urlController.text));
        setState(() => _probed = capabilities);
      },
      failureMessage: (error) => l10n.connectFailed(errorText(l10n, error)),
      timeoutMessage: l10n.connectTimedOut,
      timeout: ConnectScreen.probeTimeout,
    );
  }

  Future<void> _signInWithOAuth(AppLocalizations l10n) async {
    if (_rejectUnusableUrl(l10n)) {
      return;
    }
    await _run(
      () async {
        await ref
            .read(connectionManagerProvider.notifier)
            .connectWithOAuth(
              baseUrl: normalizeBaseUrl(_urlController.text),
              capabilities: _probed!,
            );
      },
      failureMessage: (error) => l10n.connectFailed(errorText(l10n, error)),
      timeoutMessage: l10n.connectTimedOut,
      timeout: ConnectScreen.oauthConnectTimeout,
    );
  }

  Future<void> _connectWithApiKey(AppLocalizations l10n) async {
    if (_rejectUnusableUrl(l10n)) {
      return;
    }
    await _run(
      () async {
        await ref
            .read(connectionManagerProvider.notifier)
            .connectWithApiKey(
              baseUrl: normalizeBaseUrl(_urlController.text),
              apiKey: _apiKeyController.text.trim(),
            );
      },
      failureMessage: (error) => l10n.connectFailed(errorText(l10n, error)),
      timeoutMessage: l10n.connectTimedOut,
      timeout: ConnectScreen.apiKeyConnectTimeout,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    // All navigation into the app is state-driven: whenever a connection
    // becomes active (startup reconnect, sign-in, or switching), leave for
    // the issues screen.
    ref.listen(connectionManagerProvider, (previous, next) {
      if (next.value?.active != null && mounted && !_starting) {
        context.go('/home');
      }
    });
    final manager = ref.watch(connectionManagerProvider);
    final connections = manager.value?.connections ?? const [];

    if (_starting && _introDone) {
      if (manager.value?.active != null) {
        _goHomeFromStart(context);
      } else if (!manager.isLoading) {
        _starting = false;
      }
    }
    if (_starting || (manager.isLoading && connections.isEmpty)) {
      return StartScreen(onDone: () => setState(() => _introDone = true));
    }

    // Lower on a phone held sideways, so the form stays in view.
    final media = MediaQuery.of(context);
    final bannerHeight = media.size.height < 500 ? 140.0 : 268.0;
    return Scaffold(
      body: CustomScrollView(
        slivers: [
          // Scrolls away except for a dark strip behind the status bar, whose
          // icons are light.
          SliverAppBar(
            pinned: true,
            toolbarHeight: 0,
            expandedHeight: math.max(0, bannerHeight - media.padding.top),
            backgroundColor: GeoreportColors.pine,
            systemOverlayStyle: SystemUiOverlayStyle.light,
            flexibleSpace: const FlexibleSpaceBar(background: _Banner()),
          ),
          SliverToBoxAdapter(
            child: SafeArea(
              top: false,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 528),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: _buildContent(l10n, connections),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Leaves the start screen, unless something was opened on top of it
  /// meanwhile, such as the report form for a shared photo. Going home would
  /// close that, so it waits until the person comes back.
  void _goHomeFromStart(BuildContext context) {
    if (!(ModalRoute.isCurrentOf(context) ?? true)) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (context.mounted && (ModalRoute.of(context)?.isCurrent ?? true)) {
        context.go('/home');
      }
    });
  }

  Widget _buildContent(AppLocalizations l10n, List<Connection> connections) {
    final theme = Theme.of(context);
    final heading = theme.textTheme.titleSmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(l10n.homeTagline, style: theme.textTheme.bodyLarge),
        const SizedBox(height: 24),
        if (connections.isNotEmpty) ...[
          Text(l10n.connectSavedInstances, style: heading),
          const SizedBox(height: 8),
          SavedConnectionsList(connections: connections),
          const SizedBox(height: 24),
          Text(l10n.connectAddInstance, style: heading),
          const SizedBox(height: 12),
        ],
        _buildInstanceForm(l10n),
        if (_error case final String error) ...[
          const SizedBox(height: 16),
          Text(error, style: TextStyle(color: theme.colorScheme.error)),
        ],
        const SizedBox(height: 24),
        // Readable before signing in, and never in the way of the form.
        Center(
          child: TextButton(
            onPressed: () => openPrivacyPolicy(context),
            style: TextButton.styleFrom(
              foregroundColor: theme.colorScheme.onSurfaceVariant,
              textStyle: theme.textTheme.bodySmall,
            ),
            child: Text(l10n.privacyPolicy),
          ),
        ),
      ],
    );
  }

  Widget _buildInstanceForm(AppLocalizations l10n) {
    final probed = _probed;
    final oauthAvailable =
        probed != null &&
        oauthConfigFor(normalizeBaseUrl(_urlController.text), probed) != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _urlController,
          decoration: InputDecoration(
            labelText: l10n.connectInstanceUrlLabel,
            hintText: 'https://redmine.example.org',
          ),
          keyboardType: TextInputType.url,
          autocorrect: false,
          enabled: !_busy,
          // Rebuild on every edit: the Continue button's enabled state
          // follows the field, and an URL change invalidates a prior probe.
          onChanged: (_) => setState(() => _probed = null),
          onSubmitted: (_) {
            if (!_busy && _urlController.text.trim().isNotEmpty) {
              _probe(l10n);
            }
          },
        ),
        const SizedBox(height: 16),
        if (probed == null)
          FilledButton(
            onPressed: _busy || _urlController.text.trim().isEmpty
                ? null
                : () => _probe(l10n),
            child: _busy
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(l10n.connectContinueButton),
          )
        else ...[
          Card(
            child: ListTile(
              leading: const Icon(Icons.dns),
              title: Text(
                Uri.parse(normalizeBaseUrl(_urlController.text)).host,
              ),
              subtitle: Text(l10n.connectServerSummary(probed.redmineVersion)),
            ),
          ),
          const SizedBox(height: 8),
          if (oauthAvailable) ...[
            FilledButton.icon(
              onPressed: _busy ? null : () => _signInWithOAuth(l10n),
              icon: const Icon(Icons.open_in_browser),
              label: Text(l10n.connectSignInButton),
            ),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => setState(() => _showApiKey = !_showApiKey),
              child: Text(l10n.connectUseApiKeyInstead),
            ),
          ],
          if (!oauthAvailable || _showApiKey) ...[
            const SizedBox(height: 8),
            TextField(
              controller: _apiKeyController,
              decoration: InputDecoration(labelText: l10n.connectApiKeyLabel),
              obscureText: true,
              autocorrect: false,
              enabled: !_busy,
            ),
            const SizedBox(height: 8),
            (oauthAvailable ? OutlinedButton.new : FilledButton.new)(
              onPressed: _busy ? null : () => _connectWithApiKey(l10n),
              child: Text(l10n.connectButton),
            ),
          ],
        ],
      ],
    );
  }
}

/// The contour artwork with the name, up to the top edge of the screen.
class _Banner extends StatelessWidget {
  const _Banner();

  @override
  Widget build(BuildContext context) => const Stack(
    fit: StackFit.expand,
    children: [
      ContourArt(layout: ContourLayout.banner),
      SafeArea(
        bottom: false,
        minimum: EdgeInsets.all(24),
        child: Align(
          alignment: Alignment.bottomLeft,
          // Small enough to stay clear of the light green ring, on which white
          // is hard to read.
          child: Wordmark(height: 34, onArtwork: true, withKatakana: true),
        ),
      ),
    ],
  );
}
