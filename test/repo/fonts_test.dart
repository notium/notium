// Polices (spécification §5.4) : CA-5.4-1, CA-5.4-2.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:yaml/yaml.dart';

const expectedFonts = {
  'AppText': [
    'fonts/text/app-text-regular.ttf',
    'fonts/text/app-text-italic.ttf',
  ],
  'AppCode': [
    'fonts/code/app-code-regular.ttf',
    'fonts/code/app-code-italic.ttf',
  ],
};

void main() {
  test('CA-5.4-1 : chaque police existe et est un TrueType valide', () {
    for (final path in expectedFonts.values.expand((p) => p)) {
      final file = File(path);
      expect(file.existsSync(), isTrue, reason: '$path manquant');
      final header = file.openSync()..setPositionSync(0);
      final magic = header.readSync(4);
      header.closeSync();
      // Version sfnt TrueType : 0x00010000.
      expect(magic, [0x00, 0x01, 0x00, 0x00], reason: '$path : pas un .ttf');
    }
  });

  test('CA-5.4-1 : chaque police est déclarée dans le pubspec', () {
    final pubspec =
        loadYaml(File('pubspec.yaml').readAsStringSync()) as YamlMap;
    final fonts = (pubspec['flutter'] as YamlMap)['fonts'] as YamlList;
    final declared = {
      for (final family in fonts.cast<YamlMap>())
        family['family'] as String: [
          for (final f in (family['fonts'] as YamlList).cast<YamlMap>())
            f['asset'] as String,
        ],
    };
    expect(declared, expectedFonts);
  });

  test('CA-5.4-2 : une police provisoire avertit sans faire échouer', () {
    final readme = File('fonts/README.md').readAsLinesSync();
    final placeholders = readme
        .where((l) => l.startsWith('|') && l.contains('placeholder'))
        .map((l) => l.split('|')[1].trim().replaceAll('`', ''))
        .toList();
    if (placeholders.isNotEmpty) {
      // ignore: avoid_print
      print(
        'AVERTISSEMENT : polices encore provisoires : '
        '${placeholders.join(', ')}',
      );
    }
    // Ce test ne vérifie que la lecture du README : il ne doit jamais
    // échouer à cause d'une police provisoire (D-43).
    expect(readme, isNotEmpty);
  });
}
