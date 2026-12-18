// Signature des versions Android publiées (version 1.0, 18/12/2026) : clé de
// release lue dans android/key.properties, jamais versionnée.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  test('la version release est signée par key.properties s\'il existe, '
      'sinon par la clé de debug', () {
    final gradle = File('android/app/build.gradle.kts').readAsStringSync();
    expect(gradle, contains('rootProject.file("key.properties")'));
    expect(gradle, contains('create("release")'));
    expect(gradle, contains('if (releaseKey != null) "release" else "debug"'));
  });

  test('la clé et ses mots de passe ne sont jamais versionnés', () {
    final ignore = File('android/.gitignore').readAsLinesSync();
    expect(ignore, containsAll(['key.properties', '**/*.jks']));
    final tracked = Process.runSync('git', ['ls-files']).stdout as String;
    expect(
      tracked
          .split('\n')
          .where(
            (f) =>
                f.endsWith('key.properties') ||
                f.endsWith('.jks') ||
                f.endsWith('.keystore'),
          ),
      isEmpty,
    );
  });
}
