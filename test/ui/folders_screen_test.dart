// Gestion des dossiers (S07), demandée par Bertrand le 18/12/2026 : l'écran
// Dossiers, la liste des notes d'un dossier et le déplacement d'une note.
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/ui/screens/checklist_editor_screen.dart';
import 'package:notium/ui/screens/editor_screen.dart';
import 'package:notium/ui/screens/folders_screen.dart';
import 'package:notium/ui/screens/notes_list_screen.dart';

import '../fakes.dart';
import 'helpers.dart';

Finder _folder(String folder) => find.byKey(ValueKey('folder-$folder'));

Future<FakeNotesController> _pump(
  WidgetTester tester, {
  List<String> folders = const ['Perso', 'Travail', 'Travail/Projets'],
  List<(String, String)> notes = const [
    ('a.md', 'Note racine'),
    ('Travail/b.md', 'Note travail'),
    ('Travail/c.md', 'Autre note travail'),
    ('Travail/Projets/d.md', 'Note projet'),
  ],
}) async {
  final controller = await pumpScreen(
    tester,
    const FoldersScreen(),
    notes: notes,
  );
  for (final folder in folders) {
    await controller.createFolder(folder);
  }
  controller.folderActions.clear();
  await tester.pumpAndSettle();
  return controller;
}

Future<void> _menu(WidgetTester tester, String folder, String action) async {
  await tester.tap(find.byKey(ValueKey('folder-menu-$folder')));
  await tester.pumpAndSettle();
  await tester.tap(find.text(action).last);
  await tester.pumpAndSettle();
}

Future<void> _typeName(WidgetTester tester, String name) async {
  await tester.enterText(find.byKey(const Key('folder-name-field')), name);
  await tester.tap(find.byKey(const Key('folder-name-confirm')));
  await tester.pumpAndSettle();
}

