// Logos (spécification §5.3, D-38) : CA-5.3-1, CA-5.3-2, CA-5.3-3.
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';

/// Fichiers attendus dans logos/, avec leurs dimensions (largeur, hauteur).
/// Une dimension nulle désigne un fichier vectoriel (SVG).
const expectedLogos = {
  'logos/source/logo-master-vector.svg': (0, 0),
  'logos/source/logo-wide-white-on-transparent_1024x348.png': (1024, 348),
  'logos/source/logo-wide-black-on-transparent_1024x348.png': (1024, 348),
  'logos/android/android-adaptive-foreground_432x432.png': (432, 432),
  'logos/android/android-adaptive-background_432x432.png': (432, 432),
  'logos/android/android-adaptive-monochrome_432x432.png': (432, 432),
  'logos/android/android-google-play-store_512x512.png': (512, 512),
  'logos/android/android-splash-screen-icon_1152x1152.png': (1152, 1152),
  'logos/linux/linux-app-icon_16x16.png': (16, 16),
  'logos/linux/linux-app-icon_24x24.png': (24, 24),
  'logos/linux/linux-app-icon_32x32.png': (32, 32),
  'logos/linux/linux-app-icon_48x48.png': (48, 48),
  'logos/linux/linux-app-icon_64x64.png': (64, 64),
  'logos/linux/linux-app-icon_128x128.png': (128, 128),
  'logos/linux/linux-app-icon_256x256.png': (256, 256),
  'logos/linux/linux-app-icon_512x512.png': (512, 512),
  'logos/linux/linux-app-icon_scalable.svg': (0, 0),
};

const windowsIco = 'logos/windows/windows-app-icon_multi-size.ico';
const windowsIcoSizes = [16, 24, 32, 48, 64, 128, 256];

/// Ressources des plateformes qui sont des copies conformes de logos/.
const platformCopies = {
  'android/app/src/main/res/drawable-xxxhdpi/ic_launcher_foreground.png':
      'logos/android/android-adaptive-foreground_432x432.png',
  'android/app/src/main/res/drawable-xxxhdpi/ic_launcher_background.png':
      'logos/android/android-adaptive-background_432x432.png',
  'android/app/src/main/res/drawable-xxxhdpi/ic_launcher_monochrome.png':
      'logos/android/android-adaptive-monochrome_432x432.png',
  'android/app/src/main/res/drawable-xxxhdpi/splash_icon.png':
      'logos/android/android-splash-screen-icon_1152x1152.png',
  'windows/runner/resources/app_icon.ico': windowsIco,
};

/// Icônes Android pour les versions sans icône adaptative, réduites depuis
/// logos/ par tool/update_icons.sh.
const legacyAndroidIcons = {
  'mdpi': 48,
  'hdpi': 72,
  'xhdpi': 96,
  'xxhdpi': 144,
  'xxxhdpi': 192,
};

const _pngSignature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

/// Dimensions lues dans l'en-tête IHDR d'un PNG.
(int, int) pngSize(String path) {
  final bytes = File(path).readAsBytesSync();
  expect(bytes.sublist(0, 8), _pngSignature, reason: '$path : pas un PNG');
  final data = ByteData.sublistView(bytes);
  return (data.getUint32(16), data.getUint32(20));
}

/// Tailles (carrées) des images d'un fichier ICO.
List<int> icoSizes(String path) {
  final data = ByteData.sublistView(File(path).readAsBytesSync());
  expect(data.getUint16(0, Endian.little), 0, reason: '$path : pas un ICO');
  expect(data.getUint16(2, Endian.little), 1, reason: '$path : pas un ICO');
  final count = data.getUint16(4, Endian.little);
  return [
    for (var i = 0; i < count; i++)
      // Une largeur de 0 signifie 256 pixels.
      data.getUint8(6 + i * 16) == 0 ? 256 : data.getUint8(6 + i * 16),
  ];
}

bool sameBytes(String a, String b) {
  final x = File(a).readAsBytesSync();
  final y = File(b).readAsBytesSync();
  if (x.length != y.length) return false;
  for (var i = 0; i < x.length; i++) {
    if (x[i] != y[i]) return false;
  }
  return true;
}

void main() {
  test('CA-5.3-1 : chaque logo existe avec le format et les dimensions', () {
    for (final MapEntry(key: path, value: size) in expectedLogos.entries) {
      expect(File(path).existsSync(), isTrue, reason: '$path manquant');
      if (path.endsWith('.svg')) {
        expect(
          File(path).readAsStringSync(),
          contains('<svg'),
          reason: '$path : pas un SVG',
        );
      } else {
        expect(pngSize(path), size, reason: '$path : mauvaises dimensions');
      }
    }
    expect(icoSizes(windowsIco), windowsIcoSizes);
  });

  test('CA-5.3-2 : les ressources des plateformes viennent de logos/', () {
    for (final MapEntry(key: copy, value: source) in platformCopies.entries) {
      expect(File(copy).existsSync(), isTrue, reason: '$copy manquant');
      expect(
        sameBytes(copy, source),
        isTrue,
        reason: '$copy diffère de $source : lancer tool/update_icons.sh',
      );
    }
    for (final MapEntry(key: density, value: size)
        in legacyAndroidIcons.entries) {
      final path = 'android/app/src/main/res/mipmap-$density/ic_launcher.png';
      expect(pngSize(path), (size, size), reason: path);
    }
    // Linux installe directement logos/linux/.
    expect(
      File('linux/CMakeLists.txt').readAsStringSync(),
      contains('../logos/linux/'),
    );
  });

  test('CA-5.3-3 : un logo provisoire avertit sans faire échouer', () {
    final readme = File('logos/README.md').readAsLinesSync();
    final placeholders = readme
        .where((l) => l.startsWith('|') && l.contains('placeholder'))
        .map((l) => l.split('|')[1].trim().replaceAll('`', ''))
        .toList();
    if (placeholders.isNotEmpty) {
      // ignore: avoid_print
      print(
        'AVERTISSEMENT : logos encore provisoires : '
        '${placeholders.join(', ')}',
      );
    }
    // Ce test ne vérifie que la lecture du README : il ne doit jamais
    // échouer à cause d'un logo provisoire (D-38).
    expect(readme, isNotEmpty);
  });
}
