// Assistant de synchronisation en trois étapes (S13, D-57 à D-59) et accès
// perdu (S12, D-60).
import 'dart:io';

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/core/github/github_api.dart';
import 'package:notium/core/ssh/ssh_key.dart';
import 'package:notium/l10n/app_localizations.dart';
import 'package:notium/ui/screens/notes_list_screen.dart';
import 'package:notium/ui/screens/sync_github_screen.dart';
import 'package:notium/ui/screens/sync_manual_screen.dart';
import 'package:notium/ui/screens/sync_settings_screen.dart';
import 'package:notium/ui/screens/sync_setup_screen.dart';

import '../fakes.dart';
import 'helpers.dart';

void main() {
  late FakeGitHub github;
  late FakeDevice device;
  setUp(() {
    github = FakeGitHub();
    device = FakeDevice();
  });

  Future<void> tap(WidgetTester tester, String key) async {
    final button = find.byKey(Key(key));
    await tester.ensureVisible(button);
    await tester.tap(button);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1));
  }

  Future<FakeNotesController> pumpGitHub(
    WidgetTester tester, {
    bool reconnecting = false,
  }) async {
    // Un indicateur d'attente tourne : pumpAndSettle n'aboutirait pas.
    final notes = await pumpScreen(tester, const SizedBox());
    tester
        .state<NavigatorState>(find.byType(Navigator))
        .push(
          MaterialPageRoute<void>(
            builder: (_) => SyncGitHubScreen(
              reconnecting: reconnecting,
              api: () => github,
              device: () => device,
            ),
          ),
        );
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    return notes;
  }

  /// Aucun terme technique à l'écran (CA-S13-13).
  void expectPlainWords() {
    for (final word in ['dépôt', 'SSH', 'clé de déploiement', 'commit']) {
      expect(find.textContaining(word), findsNothing, reason: word);
    }
  }

  /// Le bouton principal est à droite, comme dans le reste de Notium
  /// (Bertrand, 23/12/2026).
  void expectMainOnRight(WidgetTester tester, String other, String main) {
    final right = find.byKey(Key(main));
    expect(tester.widget(right), isA<FilledButton>());
    // Largeur suffisante : les deux boutons sont sur la même ligne.
    expect(
      tester.getCenter(find.byKey(Key(other))).dx,
      lessThan(tester.getCenter(right).dx),
    );
  }

  testWidgets('étape 1 : ce que la personne y gagne, puis Git', (tester) async {
    await pumpScreen(tester, const SyncSetupScreen());
    expect(find.text(fr.syncStepOf(1)), findsOneWidget);
    expect(
      find.text('Retrouvez vos notes sur tous vos appareils'),
      findsOneWidget,
    );
    expect(
      find.textContaining('vos notes seront sauvegardées'),
      findsOneWidget,
    );
    // Les deux paragraphes ont la même taille et la même couleur (Bertrand,
    // 23/12/2026).
    TextStyle? style(String text) =>
        tester.renderObject<RenderParagraph>(find.text(text)).text.style;
    expect(style(fr.syncIntroGit)?.fontSize, isNotNull);
    expect(style(fr.syncIntroGit), style(fr.syncIntroBody));
    await tester.tap(find.byKey(const Key('sync-continue')));
    await tester.pumpAndSettle();
    expect(find.byType(SyncServiceScreen), findsOneWidget);
  });

  testWidgets('CA-S13-4 : GitHub conseillé, configuration manuelle, et aucun '
      'autre service', (tester) async {
    await pumpScreen(tester, const SyncServiceScreen());
    expect(find.byType(InkWell), findsNWidgets(2));
    expect(
      find.descendant(
        of: find.byKey(const Key('sync-service-github')),
        matching: find.text(fr.syncServiceRecommended),
      ),
      findsOneWidget,
    );
    expect(find.textContaining('GitLab'), findsNothing);
    await tester.tap(find.byKey(const Key('sync-service-manual')));
    await tester.pumpAndSettle();
    expect(find.byType(SyncManualScreen), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('sync-service-github')));
    await tester.pumpAndSettle();
    expect(find.text(fr.syncAccountTitle), findsOneWidget);
    expectMainOnRight(tester, 'sync-account-create', 'sync-account-yes');
  });

  testWidgets('CA-S13-3 : la configuration manuelle rappelle le droit '
      'd\'écriture, et va jusqu\'à la synchronisation', (tester) async {
    final notes = await pumpScreen(tester, const SyncManualScreen());
    expect(find.textContaining('avec le droit d\'écriture'), findsOneWidget);
    expect(
      find.textContaining('vos notes ne seront pas synchronisées'),
      findsOneWidget,
    );
    // Un exemple d'adresse est visible dans le champ vide, avant même de le
    // toucher (Bertrand, 23/12/2026).
    final example = find.text('git@example.org:moi/notes.git');
    expect(example, findsOneWidget);
    // Il est gris, pour ne pas passer pour une adresse déjà saisie.
    expect(
      tester.renderObject<RenderParagraph>(example).text.style?.color,
      Colors.white54,
    );
    expect(
      tester
          .widget<AnimatedOpacity>(
            find
                .ancestor(of: example, matching: find.byType(AnimatedOpacity))
                .first,
          )
          .opacity,
      1,
    );
    await tester.enterText(
      find.byKey(const Key('sync-address')),
      'git@example.org:moi/notes.git',
    );
    await tap(tester, 'sync-connect');
    await tester.pumpAndSettle();
    expect(notes.connected, ['git@example.org:moi/notes.git']);
    expect(notes.settings.syncWithGitHub, isFalse);
    expect(find.byType(NotesListScreen), findsOneWidget);
    expect(find.text(fr.syncConnected), findsOneWidget);
  });

  testWidgets('CA-S13-2 : un échec garde l\'adresse saisie', (tester) async {
    final notes = await pumpScreen(tester, const SyncManualScreen());
    notes.connectError = Exception('refus');
    const address = 'git@example.org:moi/notes.git';
    await tester.enterText(find.byKey(const Key('sync-address')), address);
    await tap(tester, 'sync-connect');
    await tester.pumpAndSettle();
    expect(find.text(fr.syncConnectFailed), findsOneWidget);
    // Dans le champ, et non l'exemple, qui a le même texte.
    final field = tester.widget<TextField>(
      find.byKey(const Key('sync-address')),
    );
    expect(field.controller!.text, address);
  });

  testWidgets('GitHub, du code à la synchronisation (CA-S13-13 : en mots '
      'simples)', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    github
      ..installed = false
      ..answers.add(const CodePending());
    final notes = await pumpGitHub(tester);
    expect(find.text(fr.syncStepOf(3)), findsOneWidget);
    expectPlainWords();

    await tap(tester, 'sync-account-yes');
    expect(find.text('ABCD-0001'), findsOneWidget);
    expectPlainWords();
    await tap(tester, 'sync-code-open');
    expect(copied, 'ABCD-0001');
    expect(device.pages, ['https://github.com/login/device']);

    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump();
    expect(find.text(fr.syncInstallTitle), findsOneWidget);
    expect(find.textContaining('All repositories'), findsOneWidget);
    // Même taille que le texte au-dessus (Bertrand, 23/12/2026).
    TextStyle? style(String text) =>
        tester.renderObject<RenderParagraph>(find.text(text)).text.style;
    expect(style(fr.syncInstallHelp), style(fr.syncInstallTitle));
    // L'aide s'arrête à « Install » (Bertrand, 23/12/2026).
    expect(find.textContaining('Only select repositories'), findsNothing);
    expectPlainWords();
    await tap(tester, 'sync-open-github');
    expect(device.pages.last, githubInstallUrl);

    github.installed = true;
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    expect(notes.connected, ['git@github.com:moi/notium-notes.git']);
    expect(notes.settings.syncWithGitHub, isTrue);
    expect(find.byType(NotesListScreen), findsOneWidget);
    expect(find.text('Vos notes sont synchronisées.'), findsOneWidget);
  });

  testWidgets('sans compte : l\'inscription d\'abord, le code au retour', (
    tester,
  ) async {
    github.answers.add(const CodePending());
    await pumpGitHub(tester);
    await tap(tester, 'sync-account-create');
    expect(device.pages, [githubSignUpUrl]);
    expect(find.text(fr.syncAccountCreated), findsOneWidget);
    expect(github.codes, 0, reason: 'le code expirerait pendant ce temps');
    await tap(tester, 'sync-account-continue');
    expect(find.byKey(const Key('sync-code')), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('sans navigateur, l\'adresse à ouvrir est affichée', (
    tester,
  ) async {
    device.hasBrowser = false;
    await pumpGitHub(tester);
    await tap(tester, 'sync-account-create');
    await tester.pump(const Duration(seconds: 1));
    expect(find.text(fr.syncOpenFailed(githubSignUpUrl)), findsOneWidget);
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('CA-S13-11 : un refus est dit, et on peut recommencer', (
    tester,
  ) async {
    github.answers.add(const CodeRefused());
    await pumpGitHub(tester);
    await tap(tester, 'sync-account-yes');
    await tester.pump(const Duration(milliseconds: 20));
    await tester.pump();
    expect(find.text(fr.syncRefused), findsOneWidget);
    expect(find.byKey(const Key('sync-account-yes')), findsOneWidget);
  });

  for (final (state, text, button) in [
    (GitHubSpaceState.public, fr.syncSpacePublic, 'sync-open-github'),
    (GitHubSpaceState.foreign, fr.syncSpaceForeign, 'sync-manual'),
    (GitHubSpaceState.unreachable, fr.syncSpaceUnreachable, 'sync-open-github'),
  ]) {
    testWidgets('CA-S13-7, CA-S13-8 : espace ${state.name}, message et '
        'boutons', (tester) async {
      github.space = state;
      final notes = await pumpGitHub(tester);
      await tap(tester, 'sync-account-yes');
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pump();
      expect(find.text(text), findsOneWidget);
      expect(find.byKey(const Key('sync-retry')), findsOneWidget);
      expect(find.byKey(Key(button)), findsOneWidget);
      expectMainOnRight(tester, 'sync-retry', button);
      expect(notes.connected, isEmpty);
      expectPlainWords();
    });
  }

  testWidgets('demande du 23/12/2026 : le texte des boutons est en gras sur '
      'les écrans de synchronisation', (tester) async {
    void expectBold(int count) {
      final labels = find.descendant(
        of: find.byWidgetPredicate((widget) => widget is ButtonStyleButton),
        matching: find.byType(Text),
      );
      expect(labels, findsNWidgets(count));
      for (final label in labels.evaluate()) {
        final text = find.descendant(
          of: find.byWidget(label.widget),
          matching: find.byType(RichText),
        );
        expect(
          tester.renderObject<RenderParagraph>(text).text.style?.fontWeight,
          FontWeight.bold,
          reason: (label.widget as Text).data,
        );
      }
    }

    await pumpScreen(tester, const SyncSetupScreen());
    expectBold(1);
    await pumpScreen(tester, const SyncManualScreen());
    expectBold(2);
    await pumpScreen(tester, const SyncSettingsScreen(), syncConfigured: true);
    expectBold(2);
    github.answers.add(const CodePending());
    await pumpGitHub(tester);
    expectBold(2);
    await tap(tester, 'sync-account-yes');
    expectBold(1);
    await tester.pumpWidget(const SizedBox());
  });

  group('accès perdu', () {
    testWidgets('CA-S12-4 : l\'icône de la liste mène au message et à '
        '« Reconnecter »', (tester) async {
      final notes = await pumpScreen(
        tester,
        const NotesListScreen(),
        syncConfigured: true,
      );
      await notes.settings.setSyncRemote(
        'git@github.com:moi/notium-notes.git',
        withGitHub: true,
      );
      notes.loseAccess();
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip(fr.syncAccessLost));
      await tester.pumpAndSettle();
      expect(find.byType(SyncSettingsScreen), findsOneWidget);
      expect(find.text(fr.syncAccessLost), findsOneWidget);
      expect(find.byKey(const Key('sync-reconnect')), findsOneWidget);
    });

    testWidgets('CA-S12-5 : hors connexion, pas de « Reconnecter »', (
      tester,
    ) async {
      final notes = await pumpScreen(
        tester,
        const SyncSettingsScreen(),
        syncConfigured: true,
      );
      await notes.settings.setSyncRemote(
        'git@github.com:moi/notium-notes.git',
        withGitHub: true,
      );
      notes.loseAccess();
      notes.syncError = null;
      notes.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('sync-reconnect')), findsNothing);
    });

    testWidgets('CA-S12-7 : en configuration manuelle, le message renvoie à '
        'la clé, sans « Reconnecter »', (tester) async {
      final notes = await pumpScreen(
        tester,
        const SyncSettingsScreen(),
        syncConfigured: true,
      );
      notes.loseAccess();
      await tester.pumpAndSettle();
      expect(find.text(fr.syncAccessLost), findsOneWidget);
      expect(find.text(fr.syncAccessLostManual), findsOneWidget);
      expect(find.byKey(const Key('sync-reconnect')), findsNothing);
      expect(find.byKey(const Key('sync-settings-public-key')), findsOneWidget);
    });

    testWidgets('CA-S12-6 : un espace disparu demande confirmation', (
      tester,
    ) async {
      final notes = await pumpGitHub(tester, reconnecting: true);
      await tester.pump(const Duration(milliseconds: 20));
      await tester.pumpAndSettle();
      expect(find.text(fr.syncSpaceGone), findsOneWidget);
      expectMainOnRight(tester, 'sync-cancel', 'sync-recreate');
      expect(github.calls, isNot(contains('créer')));
      await tap(tester, 'sync-recreate');
      await tester.pumpAndSettle();
      expect(github.calls, contains('créer'));
      expect(notes.connected, hasLength(1));
    });

    testWidgets('CA-S12-8 : dissocier GitHub propose de retirer la clé', (
      tester,
    ) async {
      final notes = await pumpScreen(tester, const SizedBox());
      await notes.settings.setSyncRemote(
        'git@github.com:moi/notium-notes.git',
        withGitHub: true,
      );
      tester
          .state<NavigatorState>(find.byType(Navigator))
          .push(
            MaterialPageRoute<void>(
              builder: (_) => SyncSettingsScreen(device: () => device),
            ),
          );
      await tester.pumpAndSettle();
      expect(find.text(fr.syncChangeService), findsOneWidget);
      await tap(tester, 'sync-disconnect');
      await tester.pumpAndSettle();
      await tap(tester, 'sync-confirm-disconnect');
      await tester.pumpAndSettle();
      expect(notes.disconnects, 1);
      expect(find.textContaining('Notium, Galaxy A54'), findsOneWidget);
      await tap(tester, 'sync-remove-key');
      await tester.pumpAndSettle();
      expect(device.pages, [
        'https://github.com/moi/notium-notes/settings/keys',
      ]);
      expect(find.byType(SyncSettingsScreen), findsNothing);
    });
  });

  testWidgets('écran étroit et grands caractères : rien ne déborde, dans les '
      'deux langues', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    github.answers.add(const CodePending());
    await pumpScreen(tester, const SyncServiceScreen());
    expect(tester.takeException(), isNull);
    await pumpGitHub(tester);
    await tap(tester, 'sync-account-yes');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox());
    // Chaque texte existe aussi en anglais.
    final en = lookupAppLocalizations(const Locale('en'));
    expect(en.syncIntroTitle, isNot(fr.syncIntroTitle));
  });

  group('bug du 23/12/2026 : le bouton de synchronisation est partiellement '
      'masqué par la barre du téléphone', () {
    // Galaxy A54 de Bertrand : barre d'état, trois boutons de navigation, et
    // texte un peu agrandi.
    const ratio = 2.8125;
    const navigationBar = 135.0;
    void usePhone(WidgetTester tester) {
      tester.view.physicalSize = const Size(1080, 2340);
      tester.view.devicePixelRatio = ratio;
      const insets = FakeViewPadding(top: 95, bottom: navigationBar);
      tester.view.padding = insets;
      tester.view.viewPadding = insets;
      tester.platformDispatcher.textScaleFactorTestValue = 1.15;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    }

    const visibleBottom = (2340 - navigationBar) / ratio;

    testWidgets('en bas de page, le bouton est au-dessus de la barre', (
      tester,
    ) async {
      usePhone(tester);
      await pumpScreen(tester, const SyncManualScreen());
      await tester.drag(
        find.byType(SingleChildScrollView),
        const Offset(0, -2000),
      );
      await tester.pumpAndSettle();
      expect(
        tester.getRect(find.byKey(const Key('sync-connect'))).bottom,
        lessThanOrEqualTo(visibleBottom),
      );
    });

    Future<void> loadRealFonts(WidgetTester tester) => tester.runAsync(
      () async {
        for (final (family, path) in [
          ('AppText', 'fonts/text/app-text-regular.ttf'),
          ('AppCode', 'fonts/code/app-code-regular.ttf'),
        ]) {
          final font = FontLoader(family)
            ..addFont(
              Future.value(ByteData.sublistView(File(path).readAsBytesSync())),
            );
          await font.load();
        }
      },
    );

    // En dernier : la vraie police reste chargée pour les tests suivants.
    testWidgets('à l\'ouverture, le bouton est entièrement visible', (
      tester,
    ) async {
      await loadRealFonts(tester);
      usePhone(tester);
      await pumpScreen(tester, const SyncManualScreen());
      final button = tester.getRect(find.byKey(const Key('sync-connect')));
      expect(button.bottom, lessThanOrEqualTo(visibleBottom));
    });

    // Le test précédent, dont la clé est tirée au hasard, échouait environ une
    // fois sur cinq (24/12/2026) : selon la place des « / », où le texte se
    // coupait, la clé prenait une ou deux lignes de plus. Celle-ci en prenait
    // deux.
    testWidgets('et cela quelle que soit la clé de l\'appareil', (
      tester,
    ) async {
      await loadRealFonts(tester);
      usePhone(tester);
      const key =
          'ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAIBPlmMsk/kqn/'
          '87eSXMeVFYIpABF2BYdhsem5WN61YHD notium';
      await pumpScreen(
        tester,
        const SyncManualScreen(),
        keys: const SshKeyPair(publicKey: key, privateKey: 'inutilisée'),
      );
      expect(find.text(key), findsOneWidget);
      final button = tester.getRect(find.byKey(const Key('sync-connect')));
      expect(button.bottom, lessThanOrEqualTo(visibleBottom));
    });
  });
}
