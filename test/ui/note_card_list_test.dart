// Listes à puces, listes numérotées et tâches sur les cartes de la liste des
// notes, avec leur rendu visuel, demandé par Bertrand le 22/12/2026.
import 'dart:io';

import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/ui/screens/editor_screen.dart';
import 'package:notium/ui/screens/notes_list_screen.dart';
import 'package:notium/ui/widgets/note_preview_list.dart';

import 'helpers.dart';

void main() {
  // La vraie police : l'alignement des numéros dépend de la largeur des
  // chiffres, et la police de test n'a que des caractères carrés.
  setUpAll(() async {
    final font = File('fonts/text/app-text-regular.ttf').readAsBytesSync();
    await (FontLoader(
      'AppText',
    )..addFont(Future.value(ByteData.sublistView(font)))).load();
  });

  void usePhone(WidgetTester tester) {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
  }

  testWidgets('la carte montre puces, numéros et cases, pas le Markdown '
      '(22/12/2026)', (tester) async {
    usePhone(tester);
    await pumpScreen(
      tester,
      const NotesListScreen(),
      notes: [
        ('p.md', 'Puces\n- un\n  - deux'),
        ('n.md', '9. neuf\n9. dix'),
        ('t.md', '- [ ] à faire\n- [x] fait'),
      ],
    );
    expect(find.text('•'), findsNWidgets(2));
    expect(find.text('9.'), findsOneWidget);
    expect(find.text('10.'), findsOneWidget);
    expect(find.byIcon(Icons.check_box_outline_blank), findsOneWidget);
    expect(find.byIcon(Icons.check_box_outlined), findsOneWidget);
    expect(find.textContaining('['), findsNothing);
    expect(find.textContaining('- '), findsNothing);

    // Le second niveau est en retrait ; les textes numérotés sont alignés.
    double left(String text) => tester.getTopLeft(find.text(text)).dx;
    expect(left('deux'), greaterThan(left('un')));
    expect(left('dix'), moreOrLessEquals(left('neuf'), epsilon: 1));

    // Seule la tâche faite est barrée.
    TextDecoration? decoration(String text) =>
        tester.widget<Text>(find.text(text)).style?.decoration;
    expect(decoration('fait'), TextDecoration.lineThrough);
    expect(decoration('à faire'), isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets('toucher une case de la carte ouvre la note sans la cocher '
      '(22/12/2026)', (tester) async {
    const text = '- [ ] à faire';
    final notes = await pumpScreen(
      tester,
      const NotesListScreen(),
      notes: [('t.md', text)],
    );
    await tester.tap(find.byIcon(Icons.check_box_outline_blank));
    await tester.pumpAndSettle();
    expect(find.byType(EditorScreen), findsOneWidget);
    expect(notes.notes.single.text, text);
  });

  testWidgets('longue liste, texte long et grande police tiennent dans la '
      'carte (22/12/2026)', (tester) async {
    usePhone(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpScreen(
      tester,
      const NotesListScreen(),
      notes: [
        (
          'l.md',
          [
            for (var i = 0; i < 500; i++)
              '${'  ' * (i % 8)}- [ ] tâche $i ${'très ' * 20}longue',
          ].join('\n'),
        ),
        ('n.md', '123456789. numéro démesuré'),
      ],
    );
    expect(tester.takeException(), isNull);
    expect(
      find.byIcon(Icons.check_box_outline_blank),
      findsNWidgets(NotePreviewList.maxItems),
    );
  });
}
