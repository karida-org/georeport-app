import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../l10n/generated/app_localizations.dart';
import 'features/location/location_sharing.dart';
import 'features/welcome/welcome_gate.dart';
import 'router.dart';
import 'share/share_intake.dart';
import 'theme.dart';
import 'time/timer_notification_sync.dart';

class GeoreportApp extends ConsumerWidget {
  const GeoreportApp({super.key, this.locale});

  /// Forces a locale instead of following the device setting. Used in tests.
  final Locale? locale;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Keeps the share intake alive for the whole app (images shared from
    // other apps open the capture flow whenever a session is ready) without
    // rebuilding the MaterialApp on its state changes.
    ref.listen(shareIntakeProvider, (previous, next) {});
    // Mirrors running timers into the ongoing notification for the whole
    // app lifetime; a void provider, so this never rebuilds anything.
    ref.watch(timerNotificationSyncProvider);
    // Publishes the location while sharing is on and the app is in use.
    ref.watch(locationSharingProvider);
    return MaterialApp.router(
      onGenerateTitle: (context) => AppLocalizations.of(context).appTitle,
      locale: locale,
      // The generated list carries the framework's old Material strings; the
      // widgets now come from material_ui, which has delegates of its own.
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      theme: georeportLightTheme,
      darkTheme: georeportDarkTheme,
      routerConfig: router,
      // flutter_markdown_plus and maplibre still build on the framework's own
      // Material library and would otherwise fall back to its default theme.
      // Remove this once both have moved to material_ui.
      builder: (context, child) =>
          // ignore: deprecated_member_use
          MaterialUiCompatibilityBridge(child: WelcomeGate(child: child!)),
    );
  }
}
