// The real application on Linux: files, Git, keyring and SSH, without fakes.
// Run it with tool/run_prototype_test.sh, which isolates it from your own
// notes and keyring.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/app/notes_controller.dart';
import 'package:notium/core/git/git2dart_engine.dart';
import 'package:notium/core/git/git_engine.dart';
import 'package:notium/core/ssh/ssh_address.dart';
import 'package:notium/core/ssh/ssh_key.dart';
import 'package:notium/main.dart' as app;
import 'package:path_provider/path_provider.dart';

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

    // A list (S04), saved and then pushed by the automatic sync.
    await tester.tap(find.byKey(const Key('notes-new-checklist')));
    await waitFor(find.byKey(const Key('checklist-title')));
    await tester.enterText(find.byKey(const Key('checklist-title')), 'Marché');
    await tester.enterText(find.byKey(const Key('checklist-task-0')), 'Pommes');
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.enterText(find.byKey(const Key('checklist-task-1')), 'Poires');
    await tester.tap(find.byKey(const Key('checklist-check-0')));
    await tester.pump(const Duration(milliseconds: 500));
    await shoot('5-checklist');
    // The bars are hidden while typing; a tap below the tasks shows them.
    final tasks = tester.getRect(find.byKey(const Key('checklist-tasks')));
    await tester.tapAt(Offset(tasks.center.dx, tasks.bottom - 20));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const Key('checklist-save')));
    await waitFor(find.byKey(const Key('notes-new')));
    await shoot('6-notes-with-list');

    List<String> remoteFiles() => TestSshServer.git([
      '-C',
      server.repository,
      'ls-tree',
      '--name-only',
      'main',
    ]).split('\n');
    for (var i = 0; i < 100 && remoteFiles().length < 2; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final list = remoteFiles().singleWhere((f) => f != files);
    expect(
      TestSshServer.git(['-C', server.repository, 'show', 'main:$list']),
      '---\ntype: Checklist\ntitle: Marché\n---\n- [x] Pommes\n- [ ] Poires',
    );

    // The trash (S16): delete the list, select it, restore it.
    await tester.tap(find.textContaining('Marché'));
    await waitFor(find.byKey(const Key('checklist-delete')));
    await tester.tap(find.byKey(const Key('checklist-title')));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(find.byKey(const Key('checklist-delete')));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byType(FilledButton));
    await waitFor(find.byKey(const Key('notes-new')));
    expect(find.textContaining('Marché'), findsNothing);
    await tester.tap(find.byType(DrawerButton));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byIcon(Icons.delete_outline).last);
    final trashed = find.byKey(ValueKey('trash-$list'));
    await waitFor(trashed);
    await tester.longPress(trashed);
    await waitFor(find.byKey(const Key('trash-restore')));
    await shoot('7-trash-selection');
    await tester.tap(find.byKey(const Key('trash-restore')));
    await tester.pump(const Duration(milliseconds: 700));
    expect(trashed, findsNothing);
    final root = notesDirectory(await getApplicationSupportDirectory());
    expect(
      File('${root.path}/$list').readAsStringSync(),
      '---\ntype: Checklist\ntitle: Marché\n---\n- [x] Pommes\n- [ ] Poires',
    );

    // Several notes deleted at once from the notes list (S05).
    await tester.tap(find.byType(DrawerButton));
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byIcon(Icons.notes));
    final card = find.byKey(ValueKey('note-card-$list'));
    await waitFor(card);
    await tester.longPress(card);
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(ValueKey('note-card-$files')));
    await waitFor(find.byKey(const Key('notes-delete-selected')));
    await shoot('8-notes-selection');
    await tester.tap(find.byKey(const Key('notes-delete-selected')));
    await waitFor(find.byKey(const Key('notes-confirm-delete')));
    await tester.tap(find.byKey(const Key('notes-confirm-delete')));
    await waitFor(find.byKey(const Key('notes-new')));
    expect(card, findsNothing);
    expect(File('${root.path}/.trash/$list').existsSync(), isTrue);
    expect(File('${root.path}/.trash/$files').existsSync(), isTrue);

    /// Typing hides the bars; a tap under the text shows them again.
    Future<void> showBars() async {
      final area = tester.getRect(find.byKey(const Key('editor-area')));
      await tester.tapAt(Offset(area.center.dx, area.bottom - 20));
      await tester.pump(const Duration(seconds: 1));
    }

    // A conflict (S14, asked by Bertrand on 18/12/2026): the same note
    // changed here and on another device; look at both, keep both.
    await tester.tap(find.byKey(const Key('notes-new')));
    await waitFor(editor);
    await tester.enterText(editor, 'Conflit\nbase');
    await tester.pump();
    await showBars();
    await tester.tap(find.byKey(const Key('editor-save')));
    await waitFor(find.byKey(const Key('notes-new')));
    bool isNew(String f) => f.endsWith('.md') && f != files && f != list;
    for (var i = 0; i < 100 && !remoteFiles().any(isNew); i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final note = remoteFiles().singleWhere(isNew);

    final other = Directory.systemTemp.createTempSync('notium_other');
    addTearDown(() => other.deleteSync(recursive: true));
    final otherKeys = await generateEd25519KeyPair();
    server.authorize(otherKeys.publicKey);
    final otherRemote = SyncRemote(
      address: SshAddress.tryParse(server.address)!,
      keys: otherKeys,
    );
    final device = Git2dartEngine(other.path);
    await device.init();
    expect((await device.sync(otherRemote)).outcome, SyncOutcome.pulled);

    // First an automatic merge without conflict, as on Bertrand's phone: it
    // used to make « Apply » fail (bug of 18/12/2026).
    File('${other.path}/autre.md').writeAsStringSync('Autre');
    await device.commit(['autre.md'], message: 'autre.md');
    expect((await device.sync(otherRemote)).outcome, SyncOutcome.pushed);
    await tester.tap(find.byKey(const Key('notes-new')));
    await waitFor(editor);
    await tester.enterText(editor, 'Fusion');
    await tester.pump();
    await showBars();
    await tester.tap(find.byKey(const Key('editor-save')));
    await waitFor(find.byKey(const Key('notes-new')));
    for (var i = 0; i < 100 && !remoteFiles().contains('autre.md'); i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    for (var i = 0; i < 100 && remoteFiles().length < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.textContaining('Autre'), findsOneWidget);
    expect((await device.sync(otherRemote)).outcome, SyncOutcome.pulled);

    File('${other.path}/$note').writeAsStringSync('Conflit\nautre appareil');
    await device.commit([note], message: note);
    expect((await device.sync(otherRemote)).outcome, SyncOutcome.pushed);

    await tester.tap(find.byKey(ValueKey('note-card-$note')));
    await waitFor(editor);
    await tester.enterText(editor, 'Conflit\ncet appareil');
    await tester.pump();
    await showBars();
    await tester.tap(find.byKey(const Key('editor-save')));
    await waitFor(find.byIcon(Icons.sync_problem));
    await tester.pump(const Duration(seconds: 2));
    await shoot('9-conflict-icon');
    await tester.tap(find.byKey(const Key('notes-sync')));
    await waitFor(find.byKey(ValueKey('conflict-$note')));
    await shoot('10-conflicts');
    await tester.tap(find.byKey(ValueKey('conflict-$note')));
    await waitFor(find.byKey(const Key('conflict-show-remote')));
    expect(find.text('cet appareil'), findsOneWidget);
    await shoot('11-conflict-local');
    await tester.tap(find.byKey(const Key('conflict-show-remote')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('autre appareil'), findsOneWidget);
    await shoot('12-conflict-remote');
    await tester.tap(find.byKey(const Key('conflict-keep-both')));
    await waitFor(find.byKey(const Key('conflict-apply')));
    await tester.tap(find.byKey(const Key('conflict-apply')));
    await waitFor(find.byKey(const Key('notes-new')));

    final copy = note.replaceFirst('.md', '_1.md');
    for (var i = 0; i < 100 && !remoteFiles().contains(copy); i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    String remoteText(String file) =>
        TestSshServer.git(['-C', server.repository, 'show', 'main:$file']);
    expect(remoteText(note), 'Conflit\ncet appareil');
    expect(remoteText(copy), 'Conflit\nautre appareil');
    expect(find.byKey(ValueKey('note-card-$copy')), findsOneWidget);
    await shoot('13-both-kept');
    expect((await device.sync(otherRemote)).outcome, SyncOutcome.pulled);
    expect(
      File('${other.path}/$copy').readAsStringSync(),
      'Conflit\nautre appareil',
    );
  });
}
