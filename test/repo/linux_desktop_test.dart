// Bug signalé le 18/12/2026 : le logo de Notium n'apparaissait pas pour
// l'application. Sous GNOME Wayland, le dock prend l'icône dans le fichier
// .desktop qui porte l'identifiant de l'application ; il n'y en avait pas.
// Ces tests vérifient le fichier, son installation avec le bundle Linux et le
// script qui l'installe pour l'utilisateur (spec §5.3).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

const _desktop = 'linux/packaging/org.notium.notium.desktop';
const _script = 'linux/packaging/install-desktop-entry.sh';
const _devId = 'org.notium.notium.dev';
const _devDesktop = 'linux/packaging/$_devId.desktop';
const _sizes = [16, 24, 32, 48, 64, 128, 256, 512];

/// Valeur de `set(<name> "...")` dans linux/CMakeLists.txt.
String _cmakeValue(String name) =>
    RegExp('set\\($name "([^"]+)"\\)')
        .firstMatch(File('linux/CMakeLists.txt').readAsStringSync())![1]!;

/// Clés du groupe [Desktop Entry], sans les traductions.
Map<String, String> _entries(String text) => {
  for (final line in text.split('\n'))
    if (RegExp(r'^([A-Za-z]+)=(.*)$').firstMatch(line) case final m?)
      m[1]!: m[2]!,
};

bool get _hasValidator =>
    Process.runSync('sh', [
      '-c',
      'command -v desktop-file-validate',
    ]).exitCode ==
    0;

void _expectValid(String path) {
  if (!_hasValidator) return;
  final result = Process.runSync('desktop-file-validate', [path]);
  expect(result.exitCode, 0, reason: '${result.stdout}${result.stderr}');
  expect('${result.stdout}', isNot(contains('error')));
}

