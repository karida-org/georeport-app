import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

const supportAddress = 'support@georeport.org';

/// An email to the makers of the app. [footer] goes below the space for the
/// message. Built by hand because [Uri] writes spaces in a query as `+`, which
/// mail apps show as they are.
Uri supportMailUrl({required String subject, required String footer}) {
  final body = '\r\n\r\n\r\n$footer';
  return Uri.parse(
    'mailto:$supportAddress'
    '?subject=${Uri.encodeComponent(subject)}'
    '&body=${Uri.encodeComponent(body)}',
  );
}

/// Opens the mail app with a new email. False when there is no mail app.
Future<bool> openSupportMail({
  required String subject,
  required String footer,
}) async {
  try {
    return await launchUrl(
      supportMailUrl(subject: subject, footer: footer),
      mode: LaunchMode.externalApplication,
    );
  } on PlatformException {
    return false;
  }
}
