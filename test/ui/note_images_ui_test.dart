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

  testWidgets('sur PC : curseur en fin de note, l\'image choisie y est '
      'ajoutée', (tester) async {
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

  group('bug du 22/12/2026 : l\'image arrive toujours en fin de note', () {
    const image = '![Image]({{notium_img}}/2026/12/18/a.png)';

    /// Ajoute une image à la note [text], avec la sélection [selection].
    Future<TextEditingController> addImageAt(
      WidgetTester tester,
      String text,
      TextSelection selection,
    ) async {
      final picking = _FakePicking(file: File('/tmp/a.png'));
      await pumpScreen(
        tester,
        EditorScreen(initialText: text, imagePicking: picking),
      );
      await tapBelowEditorText(tester); // Affiche les barres.
      final controller = tester.widget<TextField>(_text).controller!;
      controller.selection = selection;
      await tester.pump();
      await tester.tap(find.byTooltip(fr.editorAddImage));
      await tester.pumpAndSettle();
      return controller;
    }

    testWidgets('CA-8.3-1 : elle va à l\'emplacement du curseur, qui passe '
        'à la ligne suivante', (tester) async {
      final controller = await addImageAt(
        tester,
        'Avant\nAprès\nFin',
        const TextSelection.collapsed(offset: 5),
      );
      expect(controller.text, 'Avant\n$image\nAprès\nFin');
      expect(
        controller.selection,
        TextSelection.collapsed(offset: 'Avant\n$image\n'.length),
      );
    });

    testWidgets(
      'CA-8.3-14 : au milieu d\'un mot, elle est seule sur sa ligne',
      (tester) async {
        final controller = await addImageAt(
          tester,
          'Bonjour',
          const TextSelection.collapsed(offset: 3),
        );
        expect(controller.text, 'Bon\n$image\njour');
      },
    );

    testWidgets('texte sélectionné : il est gardé, l\'image va après', (
      tester,
    ) async {
      final controller = await addImageAt(
        tester,
        'un deux trois',
        const TextSelection(baseOffset: 7, extentOffset: 3),
      );
      expect(controller.text, 'un deux\n$image\n trois');
    });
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

  group('rendu en direct (demande du 19/12/2026)', () {
    late Directory root;
    setUp(() => root = Directory.systemTemp.createTempSync('notium_ui_img'));
    tearDown(() => root.deleteSync(recursive: true));

    /// Ouvre la note ; le curseur part en fin de note, hors de la ligne de
    /// l'image.
    Future<void> openNote(WidgetTester tester, String text) async {
      final notes = await pumpScreen(
        tester,
        EditorScreen(path: 'dossier/n.md', initialText: text),
      );
      notes.imageRoot = root;
      await tapBelowEditorText(tester);
    }

    testWidgets('CA-8.3-2 : l\'image avec le mot-clé est affichée', (
      tester,
    ) async {
      final file = File('${root.path}/.notium_img/2026/12/a.png')
        ..createSync(recursive: true)
        ..writeAsBytesSync([0]);
      await openNote(tester, 'Avant\n![Image]({{notium_img}}/2026/12/a.png)\n');
      expect(find.byKey(ValueKey('note-image-${file.path}')), findsOneWidget);
      expect(find.text(fr.imageNotFound), findsNothing);
    });

    testWidgets('image absente : un repère à la place', (tester) async {
      await openNote(tester, '![Image]({{notium_img}}/2026/12/absente.png)\n');
      expect(find.text(fr.imageNotFound), findsOneWidget);
    });
  });
}
