// Demandé par Bertrand le 18/12/2026 : l'icône de synchronisation de la liste
// est à 50 % au repos, passe à 100 % en fondu d'une seconde pendant la
// synchronisation, puis revient à 50 % en fondu d'une seconde ; sans
// connexion, une icône dédiée à 50 %, non cliquable ; les boutons de l'écran
// de synchronisation ont des libellés blancs.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/app/notes_controller.dart';
import 'package:notium/ui/screens/notes_list_screen.dart';
import 'package:notium/ui/screens/sync_settings_screen.dart';

import 'helpers.dart';

/// Opacité affichée en ce moment, fondu compris.
double _opacity(WidgetTester tester) => tester
    .widget<FadeTransition>(
      find.descendant(
        of: find.byKey(const Key('notes-sync-opacity')),
        matching: find.byType(FadeTransition),
      ),
    )
    .opacity
    .value;

void main() {
  testWidgets('50 % au repos, 100 % en fondu pendant la synchronisation, puis '
      'retour à 50 % en fondu', (tester) async {
    final notes = await pumpScreen(
      tester,
      const NotesListScreen(),
      syncConfigured: true,
    );
    expect(_opacity(tester), 0.5);
    expect(syncIconFade, const Duration(seconds: 1));

    notes.setSyncStatus(SyncStatus.running);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    // À mi-fondu.
    expect(_opacity(tester), allOf(greaterThan(0.5), lessThan(1)));
    await tester.pumpAndSettle();
    expect(_opacity(tester), 1);
    // Pendant la synchronisation, c'est toujours l'icône de synchronisation.
    expect(find.byIcon(Icons.sync), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    notes.setSyncStatus(SyncStatus.idle);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(_opacity(tester), allOf(greaterThan(0.5), lessThan(1)));
    // Le fondu de retour dure lui aussi une seconde.
    await tester.pump(const Duration(milliseconds: 400));
    expect(_opacity(tester), greaterThan(0.5));
    await tester.pumpAndSettle();
    expect(_opacity(tester), 0.5);
  });

  testWidgets('sans connexion : icône dédiée à 50 %, non cliquable, puis '
      'retour à l\'icône standard', (tester) async {
    final notes = await pumpScreen(
      tester,
      const NotesListScreen(),
      syncConfigured: true,
    );
    notes.setSyncStatus(SyncStatus.offline);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.cloud_off), findsOneWidget);
    expect(find.byIcon(Icons.sync), findsNothing);
    expect(_opacity(tester), 0.5);
    final button = tester.widget<IconButton>(
      find.byKey(const Key('notes-sync')),
    );
    expect(button.onPressed, isNull);
    expect(button.tooltip, fr.syncOffline);
    // Pas de gris des boutons inactifs : seule l'opacité compte.
    expect(
      IconTheme.of(tester.element(find.byIcon(Icons.cloud_off))).color,
      Colors.white,
    );

    notes.setSyncStatus(SyncStatus.idle);
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.cloud_off), findsNothing);
    expect(find.byIcon(Icons.sync), findsOneWidget);
    expect(_opacity(tester), 0.5);
    expect(
      tester.widget<IconButton>(find.byKey(const Key('notes-sync'))).onPressed,
      isNotNull,
    );
  });

  testWidgets('un échec reste visible à 100 %', (tester) async {
    final notes = await pumpScreen(
      tester,
      const NotesListScreen(),
      syncConfigured: true,
    );
    notes.setSyncStatus(SyncStatus.failed);
    await tester.pumpAndSettle();
    expect(_opacity(tester), 1);
    expect(find.byIcon(Icons.sync_problem), findsOneWidget);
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
