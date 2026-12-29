// Ouverture de l'application (§4.2), présentation (S02), réglages (S11),
// thème (D-21).
import 'dart:io';

import 'package:flutter/rendering.dart' show RenderParagraph;
import 'package:flutter/services.dart' show ByteData, FontLoader;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/app/theme.dart';
import 'package:notium/l10n/app_localizations.dart';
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
    'CA-S02-1, CA-S02-3 (D-67) : « Passer » ouvre la liste des notes et ne '
    'revient plus',
    (tester) async {
      final (settings, store) = await pumpNotium(tester);
      await tester.tap(find.byType(TextButton));
      await tester.pumpAndSettle();
      expect(find.byType(NotesListScreen), findsOneWidget);
      expect(find.byType(EditorScreen), findsNothing);
      expect(settings.onboardingDone, isTrue);
      expect(store.values['onboardingDone'], isTrue);

      // Ouverture suivante : directement l'éditeur.
      await pumpNotium(tester, prefs: store.values);
      expect(find.byType(OnboardingScreen), findsNothing);
      expect(find.byType(EditorScreen), findsOneWidget);
    },
  );

  testWidgets('CA-S02-1, CA-S02-3 (D-67) : « Commencer » termine la présentation et ouvre la liste '
      'des notes', (tester) async {
    final (settings, _) = await pumpNotium(tester);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byType(FilledButton));
      await tester.pumpAndSettle();
    }
    expect(find.byType(TextButton), findsNothing); // Pas de « Passer ».
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.byType(NotesListScreen), findsOneWidget);
    expect(find.byType(EditorScreen), findsNothing);
    expect(settings.onboardingDone, isTrue);
  });

  // Les vraies largeurs demandent la vraie police : celle des tests est plus
  // large.
  for (final (language, scale) in [
    for (final language in ['fr', 'en'])
      for (final scale in [1.0, 1.15, 1.5, 2.0]) (language, scale),
  ]) {
    testWidgets('bug du 29/12/2026, CA-S02-3 : les boutons de la présentation tiennent sur une '
        'ligne ($language, texte x$scale)', (tester) async {
      await tester.runAsync(() async {
        final bytes = await File('fonts/text/app-text-regular.ttf')
            .readAsBytes();
        await (FontLoader(
          NotiumFonts.text,
        )..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      });
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 750);
      tester.platformDispatcher.localesTestValue = [Locale(language)];
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearAllTestValues);

      await pumpNotium(tester);
      final l10n = lookupAppLocalizations(Locale(language));

      void expectOneLine(String label) {
        final text = tester.renderObject<RenderParagraph>(find.text(label));
        expect(
          text.size.width,
          greaterThanOrEqualTo(text.getMaxIntrinsicWidth(double.infinity)),
          reason: label,
        );
        // La taille du texte n'est pas réduite.
        expect(text.text.style!.fontSize, 14);
        expect(text.textScaler.scale(14), 14 * scale);
      }

      expectOneLine(l10n.onboardingSkip);
      for (var i = 0; i < 2; i++) {
        expectOneLine(l10n.onboardingNext);
        await tester.tap(find.byType(FilledButton));
        await tester.pumpAndSettle();
      }
      expectOneLine(l10n.onboardingStart);
      // Le bouton reste à droite, sans recouvrir les points.
      final button = tester.getRect(find.byType(FilledButton));
      final dots = tester.getRect(find.byKey(const Key('onboarding-dots')));
      expect(button.right, 360 - 16);
      expect(dots.right, lessThanOrEqualTo(button.left));
      expect(dots.left, greaterThanOrEqualTo(16));
      expect(tester.takeException(), isNull);
    });
  }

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
