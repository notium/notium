// Liste des notes (S05), menu latéral (S10).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/ui/screens/editor_screen.dart';
import 'package:notium/ui/screens/notes_list_screen.dart';
import 'package:notium/ui/screens/tags_screen.dart';

import 'helpers.dart';

void main() {
  testWidgets('liste vide : message d\'encouragement', (tester) async {
    await pumpScreen(tester, const NotesListScreen());
    expect(find.text(fr.notesEmpty), findsOneWidget);
  });

  testWidgets('CA-S05-2 : pas de bouton de synchronisation sans distant', (
    tester,
  ) async {
    await pumpScreen(tester, const NotesListScreen());
    expect(find.byKey(const Key('notes-sync')), findsNothing);
    await pumpScreen(tester, const NotesListScreen(), syncConfigured: true);
    expect(find.byKey(const Key('notes-sync')), findsOneWidget);
  });

  testWidgets('+ ouvre une nouvelle note ; ✕ revient à la liste', (
    tester,
  ) async {
    await pumpScreen(tester, const NotesListScreen());
    await tester.tap(find.byKey(const Key('notes-new')));
    await tester.pumpAndSettle();
    expect(find.byType(EditorScreen), findsOneWidget);

    // Les barres sont masquées : on les affiche d'abord.
    await tapBelowEditorText(tester);
    await tester.tap(find.byKey(const Key('editor-close')));
    await tester.pumpAndSettle();
    expect(find.byType(NotesListScreen), findsOneWidget);
  });

  testWidgets('CA-S10-1 : l\'entrée de configuration suit l\'état du distant', (
    tester,
  ) async {
    await pumpScreen(tester, const NotesListScreen());
    await tester.tap(
      find.byTooltip(
        MaterialLocalizations.of(tester.element(find.byType(NotesListScreen)))
            .openAppDrawerTooltip,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('drawer-setup-sync')), findsOneWidget);

    await pumpScreen(tester, const NotesListScreen(), syncConfigured: true);
    await tester.tap(
      find.byTooltip(
        MaterialLocalizations.of(tester.element(find.byType(NotesListScreen)))
            .openAppDrawerTooltip,
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('drawer-setup-sync')), findsNothing);
  });

  testWidgets('le menu latéral mène aux tags', (tester) async {
    await pumpScreen(tester, const NotesListScreen());
    await tester.tap(
      find.byTooltip(
        MaterialLocalizations.of(tester.element(find.byType(NotesListScreen)))
            .openAppDrawerTooltip,
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text(fr.tagsTitle));
    await tester.pumpAndSettle();
    expect(find.byType(TagsScreen), findsOneWidget);
  });
}
