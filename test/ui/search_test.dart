// Recherche dans la liste (S06), avec l'index demandé par Bertrand le
// 18/12/2026 : toutes les notes (D-44), 1 ou 2 caractères sur titres et
// extraits (D-45).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/ui/screens/notes_list_screen.dart';

import 'helpers.dart';

Finder _card(String path) => find.byKey(ValueKey('note-card-$path'));

Future<void> _search(WidgetTester tester, String term) async {
  if (find.byKey(const Key('notes-search-field')).evaluate().isEmpty) {
    await tester.tap(find.byTooltip(fr.search));
    await tester.pumpAndSettle();
  }
  await tester.enterText(find.byKey(const Key('notes-search-field')), term);
  await tester.pumpAndSettle();
}

final _notes = [
  ('Travail/a.md', 'Réunion\nOrdre du jour : budget'),
  ('Maison/b.md', 'Courses\npain, lait, xAbCx'),
  ('c.md', 'Idées\n${'remplissage ' * 40}\nvers la fin : zq'),
];

void main() {
  testWidgets('CA-S06-3 : depuis un dossier, une note d\'un autre dossier '
      'est trouvée', (tester) async {
    await pumpScreen(
      tester,
      const NotesListScreen(folder: 'Travail'),
      notes: _notes,
    );
    expect(_card('Maison/b.md'), findsNothing);
    await _search(tester, 'abc');
    expect(_card('Maison/b.md'), findsOneWidget);
    expect(_card('Travail/a.md'), findsNothing);

    // Sans terme, le dossier reprend son filtre.
    await _search(tester, '');
    expect(_card('Travail/a.md'), findsOneWidget);
    expect(_card('Maison/b.md'), findsNothing);
  });

  testWidgets('depuis un tag aussi, la recherche porte sur toutes les notes', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      const NotesListScreen(tag: 'absent'),
      notes: _notes,
    );
    await _search(tester, 'budget');
    expect(_card('Travail/a.md'), findsOneWidget);
  });

  testWidgets('CA-S06-4 : 2 caractères trouvent le titre ou l\'extrait, pas '
      'la suite du texte', (tester) async {
    await pumpScreen(tester, const NotesListScreen(), notes: _notes);
    await _search(tester, 'jo');
    expect(_card('Travail/a.md'), findsOneWidget);
    expect(_card('c.md'), findsNothing);
    await _search(tester, 'zq');
    expect(_card('c.md'), findsNothing);
    expect(find.text(fr.searchNoResult), findsOneWidget);
    // À partir de 3 caractères, tout le texte compte.
    await _search(tester, ' zq');
    expect(
      _card('c.md'),
      findsNothing,
      reason: 'les espaces autour ne comptent pas',
    );
    await _search(tester, ': zq');
    expect(_card('c.md'), findsOneWidget);
  });

  testWidgets('ni la casse ni les accents ne comptent', (tester) async {
    await pumpScreen(tester, const NotesListScreen(), notes: _notes);
    await _search(tester, 'REUNION');
    expect(_card('Travail/a.md'), findsOneWidget);
  });
}
