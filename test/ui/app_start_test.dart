// Ouverture de l'application (§4.2), présentation (S02), réglages (S11),
// thème (D-21).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/ui/screens/editor_screen.dart';
import 'package:notium/ui/screens/folders_screen.dart';
import 'package:notium/ui/screens/notes_list_screen.dart';
import 'package:notium/ui/screens/onboarding_screen.dart';
import 'package:notium/ui/screens/settings_screen.dart';

import 'helpers.dart';

void main() {
  testWidgets('premier lancement : la présentation s\'affiche', (tester) async {
    await pumpNotium(tester);
    expect(find.byType(OnboardingScreen), findsOneWidget);
  });

  testWidgets(
    'CA-S02-1 : « Passer » ouvre une nouvelle note et ne revient plus',
    (tester) async {
      final (settings, store) = await pumpNotium(tester);
      await tester.tap(find.byType(TextButton));
      await tester.pumpAndSettle();
      expect(find.byType(EditorScreen), findsOneWidget);
      expect(settings.onboardingDone, isTrue);
      expect(store.values['onboardingDone'], isTrue);

      // Ouverture suivante : directement l'éditeur.
      await pumpNotium(tester, prefs: store.values);
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(find.byType(EditorScreen), findsOneWidget);
    },
  );

  testWidgets(
    'CA-S02-1 : « Commencer » sur la page 3 termine la présentation',
    (tester) async {
      final (settings, _) = await pumpNotium(tester);
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.byType(FilledButton));
        await tester.pumpAndSettle();
      }
      expect(find.byType(TextButton), findsNothing); // Pas de « Passer ».
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
      expect(find.byType(EditorScreen), findsOneWidget);
      expect(settings.onboardingDone, isTrue);
    },
  );

  testWidgets('ouverture sur une nouvelle note, curseur dans le texte', (
    tester,
  ) async {
    await pumpNotium(tester, prefs: {'onboardingDone': true});
    expect(find.byType(EditorScreen), findsOneWidget);
    final field = tester.widget<TextField>(
      find.byKey(const Key('editor-text')),
    );
    expect(field.focusNode!.hasFocus, isTrue);
  });

  testWidgets('CA-S11-1 : l\'écran d\'accueil choisi s\'affiche au démarrage', (
    tester,
  ) async {
    await pumpNotium(
      tester,
      prefs: {'onboardingDone': true, 'homeScreen': 'notes'},
    );
    expect(find.byType(NotesListScreen), findsOneWidget);

    await pumpNotium(
      tester,
      prefs: {'onboardingDone': true, 'homeScreen': 'folders'},
    );
    expect(find.byType(FoldersScreen), findsOneWidget);
  });

  testWidgets('CA-S11-1 : changer l\'écran d\'accueil dans les réglages', (
    tester,
  ) async {
    final (settings, store) = await pumpNotium(
      tester,
      prefs: {'onboardingDone': true, 'homeScreen': 'notes'},
    );
    final nav = tester.state<NavigatorState>(find.byType(Navigator));
    nav.pushNamed('/settings');
    await tester.pumpAndSettle();
    expect(find.byType(SettingsScreen), findsOneWidget);

    await tester.tap(find.byKey(const Key('settings-home-screen')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('home-screen-folders')));
    await tester.pumpAndSettle();

    expect(store.values['homeScreen'], 'folders');
    await pumpNotium(tester, prefs: store.values);
    expect(find.byType(FoldersScreen), findsOneWidget);
  });

  testWidgets('D-21 : thème sombre uniquement', (tester) async {
    await pumpNotium(tester, prefs: {'onboardingDone': true});
    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.themeMode, ThemeMode.dark);
    expect(app.theme!.brightness, Brightness.dark);
    expect(app.darkTheme!.brightness, Brightness.dark);
    expect(app.theme!.useMaterial3, isTrue);
  });
}