/// Affiche les barres masquées par la saisie (B-04), puis valide.
Future<void> _saveEditor(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tapBelowEditorText(tester);
  await tester.tap(find.byKey(const Key('editor-save')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('sans dossier, l\'écran le dit', (tester) async {
    await _pump(tester, folders: const []);
    expect(find.text(fr.foldersEmpty), findsOneWidget);
  });

  testWidgets('l\'arbre se déplie et montre le nombre de notes de chaque '
      'dossier', (tester) async {
    await _pump(tester);
    expect(_folder('Perso'), findsOneWidget);
    expect(_folder('Travail'), findsOneWidget);
    // Replié au départ.
    expect(_folder('Travail/Projets'), findsNothing);
    expect(
      find.descendant(of: _folder('Travail'), matching: find.text('2')),
      findsOneWidget,
    );
    // Perso n'a pas de sous-dossier : pas de bouton pour déplier.
    expect(find.byKey(const ValueKey('folder-expand-Perso')), findsNothing);

    await tester.tap(find.byKey(const ValueKey('folder-expand-Travail')));
    await tester.pumpAndSettle();
    expect(_folder('Travail/Projets'), findsOneWidget);
    expect(find.text('Projets'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('folder-expand-Travail')));
    await tester.pumpAndSettle();
    expect(_folder('Travail/Projets'), findsNothing);
  });

  testWidgets('le bouton + crée un dossier', (tester) async {
    final notes = await _pump(tester);
    await tester.tap(find.byKey(const Key('folders-new')));
    await tester.pumpAndSettle();
    expect(find.text(fr.foldersNew), findsWidgets);
    await _typeName(tester, '  Recettes ');
    expect(notes.folderActions, ['créer Recettes']);
    expect(_folder('Recettes'), findsOneWidget);
  });

  testWidgets('un nom invalide ou déjà pris est refusé dans le dialogue', (
    tester,
  ) async {
    final notes = await _pump(tester);
    await tester.tap(find.byKey(const Key('folders-new')));
    await tester.pumpAndSettle();

    await _typeName(tester, 'a/b');
    expect(find.text(fr.foldersNameInvalid), findsOneWidget);
    await _typeName(tester, '.cache');
    expect(find.text(fr.foldersNameInvalid), findsOneWidget);
    await _typeName(tester, 'travail');
    expect(find.text(fr.foldersNameTaken), findsOneWidget);
    expect(notes.folderActions, isEmpty);

    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('folder-name-field')), findsNothing);
    expect(notes.folderActions, isEmpty);
  });

  testWidgets('le menu d\'un dossier crée un sous-dossier et le montre', (
    tester,
  ) async {
    final notes = await _pump(tester);
    await _menu(tester, 'Perso', fr.foldersNewSubfolder);
    await _typeName(tester, 'Santé');
    expect(notes.folderActions, ['créer Perso/Santé']);
    expect(_folder('Perso/Santé'), findsOneWidget);
  });

  testWidgets('le menu d\'un dossier le renomme, sous-dossiers compris', (
    tester,
  ) async {
    final notes = await _pump(tester);
    await tester.tap(find.byKey(const ValueKey('folder-expand-Travail')));
    await tester.pumpAndSettle();
    await _menu(tester, 'Travail', fr.foldersRename);
    // Le nom actuel est proposé.
    expect(find.text('Travail'), findsWidgets);
    await _typeName(tester, 'Boulot');

    expect(notes.folderActions, ['renommer Travail Boulot']);
    expect(notes.folders, ['Boulot', 'Boulot/Projets', 'Perso']);
    // Le dossier reste déplié sous son nouveau nom.
    expect(_folder('Boulot/Projets'), findsOneWidget);
  });

  testWidgets('garder le même nom ne renomme rien', (tester) async {
    final notes = await _pump(tester);
    await _menu(tester, 'Perso', fr.foldersRename);
    await _typeName(tester, 'Perso');
    expect(notes.folderActions, isEmpty);
  });

  testWidgets('CA-S07-2 : supprimer un dossier, après confirmation, met ses '
      'notes à la corbeille', (tester) async {
    final notes = await _pump(tester);
    await _menu(tester, 'Travail', fr.foldersDelete);
    expect(find.text(fr.foldersDeleteConfirm(1)), findsOneWidget);
    expect(find.text(fr.foldersDeleteDetail), findsOneWidget);
    await tester.tap(find.byKey(const Key('folders-confirm-delete')));
    await tester.pumpAndSettle();

    expect(notes.folderActions, ['supprimer Travail']);
    expect(notes.folders, ['Perso']);
    expect(notes.trash.map((n) => n.path).toSet(), {
      'Travail/b.md',
      'Travail/c.md',
      'Travail/Projets/d.md',
    });
    expect(find.text(fr.foldersDeleted(1)), findsOneWidget);
  });

  testWidgets('annuler la suppression ne touche à rien', (tester) async {
    final notes = await _pump(tester);
    await _menu(tester, 'Travail', fr.foldersDelete);
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(notes.folderActions, isEmpty);
    expect(_folder('Travail'), findsOneWidget);
  });

  testWidgets('appui long : sélectionner plusieurs dossiers et les supprimer '
      'en une fois', (tester) async {
    final notes = await _pump(tester);
    await tester.longPress(_folder('Perso'));
    await tester.pumpAndSettle();
    expect(find.text(fr.foldersSelected(1)), findsOneWidget);
    expect(find.byKey(const Key('folders-new')), findsNothing);

    // En sélection, un tap sélectionne au lieu d'ouvrir.
    await tester.tap(_folder('Travail'));
    await tester.pumpAndSettle();
    expect(find.byType(NotesListScreen), findsNothing);
    expect(find.text(fr.foldersSelected(2)), findsOneWidget);

    await tester.tap(find.byKey(const Key('folders-delete-selected')));
    await tester.pumpAndSettle();
    expect(find.text(fr.foldersDeleteConfirm(2)), findsOneWidget);
    await tester.tap(find.byKey(const Key('folders-confirm-delete')));
    await tester.pumpAndSettle();

    expect(notes.folderActions, hasLength(1), reason: 'une seule action');
    expect(notes.folders, isEmpty);
    expect(find.text(fr.foldersTitle), findsOneWidget);
  });

  testWidgets('clic droit sur PC : sélectionne, et la croix annule', (
    tester,
  ) async {
    await _pump(tester);
    await tester.tap(_folder('Perso'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(find.text(fr.foldersSelected(1)), findsOneWidget);
    await tester.tap(find.byKey(const Key('folders-cancel-selection')));
    await tester.pumpAndSettle();
    expect(find.text(fr.foldersTitle), findsOneWidget);
  });

  testWidgets('une suppression impossible ouvre un dialogue d\'erreur', (
    tester,
  ) async {
    final notes = await _pump(tester);
    notes.failing = true;
    await _menu(tester, 'Perso', fr.foldersDelete);
    await tester.tap(find.byKey(const Key('folders-confirm-delete')));
    await tester.pumpAndSettle();
    expect(find.text(fr.foldersDeleteFailed), findsOneWidget);
  });

  testWidgets('un renommage impossible ouvre un dialogue d\'erreur', (
    tester,
  ) async {
    final notes = await _pump(tester);
    notes.failing = true;
    await _menu(tester, 'Perso', fr.foldersRename);
    await _typeName(tester, 'Privé');
    expect(find.text(fr.foldersRenameFailed), findsOneWidget);
  });

  group('notes d\'un dossier', () {
    testWidgets('un tap ouvre les notes du dossier seulement, sans ses '
        'sous-dossiers', (tester) async {
      await _pump(tester);
      await tester.tap(_folder('Travail'));
      await tester.pumpAndSettle();

      expect(find.byType(NotesListScreen), findsOneWidget);
      expect(find.widgetWithText(AppBar, 'Travail'), findsOneWidget);
      expect(find.byKey(const ValueKey('note-card-Travail/b.md')), findsOne);
      expect(find.byKey(const ValueKey('note-card-Travail/c.md')), findsOne);
      expect(find.byKey(const ValueKey('note-card-a.md')), findsNothing);
      expect(
        find.byKey(const ValueKey('note-card-Travail/Projets/d.md')),
        findsNothing,
      );
    });

    testWidgets('un dossier sans note le dit', (tester) async {
      await _pump(tester);
      await tester.tap(_folder('Perso'));
      await tester.pumpAndSettle();
      expect(find.text(fr.folderNotesEmpty), findsOneWidget);
    });

    testWidgets('une nouvelle note y est créée', (tester) async {
      final notes = await _pump(tester);
      await tester.tap(_folder('Perso'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('notes-new')));
      await tester.pumpAndSettle();
      expect(find.byType(EditorScreen), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Dans Perso');
      await _saveEditor(tester);

      expect(notes.notes.first.path, 'Perso/note-5.md');
      expect(find.byKey(const ValueKey('note-card-Perso/note-5.md')), findsOne);
    });

    testWidgets('une nouvelle liste de tâches y est créée', (tester) async {
      await _pump(tester);
      await tester.tap(_folder('Perso'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('notes-new-checklist')));
      await tester.pumpAndSettle();
      final editor = tester.widget<ChecklistEditorScreen>(
        find.byType(ChecklistEditorScreen),
      );
      expect(editor.folder, 'Perso');
    });
  });

  group('déplacer une note depuis la saisie', () {
    Future<FakeNotesController> pumpEditor(
      WidgetTester tester, {
      String? path,
      String folder = '',
    }) async {
      final notes = await pumpScreen(
        tester,
        EditorScreen(path: path, initialText: 'Texte', folder: folder),
        notes: [if (path != null) (path, 'Texte')],
      );
      await notes.createFolder('Travail');
      await notes.createFolder('Travail/Projets');
      notes.folderActions.clear();
      await tester.pumpAndSettle();
      // Les barres sont masquées à l'ouverture (B-01).
      await tester.tap(find.byType(TextField));
      await tester.pumpAndSettle();
      return notes;
    }

    Future<void> moveTo(WidgetTester tester, String folder) async {
      await tester.tap(find.byKey(const Key('editor-move')));
      await tester.pumpAndSettle();
      expect(find.text(fr.editorMoveTitle), findsOneWidget);
      await tester.tap(find.byKey(ValueKey('pick-folder-$folder')));
      await tester.pumpAndSettle();
    }

    testWidgets('une note enregistrée change de dossier, puis s\'enregistre '
        'à sa nouvelle place', (tester) async {
      final notes = await pumpEditor(tester, path: 'a.md');
      await moveTo(tester, 'Travail/Projets');
      expect(notes.folderActions, ['déplacer a.md Travail/Projets/a.md']);
      expect(find.text(fr.editorMoved('Projets')), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'Texte modifié');
      await _saveEditor(tester);
      expect(notes.notes.map((n) => (n.path, n.text)), [
        ('Travail/Projets/a.md', 'Texte modifié'),
      ]);
    });

    testWidgets('vers la racine', (tester) async {
      final notes = await pumpEditor(tester, path: 'Travail/a.md');
      await moveTo(tester, '');
      expect(notes.folderActions, ['déplacer Travail/a.md a.md']);
      expect(find.text(fr.editorMoved(fr.foldersRoot)), findsOneWidget);
    });

    testWidgets('choisir le dossier actuel ne déplace rien', (tester) async {
      final notes = await pumpEditor(tester, path: 'Travail/a.md');
      await moveTo(tester, 'Travail');
      expect(notes.folderActions, isEmpty);
    });

    testWidgets('une note pas encore enregistrée est créée dans le dossier '
        'choisi', (tester) async {
      final notes = await pumpEditor(tester);
      await moveTo(tester, 'Travail');
      expect(notes.folderActions, isEmpty);
      await tester.enterText(find.byType(TextField), 'Nouvelle');
      await _saveEditor(tester);
      expect(notes.notes.single.path, 'Travail/note-1.md');
    });

    testWidgets('un échec du déplacement est signalé', (tester) async {
      final notes = await pumpEditor(tester, path: 'a.md');
      notes.failing = true;
      await moveTo(tester, 'Travail');
      expect(find.text(fr.editorMoveFailed), findsOneWidget);
    });
  });
}
