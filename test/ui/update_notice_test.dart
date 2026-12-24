// Annonce des nouvelles versions dans le menu et les réglages (§8.5, D-62).
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/app/settings/app_settings.dart';
import 'package:notium/app/update_check.dart';
import 'package:notium/core/updates/version_number.dart';
import 'package:notium/ui/screens/settings_screen.dart';
import 'package:notium/ui/widgets/app_drawer.dart';

import '../fakes.dart';
import 'helpers.dart';

final _notice = find.byKey(const Key('drawer-update'));

void main() {
  late FakeDevice device;
  setUp(() => device = FakeDevice());

  Future<void> openMenu(
    WidgetTester tester, {
    String? latest,
    int failedDays = 0,
  }) async {
    final key = GlobalKey<ScaffoldState>();
    await pumpScreen(
      tester,
      Scaffold(
        key: key,
        drawer: AppDrawer(
          device: () => device,
          installed: () => VersionNumber.tryParse('2.1.0'),
        ),
      ),
    );
    await SettingsScope.of(key.currentContext!).setUpdateCheck(
      UpdateCheckState(
        latest: latest == null ? null : VersionNumber.tryParse(latest),
        failedDays: {for (var i = 1; i <= failedDays; i++) '2027-01-0$i'},
      ),
    );
    key.currentState!.openDrawer();
    await tester.pumpAndSettle();
  }

  testWidgets('CA-8.5-1 et CA-8.5-6 : une version plus récente, tout en bas du '
      'menu, ouvre notium.org', (tester) async {
    await openMenu(tester, latest: '2.2.0');
    expect(find.text('Version 2.2.0 disponible'), findsOneWidget);
    final menu = tester.getRect(find.byType(Drawer));
    expect(tester.getRect(_notice).bottom, menu.bottom);
    expect(
      tester.getRect(_notice).top,
      greaterThan(tester.getRect(find.text(fr.settingsTitle)).bottom),
    );
    await tester.tap(_notice);
    await tester.pumpAndSettle();
    expect(device.pages, ['https://notium.org/']);
  });

  testWidgets('demande du 24/12/2026 : une icône de lien suit le texte', (
    tester,
  ) async {
    await openMenu(tester, latest: '2.2.0');
    final icon = find.descendant(
      of: _notice,
      matching: find.byIcon(Icons.open_in_new),
    );
    final text = tester.getRect(find.text('Version 2.2.0 disponible'));
    expect(tester.getRect(icon).left - text.right, inInclusiveRange(0, 10));
    await tester.tap(icon);
    await tester.pumpAndSettle();
    expect(device.pages, ['https://notium.org/']);
  });

  testWidgets('CA-8.5-1 : rien pour une version égale ou plus ancienne', (
    tester,
  ) async {
    await openMenu(tester, latest: '2.1.0');
    expect(_notice, findsNothing);
    await openMenu(tester, latest: '2.0.9');
    expect(_notice, findsNothing);
  });

  testWidgets('CA-8.5-5 et CA-8.5-6 : l\'échec ouvre GitHub', (tester) async {
    await openMenu(tester, failedDays: 6);
    expect(_notice, findsNothing);
    await openMenu(tester, failedDays: 7);
    expect(find.text(fr.drawerUpdateCheckFailed), findsOneWidget);
    await tester.tap(_notice);
    await tester.pumpAndSettle();
    expect(device.pages, ['https://github.com/notium/notium/releases/latest']);
  });

  testWidgets('sans navigateur, l\'adresse est affichée', (tester) async {
    device.hasBrowser = false;
    await openMenu(tester, latest: '2.2.0');
    await tester.tap(_notice);
    await tester.pumpAndSettle();
    expect(find.text(fr.syncOpenFailed('https://notium.org/')), findsOneWidget);
  });

  testWidgets('sur un petit écran, l\'annonce reste visible en bas', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(640, 480)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);
    await openMenu(tester, latest: '2.2.0');
    expect(tester.getRect(_notice).bottom, 240);
    expect(tester.takeException(), isNull);
  });

  test('CA-8.5-6 : page dans la langue de l\'interface', () {
    expect(downloadPage('fr'), 'https://notium.org/');
    expect(downloadPage('en'), 'https://notium.org/en/');
  });

  testWidgets('CA-8.5-7 : le réglage est activé par défaut et se désactive', (
    tester,
  ) async {
    await pumpScreen(tester, const SettingsScreen());
    final tile = find.byKey(const Key('settings-check-updates'));
    await tester.scrollUntilVisible(
      tile,
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(
      find.text(
        'Une fois par jour, Notium consulte notium.org. Aucune donnée sur '
        'vous ou vos notes n\'est envoyée.',
      ),
      findsOneWidget,
    );
    expect(tester.widget<SwitchListTile>(tile).value, isTrue);
    await tester.ensureVisible(tile);
    await tester.pumpAndSettle();
    await tester.tap(tile);
    await tester.pumpAndSettle();
    expect(tester.widget<SwitchListTile>(tile).value, isFalse);
    expect(SettingsScope.of(tester.element(tile)).checkUpdates, isFalse);
  });
}
