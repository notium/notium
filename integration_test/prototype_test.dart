// The real application on Linux: files, Git, keyring and SSH, without fakes.
// Run it with tool/run_prototype_test.sh, which isolates it from your own
// notes and keyring.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/main.dart' as app;

import '../test/ssh_server.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  final shots = Platform.environment['NOTIUM_SCREENSHOTS'];

  testWidgets('write a note, connect a service, find the note there', (
    tester,
  ) async {
    Future<void> waitFor(Finder finder) async {
      for (var i = 0; i < 150 && finder.evaluate().isEmpty; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }
      expect(finder, findsOneWidget);
      // Not pumpAndSettle: a progress indicator may be turning.
      await tester.pump(const Duration(milliseconds: 700));
    }

    Future<void> shoot(String name) async {
      if (shots == null) return;
      final boundary = tester.renderObject<RenderRepaintBoundary>(
        find.byType(RepaintBoundary).first,
      );
      final image = await boundary.toImage(pixelRatio: 2);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      File('$shots/$name.png').writeAsBytesSync(data!.buffer.asUint8List());
    }

    final server = await TestSshServer.start();
    addTearDown(server.dispose);

    await app.main();
    await waitFor(find.byType(TextButton)); // « Passer » / “Skip”
    await tester.tap(find.byType(TextButton));
    final editor = find.byKey(const Key('editor-text'));
    await waitFor(editor);

    await tester.enterText(editor, '# Courses\n- pain\n- café #maison');
    await tester.pump();
    await shoot('1-editor');
    final area = tester.getRect(find.byKey(const Key('editor-area')));
    await tester.tapAt(Offset(area.center.dx, area.bottom - 20));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const Key('editor-save')));
    await waitFor(find.byKey(const Key('notes-new')));
    expect(find.textContaining('café'), findsOneWidget);
    await shoot('2-notes');

    await tester.tap(find.byType(DrawerButton));
    await waitFor(find.byKey(const Key('drawer-setup-sync')));
    await tester.tap(find.byKey(const Key('drawer-setup-sync')));
    final key = find.byKey(const Key('sync-public-key'));
    await waitFor(key);
    server.authorize(tester.widget<SelectableText>(key).data!);
    await tester.enterText(
      find.byKey(const Key('sync-address')),
      server.address,
    );
    await tester.pump();
    await shoot('3-sync-setup');
    await tester.tap(find.byKey(const Key('sync-connect')));
    await waitFor(find.byKey(const Key('notes-sync')));
    await shoot('4-synced');

    final files = TestSshServer.git([
      '-C',
      server.repository,
      'ls-tree',
      '--name-only',
      'main',
    ]);
    expect(files, matches(RegExp(r'^\d{8}_\d{6}_\d{6}\.md$')));
    expect(
      TestSshServer.git(['-C', server.repository, 'show', 'main:$files']),
      '# Courses\n- pain\n- café #maison',
    );
  });
}
