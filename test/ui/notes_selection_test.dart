// Sélection de plusieurs notes à supprimer ou à déplacer depuis la liste des
// notes, d'un tag ou d'un dossier (S05, S07, S09, S17). Demandé par Bertrand le
// 18/12/2026 (supprimer) et le 22/12/2026 (déplacer).
import 'package:flutter/gestures.dart' show kSecondaryMouseButton;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/ui/screens/editor_screen.dart';
import 'package:notium/ui/screens/notes_list_screen.dart';

import 'helpers.dart';

const _notes = [
  ('a.md', 'Note A #maison'),
  ('b.md', 'Note B'),
  ('c.md', 'Note C #maison'),
];

Finder _card(String path) => find.byKey(ValueKey('note-card-$path'));

Set<String> _paths(List<dynamic> notes) => {for (final n in notes) n.path};

Future<void> _confirm(WidgetTester tester) async {
  await tester.tap(find.byKey(const Key('notes-delete-selected')));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('notes-confirm-delete')));
  await tester.pumpAndSettle();
}

/// Sélectionne [paths], puis ouvre le choix du dossier.
Future<void> _openMove(WidgetTester tester, List<String> paths) async {
  await tester.longPress(_card(paths.first));
  await tester.pumpAndSettle();
  for (final path in paths.skip(1)) {
    await tester.tap(_card(path));
    await tester.pumpAndSettle();
  }
  await tester.tap(find.byKey(const Key('notes-move-selected')));
  await tester.pumpAndSettle();
}

