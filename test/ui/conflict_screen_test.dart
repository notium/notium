// Écran de conflit (S14), demandé par Bertrand le 18/12/2026 : voir l'une ou
// l'autre version avant de choisir de garder l'une, l'autre ou les deux.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/app/theme.dart';
import 'package:notium/core/git/git_engine.dart';
import 'package:notium/ui/screens/conflict_screen.dart';
import 'package:notium/ui/screens/notes_list_screen.dart';

import '../fakes.dart';
import 'helpers.dart';

const _edited = SyncConflict(
  'courses.md',
  local: 'Courses\npain\nlait\nbeurre',
  remote: 'Courses\npain\noeufs\nbeurre',
);
const _deleted = SyncConflict(
  'vieille.md',
  local: null,
  remote: 'Vieille note',
);

Future<FakeNotesController> _openConflicts(
  WidgetTester tester,
  List<SyncConflict> conflicts,
) async {
  final notes = await pumpScreen(
    tester,
    const NotesListScreen(),
    syncConfigured: true,
  );
  notes.setConflicts(conflicts);
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const Key('notes-sync')));
  await tester.pumpAndSettle();
  expect(find.byType(ConflictScreen), findsOneWidget);
  return notes;
}

bool _applyEnabled(WidgetTester tester) => tester
    .widget<FilledButton>(find.byKey(const Key('conflict-apply')))
    .enabled;

void main() {
  testWidgets('en conflit, l\'icône de synchro ouvre l\'écran des notes en '
      'conflit au lieu de relancer', (tester) async {
    final notes = await _openConflicts(tester, const [_edited, _deleted]);
    expect(notes.syncCalls, 0);
    expect(find.text('Courses'), findsOneWidget);
    expect(find.text('Vieille note'), findsOneWidget);
    expect(find.text('À choisir'), findsNWidgets(2));
    expect(_applyEnabled(tester), isFalse);
  });

  testWidgets('on voit l\'une puis l\'autre version, lignes différentes '
      'surlignées, avant de choisir', (tester) async {
    final notes = await _openConflicts(tester, const [_edited]);
    await tester.tap(find.byKey(const Key('conflict-courses.md')));
    await tester.pumpAndSettle();

    // Version de cet appareil d'abord.
    expect(find.text('lait'), findsOneWidget);
    expect(find.text('oeufs'), findsNothing);
    expect(find.byKey(const Key('conflict-changed-2')), findsOneWidget);
    expect(find.byKey(const Key('conflict-changed-1')), findsNothing);
    // Accent doré (demande du 21/12/2026) : le texte surligné prend le gris
    // du fond pour rester lisible.
    final changed = tester.widget<Container>(
      find.byKey(const Key('conflict-changed-2')),
    );
    expect(changed.color, NotiumColors.accent80);
    expect(
      tester
          .widget<SelectableText>(
            find.descendant(
              of: find.byKey(const Key('conflict-changed-2')),
              matching: find.byType(SelectableText),
            ),
          )
          .style
          ?.color,
      NotiumColors.onAccent,
    );

    await tester.tap(find.byKey(const Key('conflict-show-remote')));
    await tester.pumpAndSettle();
    expect(find.text('oeufs'), findsOneWidget);
    expect(find.text('lait'), findsNothing);

    expect(find.text('Garder la version de cet appareil'), findsOneWidget);
    expect(find.text('Garder la version de l\'autre appareil'), findsOneWidget);
    await tester.tap(find.byKey(const Key('conflict-keep-both')));
    await tester.pumpAndSettle();

    expect(find.byType(ConflictScreen), findsOneWidget);
    expect(find.text('Garder les deux'), findsOneWidget);
    expect(_applyEnabled(tester), isTrue);
    await tester.tap(find.byKey(const Key('conflict-apply')));
    await tester.pumpAndSettle();
    expect(notes.resolvedConflicts, [
      {'courses.md': ConflictChoice.both},
    ]);
    expect(find.byType(ConflictScreen), findsNothing);
  });

  testWidgets('note supprimée d\'un côté : on garde la note ou la '
      'suppression, pas les deux', (tester) async {
    final notes = await _openConflicts(tester, const [_deleted]);
    await tester.tap(find.byKey(const Key('conflict-vieille.md')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('conflict-deleted')), findsOneWidget);
    expect(find.byKey(const Key('conflict-keep-both')), findsNothing);
    await tester.tap(find.byKey(const Key('conflict-show-remote')));
    await tester.pumpAndSettle();
    expect(find.text('Vieille note'), findsWidgets);
    await tester.tap(find.text('Garder la note'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('conflict-apply')));
    await tester.pumpAndSettle();
    expect(notes.resolvedConflicts.single, {
      'vieille.md': ConflictChoice.remote,
    });
  });

  testWidgets('si les conflits ont changé entre-temps, on choisit à nouveau', (
    tester,
  ) async {
    final notes = await _openConflicts(tester, const [_edited]);
    notes.conflictsChanged = true;
    await tester.tap(find.byKey(const Key('conflict-courses.md')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('conflict-keep-local')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('conflict-apply')));
    await tester.pumpAndSettle();
    expect(find.byType(ConflictScreen), findsOneWidget);
    expect(find.text('À choisir'), findsOneWidget);
    expect(_applyEnabled(tester), isFalse);
    expect(find.textContaining('ont encore changé'), findsOneWidget);
  });

  testWidgets('bug du 18/12/2026 : une autre erreur ne dit pas que les notes '
      'ont changé, et garde les choix', (tester) async {
    final notes = await _openConflicts(tester, const [_edited]);
    notes.resolveError = StateError('échec');
    await tester.tap(find.byKey(const Key('conflict-courses.md')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('conflict-keep-local')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('conflict-apply')));
    await tester.pumpAndSettle();
    expect(find.textContaining('ont encore changé'), findsNothing);
    expect(find.textContaining('La résolution a échoué'), findsOneWidget);
    expect(find.text('Garder la version de cet appareil'), findsOneWidget);
    expect(_applyEnabled(tester), isTrue);
  });
}
