// Bugs signalés le 17/12/2026 :
// - les tags des notes n'apparaissaient pas dans la liste des tags (S09) ;
// - le mode lecture ne rendait pas le Markdown (S03) ; depuis le 19/12/2026,
//   le Markdown est rendu en direct dans l'éditeur (façon Typora).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/ui/screens/editor_screen.dart';
import 'package:notium/ui/screens/notes_list_screen.dart';
import 'package:notium/ui/screens/tags_screen.dart';

import 'helpers.dart';

void main() {
  group('tags', () {
    final notes = [
      ('a.md', 'Liste #Courses et #urgent'),
      ('b.md', 'Penser au pain #courses'),
      ('c.md', '# Titre, pas un tag'),
    ];

    testWidgets('les tags des notes apparaissent, avec leur nombre', (
      tester,
    ) async {
      final controller = await pumpScreen(
        tester,
        const TagsScreen(),
        notes: notes,
      );
      expect(controller.tags, {'courses': 2, 'urgent': 1});
      expect(find.text('#courses'), findsOneWidget);
      expect(find.text('#urgent'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
      expect(find.text(fr.tagsEmpty), findsNothing);
    });

    testWidgets('un tap ouvre les notes de ce tag', (tester) async {
      await pumpScreen(tester, const TagsScreen(), notes: notes);
      await tester.tap(find.text('#urgent'));
      await tester.pumpAndSettle();
      expect(find.byType(NotesListScreen), findsOneWidget);
      expect(find.text('Liste #Courses et #urgent'), findsOneWidget);
      expect(find.text('Penser au pain #courses'), findsNothing);
    });

    testWidgets('un tag ajouté dans une note apparaît', (tester) async {
      final controller = await pumpScreen(tester, const TagsScreen());
      expect(find.text(fr.tagsEmpty), findsOneWidget);
      await controller.save('Nouvelle idée #projet');
      await tester.pumpAndSettle();
      expect(find.text('#projet'), findsOneWidget);
    });

    testWidgets('une note mise à la corbeille retire ses tags', (tester) async {
      final controller = await pumpScreen(
        tester,
        const TagsScreen(),
        notes: [('a.md', 'seule #note')],
      );
      await controller.moveToTrash('a.md');
      await tester.pumpAndSettle();
      expect(find.text('#note'), findsNothing);
      expect(find.text(fr.tagsEmpty), findsOneWidget);
    });
  });

  group('rendu Markdown en direct (demande du 19/12/2026)', () {
    const source =
        '# Titre\n\nDu **gras**, de l\'*italique* et du `code`.\n\n- un\n- deux\n';

    /// Ouvre la note ; le curseur part en fin de note, sur la ligne vide.
    Future<void> openNote(WidgetTester tester) async {
      await pumpScreen(tester, const EditorScreen(initialText: source));
      await tapBelowEditorText(tester);
    }

    testWidgets('le texte est rendu, sans les marques Markdown', (
      tester,
    ) async {
      await openNote(tester);
      final shown = editorShownText(tester);
      expect(shown, contains('Titre'));
      expect(shown, contains('gras'));
      expect(shown, isNot(contains('# Titre')));
      expect(shown, isNot(contains('**')));
      expect(shown, isNot(contains('`')));
      expect('•'.allMatches(shown).length, 2);
    });

    testWidgets('titre en grand, gras et code dans leur style', (tester) async {
      await openNote(tester);
      TextStyle styleOf(String text) => editorStyleOf(tester, text);
      final body = styleOf('Du ');
      expect(styleOf('Titre').fontSize, greaterThan(body.fontSize!));
      expect(styleOf('gras').fontWeight, FontWeight.bold);
      expect(styleOf('italique').fontStyle, FontStyle.italic);
      expect(styleOf('code').fontFamily, 'AppCode');
      // Thème sombre : le texte reste clair.
      for (final text in ['Du ', 'Titre', 'gras', 'code']) {
        expect(
          (styleOf(text).color ?? Colors.white).computeLuminance(),
          greaterThan(0.5),
          reason: '« $text » doit être clair sur fond sombre',
        );
      }
    });

    testWidgets('le texte source est intact : seul l\'affichage change', (
      tester,
    ) async {
      await openNote(tester);
      final field = tester.widget<TextField>(
        find.byKey(const Key('editor-text')),
      );
      expect(field.controller!.text, source);
    });
  });
}
