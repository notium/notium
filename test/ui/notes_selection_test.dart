// Sélection de plusieurs notes à supprimer depuis la liste des notes et la
// liste d'un tag (S05, S09, S17). Demandé par Bertrand le 18/12/2026.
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
}
