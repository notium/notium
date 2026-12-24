// Vérification quotidienne des nouvelles versions (§8.5, D-62).
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/app/settings/app_settings.dart';
import 'package:notium/app/settings/preferences_store.dart';
import 'package:notium/app/update_check.dart';
import 'package:notium/core/updates/latest_version.dart';
import 'package:notium/core/updates/version_number.dart';

class _Source implements LatestVersionSource {
  String? latest;
  int reads = 0;
  Completer<void>? gate;

  @override
  Future<VersionNumber?> read() async {
    reads++;
    await gate?.future;
    return latest == null ? null : VersionNumber.tryParse(latest!);
  }
}

void main() {
  late MemoryPreferencesStore store;
  late AppSettings settings;
  late _Source source;
  late DateTime now;
  final installed = VersionNumber.tryParse('2.1.0');

  setUp(() async {
    store = MemoryPreferencesStore();
    settings = await AppSettings.load(store);
    source = _Source();
    now = DateTime(2027, 1, 4, 9);
  });

  UpdateChecker checker({VersionNumber? version}) => UpdateChecker(
    settings: settings,
    source: source,
    installed: version ?? installed,
    now: () => now,
  );

  String? announced([String version = '2.1.0']) =>
      switch (updateNotice(settings, VersionNumber.tryParse(version))) {
        UpdateAvailable(:final version) => '$version',
        UpdateCheckFailing() => 'échec',
        null => null,
      };

  /// Un essai par jour, pendant [days] jours.
  Future<void> days(int days) async {
    for (var i = 0; i < days; i++) {
      await checker().check();
      now = now.add(const Duration(hours: 25));
    }
  }

  test('CA-8.5-1 : seule une version plus récente est annoncée', () async {
    source.latest = '2.2.0';
    await checker().check();
    expect(announced(), '2.2.0');
    expect(announced('2.2.0'), isNull);
    expect(announced('2.10.0'), isNull);
  });

  test('CA-8.5-4 : rien pendant 24 h, après une réussite comme après un '
      'échec', () async {
    for (final latest in ['2.2.0', null]) {
      source
        ..latest = latest
        ..reads = 0;
      await checker().check();
      now = now.add(const Duration(hours: 23, minutes: 59));
      await checker().check();
      expect(source.reads, 1);
      now = now.add(const Duration(minutes: 1));
      await checker().check();
      expect(source.reads, 2);
      now = now.add(const Duration(days: 2));
    }
  });

  test('deux appels en même temps : une seule requête', () async {
    source.gate = Completer();
    final one = checker();
    final both = [one.check(), one.check()];
    source.gate!.complete();
    await Future.wait(both);
    expect(source.reads, 1);
  });

  test('une date dans le futur ne bloque pas la vérification', () async {
    await checker().check();
    now = now.subtract(const Duration(days: 400));
    await checker().check();
    expect(source.reads, 2);
  });

  test('CA-8.5-5 : l\'échec est signalé au septième jour', () async {
    await days(6);
    expect(announced(), isNull);
    await days(1);
    expect(announced(), 'échec');
    // Une réussite l'efface et remet le compte à zéro.
    source.latest = '2.1.0';
    await days(1);
    expect(announced(), isNull);
    source.latest = null;
    await days(6);
    expect(announced(), isNull);
    await days(1);
    expect(announced(), 'échec');
  });

  test('CA-8.5-5 : plusieurs échecs le même jour comptent une fois', () async {
    for (var i = 0; i < 10; i++) {
      // L'horloge recule : chaque essai a lieu, toujours le même jour.
      now = DateTime(2027, 1, 4, 20 - i);
      await checker().check();
    }
    expect(source.reads, 10);
    expect(settings.updateCheck.failedDays, {'2027-01-04'});
  });

  test('CA-8.5-5 : les jours sans essai ne comptent pas', () async {
    await checker().check();
    now = now.add(const Duration(days: 30));
    await checker().check();
    expect(settings.updateCheck.failedDays, hasLength(2));
    expect(announced(), isNull);
  });

  test('une version déjà connue l\'emporte sur l\'échec', () async {
    source.latest = '2.2.0';
    await days(1);
    source.latest = null;
    await days(8);
    expect(announced(), '2.2.0');
  });

  test('CA-8.5-7 : activé par défaut ; désactivé, aucune requête ni '
      'indication', () async {
    expect(settings.checkUpdates, isTrue);
    source.latest = '2.2.0';
    await checker().check();
    await settings.setCheckUpdates(false);
    expect(announced(), isNull);
    expect(settings.updateCheck.latest, isNull);
    now = now.add(const Duration(days: 2));
    await checker().check();
    expect(source.reads, 1);
    // Le choix est gardé au lancement suivant.
    expect((await AppSettings.load(store)).checkUpdates, isFalse);
  });

  test('CA-8.5-7 : désactivé pendant la requête, rien n\'est gardé', () async {
    source
      ..latest = '2.2.0'
      ..gate = Completer();
    final check = checker().check();
    await settings.setCheckUpdates(false);
    source.gate!.complete();
    await check;
    expect(settings.updateCheck.latest, isNull);
    expect(settings.updateCheck.lastAttempt, isNull);
  });

  test('CA-8.5-8 : Notium dev et les constructions sans numéro ne vérifient '
      'rien', () async {
    expect(publishedVersion(version: '2.1.0', channel: 'dev'), isNull);
    expect(publishedVersion(version: '2.1.0-dev', channel: ''), isNull);
    expect(publishedVersion(version: '2.1.0', channel: ''), installed);
    await UpdateChecker(
      settings: settings,
      source: source,
      installed: null,
    ).check();
    expect(source.reads, 0);
  });

  test('CA-8.5-11 : l\'annonce disparaît une fois la version installée, sans '
      'nouvelle vérification', () async {
    source.latest = '2.2.0';
    await checker().check();
    final restarted = await AppSettings.load(store);
    expect(updateNotice(restarted, installed), isA<UpdateAvailable>());
    expect(updateNotice(restarted, VersionNumber.tryParse('2.2.0')), isNull);
  });

  test('des données illisibles sont ignorées', () async {
    for (final broken in <Object>[
      'texte',
      {'lastAttempt': 3, 'latest': '<html>', 'failedDays': 'x'},
      {
        'lastAttempt': 'hier',
        'latest': 2,
        'failedDays': [1, null],
      },
    ]) {
      settings = await AppSettings.load(
        MemoryPreferencesStore({'updateCheck': broken}),
      );
      expect(announced(), isNull);
      expect(settings.updateCheck.lastAttempt, isNull);
    }
  });

  test('les réglages enregistrés en même temps sont tous gardés', () async {
    final folder = Directory.systemTemp.createTempSync('notium_prefs');
    addTearDown(() => folder.deleteSync(recursive: true));
    final file = JsonFilePreferencesStore(directory: () async => folder);
    settings = await AppSettings.load(file);
    source.latest = '2.2.0';
    await Future.wait([
      checker().check(),
      settings.setDefaultFolder('Maison'),
      settings.completeOnboarding(),
      settings.setAuthor(name: 'Moi'),
    ]);
    final reloaded = await AppSettings.load(file);
    expect(reloaded.updateCheck.latest.toString(), '2.2.0');
    expect(reloaded.defaultFolder, 'Maison');
    expect(reloaded.onboardingDone, isTrue);
    expect(reloaded.authorName, 'Moi');
  });
}
