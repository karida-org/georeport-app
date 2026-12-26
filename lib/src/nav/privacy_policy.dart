import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

/// The published privacy policy, in Japanese or otherwise in English.
Uri privacyPolicyUrl(Locale locale) => Uri.parse(
  locale.languageCode == 'ja'
      ? 'https://georeport.org/privacy/'
      : 'https://georeport.org/en/privacy/',
);

/// Opens the privacy policy in the browser, in the language of the app.
Future<bool> openPrivacyPolicy(BuildContext context) => launchUrl(
  privacyPolicyUrl(Localizations.localeOf(context)),
  mode: LaunchMode.externalApplication,
);
