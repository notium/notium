// Recherche dans les tags (S09) et dans les dossiers (S07), et bouton retour
// pendant une recherche, demandés par Bertrand le 22/12/2026.
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/ui/screens/folders_screen.dart';
import 'package:notium/ui/screens/notes_list_screen.dart';
import 'package:notium/ui/screens/tags_screen.dart';

import '../fakes.dart';
import 'helpers.dart';

const _tagsField = Key('tags-search-field');
const _foldersField = Key('folders-search-field');
const _notesField = Key('notes-search-field');

Finder _folder(String folder) => find.byKey(ValueKey('folder-$folder'));

Future<void> _press(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool control = false,
}) async {
  if (control) await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(key);
  if (control) await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

Future<void> _search(WidgetTester tester, Key field, String term) async {
  if (find.byKey(field).evaluate().isEmpty) {
    await tester.tap(find.byTooltip(fr.search));
    await tester.pumpAndSettle();
  }
  await tester.enterText(find.byKey(field), term);
  await tester.pumpAndSettle();
}

Future<void> _back(WidgetTester tester) async {
  await tester.binding.handlePopRoute();
  await tester.pumpAndSettle();
}

/// Tags affichés, dans l'ordre.
List<String> _tags(WidgetTester tester) => [
  for (final tile in tester.widgetList<ListTile>(find.byType(ListTile)))
    (tile.title! as Text).data!,
];

Future<FakeNotesController> _pumpFolders(WidgetTester tester) async {
  final controller = await pumpScreen(
    tester,
    const FoldersScreen(),
    notes: const [
      ('Maison/2026/Factures/a.md', 'Facture eau'),
      ('Travail/b.md', 'Réunion'),
    ],
  );
  for (final folder in [
    'Maison',
    'Maison/2026',
    'Maison/2026/Factures',
    'Travail',
    'Travail/Factures',
    'École',
  ]) {
    await controller.createFolder(folder);
  }
  controller.folderActions.clear();
  await tester.pumpAndSettle();
  return controller;
}

void main() {
  group('tags', () {
    const notes = [
      ('a.md', '#voyage #école #cuisine'),
      ('b.md', '#idées #cuisine'),
    ];

    testWidgets(
      'CA-S09-2 : la loupe ouvre la recherche, qui filtre dès la première '
      'lettre, sans casse ni accents',
      (tester) async {
        await pumpScreen(tester, const TagsScreen(), notes: notes);
        await _search(tester, _tagsField, 'O');
        expect(_tags(tester), ['#école', '#voyage']);
        await _search(tester, _tagsField, 'ECO');
        expect(_tags(tester), ['#école']);
        // Le nombre de notes reste affiché.
        await _search(tester, _tagsField, 'cui');
        expect(find.text('2'), findsOneWidget);
      },
    );

    testWidgets('CA-S09-2 : le # peut être saisi devant le nom', (
      tester,
    ) async {
      await pumpScreen(tester, const TagsScreen(), notes: notes);
      await _search(tester, _tagsField, '#');
      expect(_tags(tester), hasLength(4));
      await _search(tester, _tagsField, '#cuis');
      expect(_tags(tester), ['#cuisine']);
    });

    testWidgets('sans résultat, l\'écran le dit', (tester) async {
      await pumpScreen(tester, const TagsScreen(), notes: notes);
      await _search(tester, _tagsField, 'zzz');
      expect(find.text(fr.tagsSearchNoResult), findsOneWidget);
      expect(find.text(fr.tagsEmpty), findsNothing);
    });

    testWidgets('après avoir ouvert un tag trouvé, le retour ramène à la '
        'recherche', (tester) async {
      await pumpScreen(tester, const TagsScreen(), notes: notes);
      await _search(tester, _tagsField, 'voy');
      await tester.tap(find.text('#voyage'));
      await tester.pumpAndSettle();
      expect(find.byType(NotesListScreen), findsOneWidget);
      await _back(tester);
      expect(find.byType(NotesListScreen), findsNothing);
      expect(_tags(tester), ['#voyage']);
    });

    testWidgets(
      'bug du 22/12/2026 : CA-S09-3, un tag accentué est trié après les '
      'autres',
      (tester) async {
        await pumpScreen(tester, const TagsScreen(), notes: notes);
        expect(_tags(tester), ['#cuisine', '#école', '#idées', '#voyage']);
      },
    );
  });

  group('dossiers', () {
    testWidgets(
      'CA-S07-3 : les résultats sont une liste simple, avec l\'emplacement de '
      'chaque dossier',
      (tester) async {
        await _pumpFolders(tester);
        await _search(tester, _foldersField, 'fact');
        expect(find.text('Factures'), findsNWidgets(2));
        expect(
          find.descendant(
            of: _folder('Maison/2026/Factures'),
            matching: find.text('Maison/2026'),
          ),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: _folder('Travail/Factures'),
            matching: find.text('Travail'),
          ),
          findsOneWidget,
        );
        expect(find.byType(ListTile), findsNWidgets(2));
        // Même retrait pour les deux, malgré leur profondeur.
        expect(
          tester.getTopLeft(find.text('Factures').first).dx,
          tester.getTopLeft(find.text('Factures').last).dx,
        );
      },
    );

    testWidgets('seul le nom du dossier compte, sans casse ni accents', (
      tester,
    ) async {
      await _pumpFolders(tester);
      await _search(tester, _foldersField, 'maison');
      expect(find.byType(ListTile), findsOneWidget);
      expect(_folder('Maison'), findsOneWidget);
      expect(find.byKey(const ValueKey('folder-expand-Maison')), findsNothing);
      await _search(tester, _foldersField, 'ecole');
      expect(_folder('École'), findsOneWidget);
    });

    testWidgets('sans résultat, l\'écran le dit ; fermer rend l\'arbre', (
      tester,
    ) async {
      await _pumpFolders(tester);
      await _search(tester, _foldersField, 'zzz');
      expect(find.text(fr.foldersSearchNoResult), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close));
      await tester.pumpAndSettle();
      expect(find.byKey(_foldersField), findsNothing);
      expect(_folder('Maison'), findsOneWidget);
      expect(_folder('Maison/2026'), findsNothing);
    });

    testWidgets('un tap ouvre le dossier trouvé, le retour ramène à la '
        'recherche', (tester) async {
      await _pumpFolders(tester);
      await _search(tester, _foldersField, 'fact');
      await tester.tap(_folder('Maison/2026/Factures'));
      await tester.pumpAndSettle();
      expect(find.text('Facture eau'), findsOneWidget);
      await _back(tester);
      expect(_folder('Travail/Factures'), findsOneWidget);
      expect(_folder('Travail'), findsNothing);
    });

    testWidgets('un dossier créé pendant la recherche est montré à sa place '
        'dans l\'arbre', (tester) async {
      await _pumpFolders(tester);
      await _search(tester, _foldersField, 'fact');
      await tester.tap(
        find.byKey(const ValueKey('folder-menu-Maison/2026/Factures')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(fr.foldersNewSubfolder));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('folder-name-field')), 'Eau');
      await tester.tap(find.byKey(const Key('folder-name-confirm')));
      await tester.pumpAndSettle();
      expect(find.byKey(_foldersField), findsNothing);
      expect(_folder('Maison/2026/Factures/Eau'), findsOneWidget);
    });

    testWidgets('un dossier trouvé se supprime par sélection ; le retour '
        'annule la sélection, pas la recherche', (tester) async {
      final controller = await _pumpFolders(tester);
      await _search(tester, _foldersField, 'fact');
      await tester.longPress(_folder('Travail/Factures'));
      await tester.pumpAndSettle();
      expect(find.text(fr.foldersSelected(1)), findsOneWidget);
      await _back(tester);
      expect(find.text(fr.foldersSelected(1)), findsNothing);
      expect(find.byKey(_foldersField), findsOneWidget);

      await tester.longPress(_folder('Travail/Factures'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('folders-delete-selected')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('folders-confirm-delete')));
      await tester.pumpAndSettle();
      expect(controller.folderActions, ['supprimer Travail/Factures']);
      expect(_folder('Travail/Factures'), findsNothing);
      expect(_folder('Maison/2026/Factures'), findsOneWidget);
    });
  });

  group('mêmes raccourcis et même bouton retour sur les trois écrans', () {
    for (final (name, screen, field) in [
      ('notes', const NotesListScreen(), _notesField),
      ('dossiers', const FoldersScreen(), _foldersField),
      ('tags', const TagsScreen(), _tagsField),
    ]) {
      testWidgets('$name : Ctrl+F ouvre avec le curseur, Échap vide et ferme, '
          'puis Ctrl+F marche encore', (tester) async {
        await pumpScreen(tester, screen, notes: const [('a.md', '#pain')]);
        for (var i = 0; i < 2; i++) {
          await _press(tester, LogicalKeyboardKey.keyF, control: true);
          final widget = tester.widget<TextField>(find.byKey(field));
          expect(widget.focusNode?.hasFocus, isTrue);
          expect(widget.controller?.text, isEmpty);
          await _search(tester, field, 'zzz');
          await _press(tester, LogicalKeyboardKey.escape);
          expect(find.byKey(field), findsNothing);
        }
      });

      testWidgets(
        'CA-S06-5, $name : le retour ferme d\'abord la recherche (bug du 22/12/2026 dans les notes : il quittait l\'écran)',
        (tester) async {
          await pumpScreen(tester, const Text('accueil'));
          tester
              .state<NavigatorState>(find.byType(Navigator))
              .push(MaterialPageRoute<void>(builder: (_) => screen));
          await tester.pumpAndSettle();
          await _search(tester, field, 'zzz');
          await _back(tester);
          expect(find.byType(screen.runtimeType), findsOneWidget);
          expect(find.byKey(field), findsNothing);
          // Recherche fermée : le retour quitte l'écran.
          await _back(tester);
          expect(find.byType(screen.runtimeType), findsNothing);
          expect(find.text('accueil'), findsOneWidget);
        },
      );

      testWidgets('$name : menu ouvert pendant une recherche, le retour ferme '
          'd\'abord le menu', (tester) async {
        await pumpScreen(tester, screen);
        await _search(tester, field, 'zzz');
        await tester.tap(find.byIcon(Icons.menu));
        await tester.pumpAndSettle();
        expect(find.byType(Drawer), findsOneWidget);
        await _back(tester);
        expect(find.byType(Drawer), findsNothing);
        expect(find.byKey(field), findsOneWidget);
        await _back(tester);
        expect(find.byKey(field), findsNothing);
      });
    }
  });
}
