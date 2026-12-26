import 'package:flutter/widgets.dart';
import 'package:url_launcher/url_launcher.dart';

/// The published terms of use, in Japanese or otherwise in English.
Uri termsOfUseUrl(Locale locale) => Uri.parse(
  locale.languageCode == 'ja'
      ? 'https://georeport.org/terms/'
      : 'https://georeport.org/en/terms/',
);

/// Opens the terms of use in the browser, in the language of the app.
Future<bool> openTermsOfUse(BuildContext context) => launchUrl(
  termsOfUseUrl(Localizations.localeOf(context)),
  mode: LaunchMode.externalApplication,
);
