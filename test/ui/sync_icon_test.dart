// Demandé par Bertrand le 18/12/2026 : l'icône de synchronisation de la liste
// apparaît en fondu d'une seconde pendant la synchronisation, puis disparaît
// entièrement en fondu d'une seconde une fois celle-ci finie, sauf en cas
// d'erreur ; sans connexion, une icône dédiée à 50 %, non cliquable ; les
// boutons de l'écran de synchronisation ont des libellés blancs.
import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/app/notes_controller.dart';
import 'package:notium/ui/screens/conflict_screen.dart';
import 'package:notium/ui/screens/notes_list_screen.dart';
import 'package:notium/ui/screens/sync_settings_screen.dart';

import '../fakes.dart';
import 'helpers.dart';

final _button = find.byKey(const Key('notes-sync'));

/// Opacité affichée en ce moment, fondu compris.
double _opacity(WidgetTester tester) => tester
    .widget<FadeTransition>(find.byKey(const Key('notes-sync-opacity')))
    .opacity
    .value;

/// Vrai si l'icône ne reçoit pas les touchers.
bool _ignored(WidgetTester tester) => tester
    .widget<IgnorePointer>(
      find.ancestor(of: _button, matching: find.byType(IgnorePointer)).first,
    )
    .ignoring;

Future<FakeNotesController> _pump(
  WidgetTester tester, {
  List<(String, String)> notes = const [],
}) => pumpScreen(
  tester,
  const NotesListScreen(),
  syncConfigured: true,
  notes: notes,
);