Future<void> _pick(WidgetTester tester, String folder) async {
  await tester.tap(find.byKey(ValueKey('pick-folder-$folder')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('appui long puis tap : supprimer plusieurs notes', (
    tester,
  ) async {
    final notes = await pumpScreen(
      tester,
      const NotesListScreen(),
      notes: _notes,
    );
    await tester.longPress(_card('a.md'));
    await tester.pumpAndSettle();
    expect(find.text(fr.notesSelected(1)), findsOneWidget);
    // En sélection, pas de création de note.
    expect(find.byKey(const Key('notes-new')), findsNothing);

    // Un tap sélectionne au lieu d'ouvrir.
    await tester.tap(_card('b.md'));
    await tester.pumpAndSettle();
    expect(find.byType(EditorScreen), findsNothing);
    expect(find.text(fr.notesSelected(2)), findsOneWidget);

    await tester.tap(find.byKey(const Key('notes-delete-selected')));
    await tester.pumpAndSettle();
    expect(find.text(fr.notesDeleteConfirm(2)), findsOneWidget);
    await tester.tap(find.byKey(const Key('notes-confirm-delete')));
    await tester.pumpAndSettle();

    expect(_paths(notes.notes), {'c.md'});
    expect(_paths(notes.trash), {'a.md', 'b.md'});
    expect(find.text(fr.notesMovedToTrash(2)), findsOneWidget);
    expect(find.text(fr.notesTitle), findsOneWidget); // Sélection terminée.
  });

  testWidgets('annuler la confirmation ne supprime rien', (tester) async {
    final notes = await pumpScreen(
      tester,
      const NotesListScreen(),
      notes: _notes,
    );
    await tester.longPress(_card('a.md'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('notes-delete-selected')));
    await tester.pumpAndSettle();
    await tester.tap(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextButton),
      ),
    );
    await tester.pumpAndSettle();
    expect(notes.notes, hasLength(3));
    expect(find.text(fr.notesSelected(1)), findsOneWidget);
  });

  testWidgets('clic droit sur PC sélectionne ; un second clic désélectionne', (
    tester,
  ) async {
    await pumpScreen(tester, const NotesListScreen(), notes: _notes);
    await tester.tap(_card('a.md'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    await tester.tap(_card('c.md'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(find.text(fr.notesSelected(2)), findsOneWidget);
    await tester.tap(_card('c.md'), buttons: kSecondaryMouseButton);
    await tester.pumpAndSettle();
    expect(find.text(fr.notesSelected(1)), findsOneWidget);
  });

  testWidgets('la croix annule la sélection', (tester) async {
    await pumpScreen(tester, const NotesListScreen(), notes: _notes);
    await tester.longPress(_card('b.md'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('notes-cancel-selection')));
    await tester.pumpAndSettle();
    expect(find.text(fr.notesTitle), findsOneWidget);
    expect(find.byKey(const Key('notes-new')), findsOneWidget);
  });

  testWidgets('les notes d\'un tag se suppriment de la même façon', (
    tester,
  ) async {
    final notes = await pumpScreen(
      tester,
      const NotesListScreen(tag: 'maison'),
      notes: _notes,
    );
    expect(_card('b.md'), findsNothing);
    await tester.longPress(_card('a.md'));
    await tester.pumpAndSettle();
    await tester.tap(_card('c.md'));
    await tester.pumpAndSettle();
    await _confirm(tester);
    expect(_paths(notes.notes), {'b.md'});
    expect(_paths(notes.trash), {'a.md', 'c.md'});
  });

  testWidgets('un échec est signalé et garde la sélection', (tester) async {
    final notes = await pumpScreen(
      tester,
      const NotesListScreen(),
      notes: _notes,
    );
    notes.failing = true;
    await tester.longPress(_card('a.md'));
    await tester.pumpAndSettle();
    await _confirm(tester);
    expect(find.text(fr.notesDeleteFailed), findsOneWidget);
    expect(find.text(fr.notesSelected(1)), findsOneWidget);
    expect(notes.notes, hasLength(3));
  });

  group('déplacer la sélection (demande du 22/12/2026)', () {
    testWidgets('l\'icône est juste à gauche de la corbeille', (tester) async {
      await pumpScreen(tester, const NotesListScreen(), notes: _notes);
      expect(find.byKey(const Key('notes-move-selected')), findsNothing);
      await tester.longPress(_card('a.md'));
      await tester.pumpAndSettle();
      final move = tester.getRect(find.byKey(const Key('notes-move-selected')));
      final delete = tester.getRect(
        find.byKey(const Key('notes-delete-selected')),
      );
      expect(move.right, lessThanOrEqualTo(delete.left));
      expect(move.center.dy, delete.center.dy);
      expect(find.byTooltip(fr.editorMoveNote), findsOneWidget);
    });

    testWidgets('plusieurs notes vont dans le dossier choisi', (tester) async {
      final notes = await pumpScreen(
        tester,
        const NotesListScreen(),
        notes: _notes,
      );
      notes.folders = ['Perso', 'Travail'];
      await _openMove(tester, ['a.md', 'b.md']);
      await _pick(tester, 'Travail');

      expect(_paths(notes.notes), {'Travail/a.md', 'Travail/b.md', 'c.md'});
      expect(find.text(fr.notesMoved(2, 'Travail')), findsOneWidget);
      expect(find.text(fr.notesTitle), findsOneWidget); // Sélection terminée.
    });

    testWidgets('depuis un dossier, vers la racine', (tester) async {
      final notes = await pumpScreen(
        tester,
        const NotesListScreen(folder: 'Travail'),
        notes: [('Travail/a.md', 'A'), ('Travail/b.md', 'B')],
      );
      notes.folders = ['Travail'];
      await _openMove(tester, ['Travail/a.md']);
      // Le dossier commun des notes est signalé.
      expect(find.byIcon(Icons.folder_open), findsOneWidget);
      await _pick(tester, '');

      expect(_paths(notes.notes), {'a.md', 'Travail/b.md'});
      expect(find.text(fr.notesMoved(1, fr.foldersRoot)), findsOneWidget);
      expect(_card('a.md'), findsNothing);
      expect(_card('Travail/b.md'), findsOneWidget);
    });

    testWidgets('notes de dossiers différents : aucun dossier signalé, seules '
        'celles à déplacer comptent', (tester) async {
      final notes = await pumpScreen(
        tester,
        const NotesListScreen(),
        notes: [('Travail/a.md', 'A'), ('b.md', 'B')],
      );
      notes.folders = ['Travail'];
      await _openMove(tester, ['Travail/a.md', 'b.md']);
      expect(find.byIcon(Icons.folder_open), findsNothing);
      await _pick(tester, 'Travail');

      expect(_paths(notes.notes), {'Travail/a.md', 'Travail/b.md'});
      expect(notes.folderActions, ['déplacer b.md Travail/b.md']);
      expect(find.text(fr.notesMoved(1, 'Travail')), findsOneWidget);
      expect(find.text(fr.notesTitle), findsOneWidget);
    });

    testWidgets('annuler, ou choisir le même dossier, garde la sélection', (
      tester,
    ) async {
      final notes = await pumpScreen(
        tester,
        const NotesListScreen(),
        notes: _notes,
      );
      await _openMove(tester, ['a.md']);
      await tester.tapAt(const Offset(5, 5)); // Hors de la fenêtre.
      await tester.pumpAndSettle();
      expect(find.text(fr.notesSelected(1)), findsOneWidget);

      await tester.tap(find.byKey(const Key('notes-move-selected')));
      await tester.pumpAndSettle();
      await _pick(tester, '');
      expect(find.text(fr.notesSelected(1)), findsOneWidget);
      expect(notes.folderActions, isEmpty);
    });

    testWidgets('un échec est signalé et garde la sélection', (tester) async {
      final notes = await pumpScreen(
        tester,
        const NotesListScreen(),
        notes: _notes,
      );
      notes
        ..folders = ['Travail']
        ..failing = true;
      await _openMove(tester, ['a.md', 'b.md']);
      await _pick(tester, 'Travail');
      expect(find.text(fr.notesMoveFailed), findsOneWidget);
      expect(find.text(fr.notesSelected(2)), findsOneWidget);
      expect(_paths(notes.notes), {'a.md', 'b.md', 'c.md'});
    });
  });
}
