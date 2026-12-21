// « Notium dev » à côté de « Notium » sur le téléphone (demande de Bertrand
// du 19/12/2026) : --dart-define=NOTIUM_CHANNEL=dev change l'identifiant, le
// nom et le logo Android, et le nom affiché dans l'application.
import 'dart:io';

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/app/app_version.dart';
import 'package:notium/ui/widgets/app_drawer.dart';

import 'logos_test.dart' show pngSize;

void main() {
  final gradle = File('android/app/build.gradle.kts').readAsStringSync();
  final manifest = File('android/app/src/main/AndroidManifest.xml')
      .readAsStringSync();
  const res = 'android/app/src/main/res';

  test('la variante dev a son propre identifiant, nom et logo', () {
    expect(gradle, contains('findProperty("dart-defines")'));
    expect(gradle, contains('dartDefines["NOTIUM_CHANNEL"] == "dev"'));
    expect(
      gradle,
      contains(
        'applicationId = if (devChannel) "org.notium.notium.dev" '
        'else "org.notium.notium"',
      ),
    );
    expect(gradle, contains('if (devChannel) "Notium dev" else "Notium"'));
    expect(gradle, contains('"@mipmap/ic_launcher_dev"'));
  });

  test('le manifeste prend le nom et le logo de la variante', () {
    expect(manifest, contains(r'android:label="${appLabel}"'));
    expect(manifest, contains(r'android:icon="${appIcon}"'));
  });

  test('le logo dev existe pour toutes les versions d\'Android', () {
    for (final dir in ['mipmap', 'mipmap-anydpi-v26', 'mipmap-anydpi-v33']) {
      expect(
        File('$res/$dir/ic_launcher_dev.xml').existsSync(),
        isTrue,
        reason: dir,
      );
    }
    final colors = File('$res/values/colors.xml').readAsStringSync();
    expect(colors, contains('name="notium_dev_icon_background"'));
  });

  // Fond #FFB600 demandé le 19/12/2026, puis #D9A33A, la nouvelle couleur
  // d'accent, le 21/12/2026. Le logo de Notium garde son fond #303030.
  group('demande du 21/12/2026 : fond du logo de Notium dev en #D9A33A', () {
    test('Android : fond de l\'icône adaptative', () {
      final colors = File('$res/values/colors.xml').readAsStringSync();
      expect(
        colors,
        contains('<color name="notium_dev_icon_background">#D9A33A</color>'),
      );
    });

    test('PC : icônes dev de mêmes noms et dimensions, fond #D9A33A', () async {
      final stable = Directory('logos/linux').listSync().whereType<File>();
      for (final file in stable) {
        final name = file.uri.pathSegments.last;
        final dev = File('logos/linux-dev/$name');
        expect(dev.existsSync(), isTrue, reason: name);
        if (name.endsWith('.png')) {
          expect(pngSize(dev.path), pngSize(file.path), reason: name);
        } else {
          expect(dev.readAsStringSync(), contains('fill="#D9A33A"'));
        }
      }
      // Pixel en haut de la tuile, au-dessus de la vague.
      final bytes = File('logos/linux-dev/linux-app-icon_128x128.png')
          .readAsBytesSync();
      final pixel = await decodePixel(bytes, 64, 20);
      expect(pixel, [0xD9, 0xA3, 0x3A, 0xFF]);
      // Seul le fond du logo de Notium dev change, pas celui de Notium.
      final stablePixel = await decodePixel(
        File('logos/linux/linux-app-icon_128x128.png').readAsBytesSync(),
        64,
        20,
      );
      expect(stablePixel, [0x30, 0x30, 0x30, 0xFF]);
    });

    test('PC : le build Linux dev installe les icônes de logos/linux-dev/', () {
      final cmake = File('linux/CMakeLists.txt').readAsStringSync();
      expect(cmake, contains('../logos/linux-dev/'));
      // Le --dart-define tel que Flutter l'écrit dans generated_config.cmake.
      expect(cmake, contains(base64.encode(utf8.encode('NOTIUM_CHANNEL=dev'))));
    });

    test('PC : le menu montre le logo dev pour Notium dev seulement', () {
      expect(drawerLogoFor(channel: 'dev'), drawerDevLogoAsset);
      expect(drawerLogoFor(channel: ''), drawerLogoAsset);
      final pubspec = File('pubspec.yaml').readAsStringSync();
      expect(pubspec, contains('- $drawerDevLogoAsset'));
    });
  });

  test('le nom affiché porte « dev » pour la variante dev seulement', () {
    expect(appDisplayName('Notium', channel: 'dev'), 'Notium dev');
    expect(appDisplayName('Notium', channel: ''), 'Notium');
    expect(appDisplayName('Notium', channel: 'stable'), 'Notium');
  });
}

/// Couleur RGBA du pixel ([x], [y]) d'une image PNG.
Future<List<int>> decodePixel(List<int> png, int x, int y) async {
  final codec = await ui.instantiateImageCodec(Uint8List.fromList(png));
  final image = (await codec.getNextFrame()).image;
  final data = (await image.toByteData())!;
  final at = (y * image.width + x) * 4;
  return [for (var i = 0; i < 4; i++) data.getUint8(at + i)];
}
