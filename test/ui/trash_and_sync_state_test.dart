// Bugs signalés le 17/12/2026 :
// - une note supprimée n'apparaissait pas dans la corbeille (S16) ;
// - après la suppression de toutes les notes, l'application montrait la
//   synchronisation comme non configurée (menu latéral, réglages).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/ui/screens/notes_list_screen.dart';
import 'package:notium/ui/screens/settings_screen.dart';
import 'package:notium/ui/screens/tags_screen.dart';
import 'package:notium/ui/screens/trash_screen.dart';

import 'helpers.dart';

const _address = 'git@example.org:moi/notes.git';
final _setupEntry = find.byKey(const Key('drawer-setup-sync'));

Future<void> _openDrawer(WidgetTester tester) async {
  final scaffold = tester.firstState<ScaffoldState>(find.byType(Scaffold));
  scaffold.openDrawer();
  await tester.pumpAndSettle();
}

Future<void> _deleteFromList(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
  await tapBelowEditorText(tester);
  await tester.tap(find.byTooltip(fr.editorDelete));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(FilledButton, fr.editorDelete));
  await tester.pumpAndSettle();
}

void main() {
  test('jours restants avant la purge', () {
    final deleted = DateTime(2026, 12, 1);
    expect(trashDaysLeft(deleted, deleted), 30);
    expect(trashDaysLeft(deleted, DateTime(2026, 12, 2)), 29);
    expect(trashDaysLeft(deleted, DateTime(2027, 1, 15)), 0);
  });

  testWidgets('corbeille vide : message dédié', (tester) async {
    await pumpScreen(tester, const TrashScreen());
    expect(find.text(fr.trashEmpty), findsOneWidget);
  });

  testWidgets('une note supprimée apparaît dans la corbeille', (tester) async {
    final notes = await pumpScreen(
      tester,
      const NotesListScreen(),
      notes: [('a.md', 'à jeter'), ('b.md', 'à garder')],
    );
    await _deleteFromList(tester, 'à jeter');
    expect(notes.trash.map((n) => n.path), ['a.md']);

    await _openDrawer(tester);
    await tester.tap(find.text(fr.trashTitle));
    await tester.pumpAndSettle();
    expect(find.byType(TrashScreen), findsOneWidget);
    expect(find.text('à jeter'), findsOneWidget);
    expect(find.text('à garder'), findsNothing);
    expect(find.textContaining('Supprimée le'), findsOneWidget);
  });

  testWidgets('toutes les notes supprimées : la synchronisation reste affichée '
      'comme configurée', (tester) async {
    await pumpScreen(
      tester,
      const NotesListScreen(),
      syncConfigured: true,
      notes: [('a.md', 'seule note')],
    );
    await _deleteFromList(tester, 'seule note');
    expect(find.byKey(const Key('notes-sync')), findsOneWidget);

    // Depuis la corbeille, le menu ne propose pas de reconfigurer.
    await _openDrawer(tester);
    expect(_setupEntry, findsNothing);
    await tester.tap(find.text(fr.trashTitle));
    await tester.pumpAndSettle();
    await _openDrawer(tester);
    expect(_setupEntry, findsNothing);

    // Les réglages montrent l'adresse configurée.
    await tester.tap(find.text(fr.settingsTitle));
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);
    expect(find.text(fr.settingsSyncAddress(_address)), findsOneWidget);
    expect(find.text(fr.settingsSyncNotConfigured), findsNothing);
  });

  for (final (name, screen) in [
    ('corbeille', const TrashScreen()),
    ('tags', const TagsScreen()),
    ('réglages', const SettingsScreen()),
  ]) {
    testWidgets('CA-S10-1 : menu de l\'écran $name avec synchronisation '
        'configurée', (tester) async {
      await pumpScreen(tester, screen, syncConfigured: true);
      await _openDrawer(tester);
      expect(_setupEntry, findsNothing);
    });

    testWidgets('CA-S10-1 : menu de l\'écran $name sans synchronisation', (
      tester,
    ) async {
      await pumpScreen(tester, screen);
      await _openDrawer(tester);
      expect(_setupEntry, findsOneWidget);
    });
  }

  testWidgets('réglages sans synchronisation : « Non configurée »', (
    tester,
  ) async {
    await pumpScreen(tester, const SettingsScreen());
    expect(find.text(fr.settingsSyncNotConfigured), findsOneWidget);
  });
}
