// Demandé par Bertrand le 18/12/2026 : l'icône de synchronisation de la liste
// est à 50 % au repos, passe à 100 % en fondu pendant la synchronisation, puis
// revient à 50 % en fondu ; les boutons de l'écran de synchronisation ont des
// libellés blancs.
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
    expect(syncIconFade, const Duration(milliseconds: 500));

    notes.setSyncStatus(SyncStatus.running);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    // À mi-fondu.
    expect(_opacity(tester), allOf(greaterThan(0.5), lessThan(1)));
    await tester.pumpAndSettle();
    expect(_opacity(tester), 1);
    // Pendant la synchronisation, c'est toujours l'icône de synchronisation.
    expect(find.byIcon(Icons.sync), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);

    notes.setSyncStatus(SyncStatus.idle);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(_opacity(tester), allOf(greaterThan(0.5), lessThan(1)));
    await tester.pumpAndSettle();
    expect(_opacity(tester), 0.5);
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