void main() {
  final appId = _cmakeValue('APPLICATION_ID');

  test('bug du 18/12/2026 : le .desktop porte l\'identifiant de l\'application '
      'et son icône', () {
    expect(appId, 'org.notium.notium');
    expect(File(_desktop).existsSync(), isTrue);
    expect(_desktop.split('/').last, '$appId.desktop');
    final entries = _entries(File(_desktop).readAsStringSync());
    expect(entries['Type'], 'Application');
    expect(entries['Name'], 'Notium');
    expect(entries['Icon'], appId);
    expect(entries['StartupWMClass'], appId);
    expect(entries['Terminal'], 'false');
    _expectValid(_desktop);

    // La fenêtre annonce ce même identifiant (app_id Wayland, WM_CLASS X11).
    final runner = File('linux/runner/my_application.cc').readAsStringSync();
    expect(runner, contains('g_set_prgname(APPLICATION_ID)'));
  });

  test('le bundle Linux contient le .desktop et le script d\'installation', () {
    final cmake = File('linux/CMakeLists.txt').readAsStringSync();
    expect(
      cmake,
      contains(
        'install(FILES "\${CMAKE_CURRENT_SOURCE_DIR}/packaging/'
        '\${APPLICATION_ID}.desktop"\n  DESTINATION "\${INSTALL_BUNDLE_DATA_DIR}"',
      ),
    );
    expect(
      cmake,
      contains(
        'install(PROGRAMS "\${CMAKE_CURRENT_SOURCE_DIR}/packaging/'
        'install-desktop-entry.sh"\n  DESTINATION "\${CMAKE_INSTALL_PREFIX}"',
      ),
    );
  });

  test('demande du 19/12/2026 : Notium dev a son propre identifiant sous '
      'Linux, son titre et ses icônes', () {
    final cmake = File('linux/CMakeLists.txt').readAsStringSync();
    final dev = cmake.substring(
      cmake.indexOf('if(NOT NOTIUM_DEV_AT EQUAL -1)'),
    );
    expect(dev, contains('set(APPLICATION_ID "$_devId")'));
    expect(dev, contains('set(NOTIUM_WINDOW_TITLE "Notium dev")'));
    expect(dev, contains('../logos/linux-dev/'));
    // Le choix se fait avant l'ajout du programme, qui reçoit l'identifiant.
    expect(
      cmake.indexOf('if(NOT NOTIUM_DEV_AT EQUAL -1)'),
      lessThan(cmake.indexOf('add_subdirectory("runner")')),
    );
    expect(
      File('linux/runner/my_application.cc').readAsStringSync(),
      contains('gtk_window_set_title(window, NOTIUM_WINDOW_TITLE)'),
    );
    final entries = _entries(File(_devDesktop).readAsStringSync());
    expect(entries['Name'], 'Notium dev');
    expect(entries['Icon'], _devId);
    expect(entries['StartupWMClass'], _devId);
    _expectValid(_devDesktop);
  });

  group('script d\'installation', () {
    late Directory temp;
    late Directory data;

    /// Un bundle minimal dans [name] : exécutable, .desktop et icônes ; ceux
    /// de Notium dev avec [dev].
    Directory fakeBundle(String name, {bool dev = false}) {
      final bundle = Directory('${temp.path}/$name')
        ..createSync(recursive: true);
      File('${bundle.path}/notium').writeAsStringSync('#!/bin/sh\n');
      Process.runSync('chmod', ['+x', '${bundle.path}/notium']);
      File(_script).copySync('${bundle.path}/install-desktop-entry.sh');
      Directory('${bundle.path}/data/icons').createSync(recursive: true);
      if (dev) {
        File(_devDesktop).copySync('${bundle.path}/data/$_devId.desktop');
      } else {
        File(_desktop).copySync('${bundle.path}/data/$appId.desktop');
      }
      for (final file in Directory(
        dev ? 'logos/linux-dev' : 'logos/linux',
      ).listSync().whereType<File>()) {
        file.copySync(
          '${bundle.path}/data/icons/${file.uri.pathSegments.last}',
        );
      }
      return bundle;
    }

    ProcessResult run(
      Directory bundle, [
      List<String> args = const [],
      String? pathPrefix,
    ]) => Process.runSync(
      'sh',
      ['${bundle.path}/install-desktop-entry.sh', ...args],
      environment: {
        'HOME': '${temp.path}/home',
        'XDG_DATA_HOME': data.path,
        'PATH': [
          ?pathPrefix,
          Platform.environment['PATH'] ?? '/usr/bin:/bin',
        ].join(':'),
      },
      includeParentEnvironment: false,
    );

    setUp(() {
      temp = Directory.systemTemp.createTempSync('notium_desktop');
      data = Directory('${temp.path}/data');
    });
    tearDown(() => temp.deleteSync(recursive: true));

    test('installe le .desktop et les icônes chez l\'utilisateur, puis les '
        'retire', () {
      // Un espace et un % dans le chemin, comme dans « Mes applis 100% ».
      final bundle = fakeBundle('Mes applis 100%/notium');
      final result = run(bundle);
      expect(result.exitCode, 0, reason: '${result.stderr}');

      final installed = File('${data.path}/applications/$appId.desktop');
      final entries = _entries(installed.readAsStringSync());
      final real = bundle.resolveSymbolicLinksSync().replaceAll('%', '%%');
      expect(entries['Exec'], '"$real/notium"');
      expect(entries['Icon'], appId);
      expect(installed.readAsStringSync(), isNot(contains('\n# ')));
      _expectValid(installed.path);
      for (final size in _sizes) {
        final icon = File(
          '${data.path}/icons/hicolor/${size}x$size/apps/$appId.png',
        );
        expect(
          icon.readAsBytesSync(),
          File('logos/linux/linux-app-icon_${size}x$size.png')
              .readAsBytesSync(),
        );
      }
      expect(
        File('${data.path}/icons/hicolor/scalable/apps/$appId.svg')
            .existsSync(),
        isTrue,
      );

      // Relancé depuis un autre dossier, il met le chemin à jour.
      final moved = fakeBundle('ailleurs');
      expect(run(moved).exitCode, 0);
      expect(
        _entries(installed.readAsStringSync())['Exec'],
        '"${moved.resolveSymbolicLinksSync()}/notium"',
      );

      expect(run(moved, ['--uninstall']).exitCode, 0);
      expect(installed.existsSync(), isFalse);
      expect(
        File('${data.path}/icons/hicolor/256x256/apps/$appId.png').existsSync(),
        isFalse,
      );
    });

    test('demande du 19/12/2026 : Notium dev s\'installe à côté de Notium, '
        'avec son entrée, ses icônes #FFB600, et se retire seul', () {
      expect(run(fakeBundle('stable')).exitCode, 0);
      final dev = fakeBundle('dev', dev: true);
      final result = run(dev);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect('${result.stdout}', contains('Notium dev'));

      final stable = File('${data.path}/applications/$appId.desktop');
      final installed = File('${data.path}/applications/$_devId.desktop');
      expect(stable.existsSync(), isTrue);
      final entries = _entries(installed.readAsStringSync());
      expect(entries['Name'], 'Notium dev');
      expect(entries['Icon'], _devId);
      expect(entries['Exec'], '"${dev.resolveSymbolicLinksSync()}/notium"');
      _expectValid(installed.path);
      for (final size in _sizes) {
        final apps = '${data.path}/icons/hicolor/${size}x$size/apps';
        expect(
          File('$apps/$_devId.png').readAsBytesSync(),
          File('logos/linux-dev/linux-app-icon_${size}x$size.png')
              .readAsBytesSync(),
        );
        expect(
          File('$apps/$appId.png').readAsBytesSync(),
          File('logos/linux/linux-app-icon_${size}x$size.png')
              .readAsBytesSync(),
        );
      }

      expect(run(dev, ['--uninstall']).exitCode, 0);
      expect(installed.existsSync(), isFalse);
      expect(stable.existsSync(), isTrue);
    });

    test('bug du 19/12/2026 : Notium dev sans logo, le script refait un '
        'icon-theme.cache périmé même sans index.theme', () {
      // Un faux gtk-update-icon-cache note ses arguments.
      final bin = Directory('${temp.path}/bin')..createSync();
      final log = File('${temp.path}/gtk.log');
      File('${bin.path}/gtk-update-icon-cache')
          .writeAsStringSync('#!/bin/sh\necho "\$@" >>"${log.path}"\n');
      Process.runSync('chmod', ['+x', '${bin.path}/gtk-update-icon-cache']);

      // Sans cache ni index.theme, GTK lit les dossiers : rien à refaire.
      expect(run(fakeBundle('stable'), const [], bin.path).exitCode, 0);
      expect(log.existsSync(), isFalse);

      // Le cache d'hier ignore org.notium.notium.dev : il faut le refaire.
      final hicolor = '${data.path}/icons/hicolor';
      File('$hicolor/icon-theme.cache').writeAsStringSync('ancien');
      expect(File('$hicolor/index.theme').existsSync(), isFalse);
      final result = run(fakeBundle('dev', dev: true), const [], bin.path);
      expect(result.exitCode, 0, reason: '${result.stderr}');
      final args = log.readAsStringSync().trim().split(' ');
      expect(args, containsAll(['-f', '-t']));
      expect(args.last, hicolor);
    });

    test('refuse un chemin qu\'il faudrait échapper, sans rien écrire', () {
      final bundle = fakeBundle(r'prix $5/notium');
      final result = run(bundle);
      expect(result.exitCode, isNot(0));
      expect(data.existsSync(), isFalse);
    });

    test('refuse de tourner hors du bundle', () {
      final alone = Directory('${temp.path}/seul')..createSync();
      File(_script).copySync('${alone.path}/install-desktop-entry.sh');
      final result = run(alone);
      expect(result.exitCode, isNot(0));
      expect(data.existsSync(), isFalse);
    });
  }, skip: Platform.isLinux ? false : 'Linux seulement');
}
