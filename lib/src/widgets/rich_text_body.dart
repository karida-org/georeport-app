import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../connections/active_client.dart';
import 'authed_image.dart';

/// Renders Redmine-authored text: Markdown when the instance formats in
/// CommonMark, plain selectable text otherwise (rendering Textile as
/// Markdown would be wrong, so it is shown as-is).
///
/// Anyone who can write on the instance can name an image in it. Only the
/// instance's own attachments are loaded; for anything else the description
/// is shown, because fetching it would tell a third party who reads the
/// issue, when, and from where.
class RichTextBody extends ConsumerWidget {
  const RichTextBody({required this.text, required this.markdown, super.key});

  final String text;
  final bool markdown;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!markdown) {
      return SelectableText(text);
    }
    final baseUrl = ref.watch(activeClientProvider).baseUrl;
    return MarkdownBody(
      data: text,
      selectable: true,
      imageBuilder: (uri, title, alt) {
        final attachment = attachmentUrl(baseUrl, uri);
        if (attachment != null) {
          return AuthedImage(
            urlOrPath: attachment.toString(),
            fit: BoxFit.contain,
          );
        }
        return Text('[${_describe(uri, title, alt)}]');
      },
    );
  }

  static String _describe(Uri uri, String? title, String? alt) => [
    alt,
    title,
    uri.pathSegments.lastOrNull,
    uri.host,
  ].nonNulls.firstWhere((text) => text.isNotEmpty, orElse: () => '…');
}

/// [image] as an absolute address when it is an attachment of the instance
/// at [baseUrl], otherwise null.
@visibleForTesting
Uri? attachmentUrl(String baseUrl, Uri image) {
  final base = Uri.parse(baseUrl);
  final target = base.resolveUri(image);
  final sameOrigin =
      target.scheme == base.scheme &&
      target.host == base.host &&
      target.port == base.port;
  return sameOrigin && target.path.startsWith('${base.path}/attachments/')
      ? target
      : null;
}
