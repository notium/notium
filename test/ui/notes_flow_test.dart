// Écrire, retrouver, chercher, supprimer une note ; relier un service (S13).
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/ui/screens/editor_screen.dart';
import 'package:notium/ui/screens/notes_list_screen.dart';
import 'package:notium/ui/screens/sync_manual_screen.dart';

import 'helpers.dart';

final _text = find.byKey(const Key('editor-text'));

void main() {
  testWidgets('CA-S03-7 : une note quittée est enregistrée et listée', (
    tester,
  ) async {
    await pumpScreen(tester, const EditorScreen());
    await tester.enterText(_text, '# Courses\npain');
    await tester.pumpAndSettle();
    await tapBelowEditorText(tester);
    await tester.tap(find.byKey(const Key('editor-save')));
    await tester.pumpAndSettle();
    expect(find.byType(NotesListScreen), findsOneWidget);
    expect(find.text('Courses\npain'), findsOneWidget);
  });

  testWidgets('CA-S03-7 : le retour système enregistre ; une note vide non', (
    tester,
  ) async {
    final notes = await pumpScreen(tester, const EditorScreen());
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.byType(NotesListScreen), findsOneWidget);
    expect(notes.notes, isEmpty);

    await tester.tap(find.byKey(const Key('notes-new')));
    await tester.pumpAndSettle();
    await tester.enterText(_text, 'idée');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(notes.notes.single.text, 'idée');
  });

  testWidgets('CA-S03-10 : arrière-plan, une seule note enregistrée', (
    tester,
  ) async {
    final notes = await pumpScreen(tester, const EditorScreen());
    Future<void> background() async {
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pumpAndSettle();
    }

    await tester.enterText(_text, 'un');
    await background();
    await tester.enterText(_text, 'deux');
    await background();
    expect(notes.notes.single.text, 'deux');
  });

  testWidgets('CA-S03-11 : échec, message, texte copié, éditeur ouvert', (
    tester,
  ) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    final notes = await pumpScreen(tester, const EditorScreen());
    notes.failing = true;
    await tester.enterText(_text, 'important');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(copied, 'important');
    expect(find.text(fr.editorSaveFailed), findsOneWidget);
    expect(find.byType(EditorScreen), findsOneWidget);
  });

  testWidgets('ouvrir une note puis la supprimer', (tester) async {
    final notes = await pumpScreen(
      tester,
      const NotesListScreen(),
      notes: [('a.md', 'à jeter'), ('b.md', 'à garder')],
    );
    await tester.tap(find.text('à jeter'));
    await tester.pumpAndSettle();
    await tapBelowEditorText(tester);
    await tester.tap(find.byTooltip(fr.editorDelete));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, fr.editorDelete));
    await tester.pumpAndSettle();
    expect(notes.notes.map((n) => n.path), ['b.md']);
    expect(find.byType(NotesListScreen), findsOneWidget);
  });

  testWidgets('CA-S06-1 et CA-S06-3 : recherche par sous-chaîne, partout', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      const NotesListScreen(),
      notes: [('dossier/a.md', 'xAbCx'), ('b.md', 'autre')],
    );
    await tester.tap(find.byTooltip(fr.search));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('notes-search-field')), 'abc');
    await tester.pumpAndSettle();
    expect(find.text('xAbCx'), findsOneWidget);
    expect(find.text('autre'), findsNothing);
  });

  testWidgets('CA-S13-1, CA-S12-1 : adresse refusée, clé publique seule', (
    tester,
  ) async {
    await pumpScreen(tester, const SyncManualScreen());
    expect(find.textContaining('ssh-ed25519 '), findsOneWidget);
    expect(find.textContaining('PRIVATE'), findsNothing);
    await tester.enterText(
      find.byKey(const Key('sync-address')),
      'https://github.com/moi/notes.git',
    );
    await tester.ensureVisible(find.byKey(const Key('sync-connect')));
    await tester.tap(find.byKey(const Key('sync-connect')));
    await tester.pumpAndSettle();
    expect(find.text(fr.syncAddressInvalid), findsOneWidget);
  });
}