void main() {
  testWidgets('au repos, l\'icône est invisible et ne reçoit aucun toucher', (
    tester,
  ) async {
    final notes = await _pump(tester);
    expect(_opacity(tester), 0);
    expect(_ignored(tester), isTrue);
    await tester.tap(_button, warnIfMissed: false);
    expect(notes.syncCalls, 0);
  });

  testWidgets('pendant la synchronisation, elle apparaît en fondu d\'une '
      'seconde, puis disparaît entièrement en fondu d\'une seconde', (
    tester,
  ) async {
    final notes = await _pump(tester);
    expect(syncIconFade, const Duration(seconds: 1));

    notes.setSyncStatus(SyncStatus.running);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(_opacity(tester), allOf(greaterThan(0), lessThan(1)));
    await tester.pumpAndSettle();
    expect(_opacity(tester), 1);
    expect(_ignored(tester), isFalse);
    expect(find.byIcon(Icons.sync), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    notes.setSyncStatus(SyncStatus.idle);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(_opacity(tester), allOf(greaterThan(0), lessThan(1)));
    await tester.pump(const Duration(milliseconds: 400));
    expect(_opacity(tester), greaterThan(0));
    await tester.pumpAndSettle();
    expect(_opacity(tester), 0);
    expect(_ignored(tester), isTrue);
  });

  testWidgets('bug du 18/12/2026 : une liste ouverte pendant la '
      'synchronisation montre l\'icône en fondu, et non d\'emblée à 100 %', (
    tester,
  ) async {
    // Cas courant : la note est enregistrée, la synchronisation démarre,
    // puis la liste s'affiche.
    final notes = await pumpScreen(
      tester,
      const SizedBox(key: Key('accueil')),
      syncConfigured: true,
    );
    notes.setSyncStatus(SyncStatus.running);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const NotesListScreen()),
      ),
    );
    // La première image de la nouvelle page est hors écran (mesure des
    // héros) : on regarde la suivante.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(_opacity(tester), lessThan(0.05));
    await tester.pump(const Duration(milliseconds: 500));
    expect(_opacity(tester), allOf(greaterThan(0), lessThan(1)));
    await tester.pumpAndSettle();
    expect(_opacity(tester), 1);
  });

  testWidgets('bug du 18/12/2026 (2e signalement) : une synchronisation '
      'courte fait monter l\'icône jusqu\'à 100 %, puis elle disparaît', (
    tester,
  ) async {
    final notes = await _pump(tester);
    notes.setSyncStatus(SyncStatus.running);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    notes.setSyncStatus(SyncStatus.idle);
    await tester.pump();
    // Le fondu d'apparition continue malgré la fin de la synchronisation.
    await tester.pump(const Duration(milliseconds: 400));
    expect(_opacity(tester), allOf(greaterThan(0.6), lessThan(1)));
    await tester.pump(const Duration(milliseconds: 300));
    expect(_opacity(tester), 1);
    // Puis la disparition, en fondu d'une seconde elle aussi.
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 500));
    expect(_opacity(tester), allOf(greaterThan(0), lessThan(1)));
    await tester.pump(const Duration(milliseconds: 600));
    expect(_opacity(tester), 0);
  });

  /// Laisse l'éditeur se fermer : l'icône reste cachée tant qu'on le voit.
  Future<void> waitEditorClosed(WidgetTester tester) async {
    var frames = 0;
    while (find.text('éditeur').evaluate().isNotEmpty) {
      expect(_opacity(tester), 0, reason: 'sous l\'éditeur');
      await tester.pump(const Duration(milliseconds: 20));
      expect(++frames, lessThan(100));
    }
    expect(frames, greaterThan(3));
    await tester.pump(const Duration(milliseconds: 16));
  }

  /// Ouvre un écran au-dessus de la liste, comme l'éditeur.
  Future<NavigatorState> openEditor(WidgetTester tester) async {
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text('éditeur')),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return navigator;
  }

  testWidgets('bug du 18/12/2026 (2e signalement) : le fondu attend la fin '
      'de la fermeture de l\'éditeur', (tester) async {
    final notes = await _pump(tester);
    final navigator = await openEditor(tester);
    // L'enregistrement lance la synchronisation, puis l'éditeur se ferme.
    notes.setSyncStatus(SyncStatus.running);
    navigator.pop();
    await tester.pump();
    await waitEditorClosed(tester);
    // L'éditeur fermé, la liste est visible : le fondu commence.
    await tester.pump(const Duration(milliseconds: 500));
    expect(_opacity(tester), allOf(greaterThan(0.3), lessThan(0.7)));
    await tester.pump(const Duration(milliseconds: 600));
    expect(_opacity(tester), 1);
  });

  testWidgets('bug du 18/12/2026 (2e signalement) : une synchronisation '
      'finie pendant la fermeture de l\'éditeur reste montrée', (tester) async {
    final notes = await _pump(tester);
    final navigator = await openEditor(tester);
    notes.setSyncStatus(SyncStatus.running);
    navigator.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    notes.setSyncStatus(SyncStatus.idle);
    await tester.pump();
    await waitEditorClosed(tester);
    await tester.pump(const Duration(milliseconds: 1000));
    expect(_opacity(tester), 1);
    await tester.pump(const Duration(milliseconds: 16));
    await tester.pump(const Duration(milliseconds: 500));
    expect(_opacity(tester), allOf(greaterThan(0), lessThan(1)));
    await tester.pumpAndSettle();
    expect(_opacity(tester), 0);
  });

  testWidgets('sans connexion dès l\'ouverture : fondu jusqu\'à 50 %', (
    tester,
  ) async {
    final notes = await pumpScreen(
      tester,
      const SizedBox(),
      syncConfigured: true,
    );
    notes.setSyncStatus(SyncStatus.offline);
    final navigator = tester.state<NavigatorState>(find.byType(Navigator));
    unawaited(
      navigator.push(
        MaterialPageRoute<void>(builder: (_) => const NotesListScreen()),
      ),
    );
    // La première image de la nouvelle page est hors écran (mesure des
    // héros) : on regarde la suivante.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 16));
    expect(_opacity(tester), lessThan(0.05));
    await tester.pumpAndSettle();
    expect(_opacity(tester), 0.5);
  });

  // En conflit, le bouton ouvre l'écran S14 au lieu de relancer (demande de
  // Bertrand du 18/12/2026) : voir test/ui/conflict_screen_test.dart.
  for (final (status, relaunches) in [
    (SyncStatus.failed, true),
    (SyncStatus.conflict, false),
  ]) {
    testWidgets('en cas d\'erreur (${status.name}), l\'icône reste visible '
        '${relaunches ? 'et relance la synchronisation' : 'et ouvre S14'}', (
      tester,
    ) async {
      final notes = await _pump(tester);
      notes.setSyncStatus(SyncStatus.running);
      await tester.pumpAndSettle();
      notes.setSyncStatus(status);
      await tester.pumpAndSettle();
      expect(_opacity(tester), 1);
      expect(find.byIcon(Icons.sync_problem), findsOneWidget);
      await tester.tap(_button);
      await tester.pumpAndSettle();
      expect(notes.syncCalls, relaunches ? 1 : 0);
      expect(find.byType(ConflictScreen), relaunches ? findsNothing : findsOne);
    });
  }

  testWidgets('sans connexion : icône dédiée à 50 %, non cliquable, puis elle '
      'disparaît au retour de la connexion', (tester) async {
    final notes = await _pump(tester);
    notes.setSyncStatus(SyncStatus.offline);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.cloud_off), findsOneWidget);
    expect(_opacity(tester), 0.5);
    final button = tester.widget<IconButton>(_button);
    expect(button.onPressed, isNull);
    expect(button.tooltip, fr.syncOffline);
    // Pas de gris des boutons inactifs : seule l'opacité compte.
    expect(
      IconTheme.of(tester.element(find.byIcon(Icons.cloud_off))).color,
      Colors.white,
    );

    notes.setSyncStatus(SyncStatus.running);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.cloud_off), findsNothing);
    expect(find.byIcon(Icons.sync), findsOneWidget);
    notes.setSyncStatus(SyncStatus.idle);
    await tester.pumpAndSettle();
    expect(_opacity(tester), 0);
  });

  testWidgets('S05 : tirer pour rafraîchir lance la synchronisation', (
    tester,
  ) async {
    final notes = await _pump(tester, notes: const [('a.md', 'Note')]);
    await tester.fling(
      find.byKey(const ValueKey('note-card-a.md')),
      const Offset(0, 400),
      1000,
    );
    await tester.pumpAndSettle();
    expect(notes.syncCalls, 1);
  });

  testWidgets('tirer pour rafraîchir marche aussi sans note', (tester) async {
    final notes = await _pump(tester);
    await tester.fling(find.text(fr.notesEmpty), const Offset(0, 400), 1000);
    await tester.pumpAndSettle();
    expect(notes.syncCalls, 1);
  });

  testWidgets('sans synchronisation configurée, ni icône ni rafraîchissement', (
    tester,
  ) async {
    await pumpScreen(tester, const NotesListScreen());
    expect(_button, findsNothing);
    expect(find.byKey(const Key('notes-refresh')), findsNothing);
  });

  testWidgets('écran de la synchronisation : libellés des boutons en blanc', (
    tester,
  ) async {
    await pumpScreen(tester, const SyncSettingsScreen(), syncConfigured: true);
    for (final key in ['sync-change-address', 'sync-disconnect']) {
      final button = find.byKey(Key(key));
      for (final label in [fr.syncChangeAddress, fr.syncDisconnect]) {
        final text = find.descendant(of: button, matching: find.text(label));
        if (text.evaluate().isEmpty) continue;
        expect(
          DefaultTextStyle.of(tester.element(text)).style.color,
          Colors.white,
          reason: key,
        );
      }
      final icon = find.descendant(of: button, matching: find.byType(Icon));
      expect(IconTheme.of(tester.element(icon)).color, Colors.white);
    }
  });
}
