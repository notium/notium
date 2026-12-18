// Demandes de Bertrand du 18/12/2026 : retirer « Signaler un problème » du
// menu ; gérer les images dans la saisie d'une note (§8.3).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/app/image_picking.dart';
import 'package:notium/ui/screens/editor_screen.dart';
import 'package:notium/ui/screens/notes_list_screen.dart';

import 'helpers.dart';

class _FakePicking implements ImagePicking {
  _FakePicking({this.hasCamera = false, this.file});

  @override
  final bool hasCamera;
  final File? file;
  final calls = <bool>[];

  @override
  Future<File?> pick({required bool camera}) async {
    calls.add(camera);
    return file;
  }
}

final _text = find.byKey(const Key('editor-text'));
String _fieldText(WidgetTester tester) =>
    tester.widget<TextField>(_text).controller!.text;

Future<void> _tapAddImage(WidgetTester tester) async {
  await tapBelowEditorText(tester);
  await tester.tap(find.byTooltip(fr.editorAddImage));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('le menu latéral ne propose plus « Signaler un problème »', (
    tester,
  ) async {
    await pumpScreen(tester, const NotesListScreen());
    tester.firstState<ScaffoldState>(find.byType(Scaffold)).openDrawer();
    await tester.pumpAndSettle();
    expect(find.text(fr.settingsTitle), findsOneWidget);
    expect(find.byIcon(Icons.bug_report_outlined), findsNothing);
    expect(find.textContaining('Signaler'), findsNothing);
  });

  testWidgets('sur PC : l\'image choisie est ajoutée en fin de note', (
    tester,
  ) async {
    final picking = _FakePicking(file: File('/tmp/vacances.jpg'));
    final notes = await pumpScreen(
      tester,
      EditorScreen(initialText: 'Souvenir', imagePicking: picking),
    );
    await _tapAddImage(tester);
    expect(picking.calls, [false], reason: 'pas d\'appareil photo sur PC');
    expect(
      _fieldText(tester),
      'Souvenir\n![Image]({{notium_img}}/2026/12/18/vacances.jpg)\n',
    );

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(notes.savedImages, ['.notium_img/2026/12/18/vacances.jpg']);
    expect(notes.discardedImages, isEmpty);
  });

  testWidgets('sur Android : appareil photo ou galerie', (tester) async {
    final picking = _FakePicking(hasCamera: true, file: File('/tmp/photo.jpg'));
    await pumpScreen(tester, EditorScreen(imagePicking: picking));
    await _tapAddImage(tester);
    expect(find.text(fr.editorImageCamera), findsOneWidget);
    expect(find.text(fr.editorImageGallery), findsOneWidget);
    await tester.tap(find.text(fr.editorImageCamera));
    await tester.pumpAndSettle();
    expect(picking.calls, [true]);
    expect(
      _fieldText(tester),
      '![Image]({{notium_img}}/2026/12/18/photo.jpg)\n',
      reason: 'note vide : la ligne seule',
    );
  });

  testWidgets('choix annulé : rien ne change', (tester) async {
    final picking = _FakePicking();
    final notes = await pumpScreen(
      tester,
      EditorScreen(initialText: 'Texte', imagePicking: picking),
    );
    await _tapAddImage(tester);
    expect(_fieldText(tester), 'Texte');
    expect(notes.addedImages, isEmpty);
  });

  testWidgets('annuler les modifications retire l\'image ajoutée', (
    tester,
  ) async {
    final picking = _FakePicking(file: File('/tmp/a.png'));
    final notes = await pumpScreen(
      tester,
      EditorScreen(path: 'n.md', initialText: 'Texte', imagePicking: picking),
      notes: [('n.md', 'Texte')],
    );
    await _tapAddImage(tester);
    await tapBelowEditorText(tester);
    await tester.tap(find.byKey(const Key('editor-menu')));
    await tester.pumpAndSettle();
    await tester.tap(find.text(fr.editorUndoChanges));
    await tester.pumpAndSettle();
    expect(_fieldText(tester), 'Texte');
    expect(notes.discardedImages, ['.notium_img/2026/12/18/a.png']);
  });

  group('mode lecture', () {
    late Directory root;
    setUp(() => root = Directory.systemTemp.createTempSync('notium_ui_img'));
    tearDown(() => root.deleteSync(recursive: true));

    Future<void> openReadMode(WidgetTester tester, String text) async {
      final notes = await pumpScreen(
        tester,
        EditorScreen(path: 'dossier/n.md', initialText: text),
      );
      notes.imageRoot = root;
      await tapBelowEditorText(tester);
      await tester.tap(find.byKey(const Key('editor-toggle-mode')));
      await tester.pumpAndSettle();
    }

    testWidgets('CA-8.3-2 : l\'image avec le mot-clé est affichée', (
      tester,
    ) async {
      final file = File('${root.path}/.notium_img/2026/12/a.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync([0]);
      await openReadMode(
        tester,
        'Avant\n![Image]({{notium_img}}/2026/12/a.png)\n',
      );
      expect(find.byKey(ValueKey('note-image-${file.path}')), findsOneWidget);
      expect(find.text(fr.imageNotFound), findsNothing);
    });

    testWidgets('image absente : un repère à la place', (tester) async {
      await openReadMode(
        tester,
        '![Image]({{notium_img}}/2026/12/absente.png)',
      );
      expect(find.text(fr.imageNotFound), findsOneWidget);
    });
  });
}
