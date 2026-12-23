import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:georeport/src/connections/connection_manager.dart';
import 'package:georeport/src/widgets/authed_image.dart';
import 'package:georeport/src/widgets/rich_text_body.dart';
import 'package:material_ui/material_ui.dart';

import '../helpers/fake_connection_manager.dart';
import '../helpers/scripted_adapter.dart';

void main() {
  group('attachmentUrl', () {
    String? resolve(String image, {String base = 'https://example.org/rm'}) =>
        attachmentUrl(base, Uri.parse(image))?.toString();

    test('accepts attachments of the instance', () {
      expect(
        resolve('/rm/attachments/download/9/a.jpg'),
        'https://example.org/rm/attachments/download/9/a.jpg',
      );
      expect(
        resolve('https://example.org/rm/attachments/thumbnail/9?size=200'),
        'https://example.org/rm/attachments/thumbnail/9?size=200',
      );
      expect(
        resolve('/attachments/9/a.jpg', base: 'https://example.org'),
        'https://example.org/attachments/9/a.jpg',
      );
    });

    test('refuses everything else', () {
      for (final image in [
        'https://other.example/rm/attachments/9/a.jpg',
        '//other.example/rm/attachments/9/a.jpg',
        'http://example.org/rm/attachments/9/a.jpg',
        'https://example.org:8443/rm/attachments/9/a.jpg',
        'https://example.org@other.example/rm/attachments/9/a.jpg',
        '/rm/attachments/../users/current.json',
        '/attachments/9/a.jpg',
        '/rm/users/current.json',
        'file:///rm/attachments/9/a.jpg',
        'resource:assets/a.png',
        'data:image/png;base64,AAAA',
        'a.jpg',
        '',
      ]) {
        expect(resolve(image), isNull, reason: 'for "$image"');
      }
    });
  });

  testWidgets('loads only the images that are attachments', (tester) async {
    final session = scriptedSession('a', [const ScriptedReply(404)]);
    await tester.pumpWidget(
      ProviderScope(
        retry: (_, _) => null,
        overrides: [
          connectionManagerProvider.overrideWith(
            () => FakeConnectionManager(session.connection),
          ),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Consumer(
              builder: (context, ref, _) =>
                  ref.watch(connectionManagerProvider).value == null
                  ? const SizedBox()
                  : const RichTextBody(
                      markdown: true,
                      text:
                          'Broken ![the fence](https://tracker.example/x.png) '
                          'and ![](file:///data/secret.png)\n\n'
                          '![photo](/attachments/download/9/a.jpg)',
                    ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();

    expect(find.byType(AuthedImage), findsOneWidget);
    expect(find.text('[the fence]'), findsOneWidget);
    expect(find.text('[secret.png]'), findsOneWidget);
    expect(find.byType(Image), findsNothing);

    // Let the image provider's grace period run out.
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(minutes: 3));
  });
}
