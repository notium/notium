// Bugs signalés le 17/12/2026 :
// - les tags des notes n'apparaissaient pas dans la liste des tags (S09) ;
// - le mode lecture ne rendait pas le Markdown (S03).
// flutter_markdown_plus construit ses textes avec le Material du SDK.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as sdk show SelectableText;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/ui/screens/editor_screen.dart';
import 'package:notium/ui/screens/notes_list_screen.dart';
import 'package:notium/ui/screens/tags_screen.dart';

import 'helpers.dart';

/// Racines de texte affichées : textes sélectionnables du rendu Markdown
/// (SelectableText du SDK) et textes simples (puces).
List<InlineSpan> _roots(WidgetTester tester) => [
  for (final t in tester.widgetList<sdk.SelectableText>(
    find.byType(sdk.SelectableText),
  ))
    ?t.textSpan,
  for (final r in tester.widgetList<RichText>(find.byType(RichText))) r.text,
];

String _shownText(WidgetTester tester) =>
    _roots(tester).map((s) => s.toPlainText()).join('\n');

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

  group('rendu Markdown du mode lecture', () {
    const source =
        '# Titre\n\nDu **gras**, de l\'*italique* et du `code`.\n\n- un\n- deux\n';

    Future<void> openReadMode(WidgetTester tester) async {
      await pumpScreen(tester, const EditorScreen(initialText: source));
      await tapBelowEditorText(tester);
      await tester.tap(find.byKey(const Key('editor-toggle-mode')));
      await tester.pumpAndSettle();
    }

    testWidgets('le texte est rendu, sans les marques Markdown', (
      tester,
    ) async {
      await openReadMode(tester);
      expect(find.byType(MarkdownBody), findsOneWidget);
      final shown = _shownText(tester);
      expect(shown, contains('Titre'));
      expect(shown, contains('gras'));
      expect(shown, isNot(contains('# Titre')));
      expect(shown, isNot(contains('**')));
      expect(shown, isNot(contains('`')));
      expect(find.text('•'), findsNWidgets(2));
    });

    testWidgets('titre en grand, gras et code dans leur style', (tester) async {
      await openReadMode(tester);
      final spans = <TextSpan>[];
      for (final root in _roots(tester)) {
        root.visitChildren((s) {
          if (s is TextSpan) spans.add(s);
          return true;
        });
      }
      TextStyle styleOf(String text) =>
          spans.firstWhere((s) => s.text == text).style!;
      final body = styleOf('Du ');
      expect(styleOf('Titre').fontSize, greaterThan(body.fontSize!));
      expect(styleOf('gras').fontWeight, FontWeight.bold);
      expect(styleOf('italique').fontStyle, FontStyle.italic);
      expect(styleOf('code').fontFamily, 'AppCode');
      // Thème sombre : le texte reste clair.
      for (final text in ['Du ', 'Titre', 'gras', 'code']) {
        expect(
          styleOf(text).color!.computeLuminance(),
          greaterThan(0.5),
          reason: '« $text » doit être clair sur fond sombre',
        );
      }
    });

    testWidgets('retour en saisie : le texte source est intact', (
      tester,
    ) async {
      await openReadMode(tester);
      await tester.tap(find.byKey(const Key('editor-toggle-mode')));
      await tester.pumpAndSettle();
      final field = tester.widget<TextField>(
        find.byKey(const Key('editor-text')),
      );
      expect(field.controller!.text, source);
    });
  });
}
