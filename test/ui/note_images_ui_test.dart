// Demandes de Bertrand du 18/12/2026 : retirer « Signaler un problème » du
// menu ; gérer les images dans la saisie d'une note (§8.3).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/app/image_picking.dart';
import 'package:notium/ui/screens/editor_screen.dart';
import 'package:notium/ui/screens/notes_list_screen.dart';

import '../fakes.dart';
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

/// Choix d'image qui change au cours du test.
class _SwitchPicking implements ImagePicking {
  _SwitchPicking(this.current);

  final ImagePicking Function() current;

  @override
  bool get hasCamera => current().hasCamera;

  @override
  Future<File?> pick({required bool camera}) => current().pick(camera: camera);
}

/// Passe l'application en arrière-plan, ce qui enregistre la note, puis la
/// remet au premier plan.
Future<void> _hideAndShow(WidgetTester tester) async {
  for (final state in const [
    AppLifecycleState.inactive,
    AppLifecycleState.hidden,
    AppLifecycleState.inactive,
    AppLifecycleState.resumed,
  ]) {
    tester.binding.handleAppLifecycleStateChanged(state);
  }
  await tester.pumpAndSettle();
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

  testWidgets('CA-8.3-15, bug du 22/12/2026 : une image retirée du texte avant '
      'd\'enregistrer d\'autres changements n\'est pas gardée', (tester) async {
    final picking = _FakePicking(file: File('/tmp/a.png'));
    final notes = await pumpScreen(
      tester,
      EditorScreen(initialText: 'Texte', imagePicking: picking),
    );
    await _tapAddImage(tester);
    await tester.enterText(_text, 'Texte changé');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(notes.notes.single.text, 'Texte changé');
    expect(notes.savedImages, isEmpty, reason: 'pas dans le commit');
    expect(notes.discardedImages, ['.notium_img/2026/12/18/a.png']);
  });

  testWidgets(
    'CA-8.3-15, bug du 22/12/2026 : de deux images ajoutées, seule celle '
    'retirée du texte est supprimée, même avec une espace dans le nom',
    (tester) async {
      const kept = '![Image]({{notium_img}}/2026/12/18/ma photo.png)\n';
      var picking = _FakePicking(file: File('/tmp/ma photo.png'));
      final notes = await pumpScreen(
        tester,
        EditorScreen(
          initialText: 'Texte',
          imagePicking: _SwitchPicking(() => picking),
        ),
      );
      await _tapAddImage(tester);
      picking = _FakePicking(file: File('/tmp/b.png'));
      await _tapAddImage(tester);
      expect(notes.addedImages, hasLength(2));
      await tester.enterText(_text, 'Texte\n$kept');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(notes.savedImages, ['.notium_img/2026/12/18/ma photo.png']);
      expect(notes.discardedImages, ['.notium_img/2026/12/18/b.png']);
    },
  );

  testWidgets(
    'CA-8.3-15, bug du 22/12/2026 : une image retirée, puis remise après un '
    'passage en arrière-plan, est gardée',
    (tester) async {
      final picking = _FakePicking(file: File('/tmp/a.png'));
      final notes = await pumpScreen(
        tester,
        EditorScreen(initialText: 'Texte', imagePicking: picking),
      );
      await _tapAddImage(tester);
      final withImage = _fieldText(tester);
      await tester.enterText(_text, 'Texte changé');
      await _hideAndShow(tester);
      expect(notes.notes.single.text, 'Texte changé');
      expect(notes.savedImages, isEmpty);
      expect(notes.discardedImages, isEmpty, reason: 'la note est ouverte');

      await tester.enterText(_text, withImage);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(notes.savedImages, ['.notium_img/2026/12/18/a.png']);
      expect(notes.discardedImages, isEmpty);
    },
  );

  group('CA-8.3-16 (demande du 22/12/2026) : fichier retiré d\'une note déjà '
      'enregistrée', () {
    const image = '.notium_img/2026/12/18/a.png';
    const voice = '.notium_voice/2026/12/18/v.ogg';
    const text =
        'Texte\n![Image]({{notium_img}}/2026/12/18/a.png)\n'
        '{{Voice}}({{notium_voice}}/2026/12/18/v.ogg)\n';

    Future<FakeNotesController> open(WidgetTester tester) => pumpScreen(
      tester,
      const EditorScreen(path: 'n.md', initialText: text),
      notes: [('n.md', text)],
    );

    testWidgets('supprimé avec l\'enregistrement, à la fermeture', (
      tester,
    ) async {
      final notes = await open(tester);
      await tester.enterText(_text, 'Texte');
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(notes.removedFiles, [image, voice]);
      expect(notes.deletedFiles, isEmpty, reason: 'un seul commit');
    });

    testWidgets('gardé tant que la note est ouverte, puis supprimé à la '
        'fermeture', (tester) async {
      final notes = await open(tester);
      await tester.enterText(_text, 'Texte');
      await _hideAndShow(tester);
      expect(notes.notes.single.text, 'Texte');
      expect(notes.removedFiles, isEmpty);
      expect(notes.deletedFiles, isEmpty);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(notes.deletedFiles, [image, voice]);
    });

    testWidgets('remis dans le texte avant la fermeture : gardé', (
      tester,
    ) async {
      final notes = await open(tester);
      await tester.enterText(_text, 'Texte');
      await _hideAndShow(tester);
      await tester.enterText(_text, text);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(notes.removedFiles, isEmpty);
      expect(notes.deletedFiles, isEmpty);
    });

    testWidgets('modifications annulées : gardé', (tester) async {
      final notes = await open(tester);
      await tester.enterText(_text, 'Texte');
      await tapBelowEditorText(tester);
      await tester.tap(find.byKey(const Key('editor-menu')));
      await tester.pumpAndSettle();
      await tester.tap(find.text(fr.editorUndoChanges));
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(notes.removedFiles, isEmpty);
      expect(notes.deletedFiles, isEmpty);
    });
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
