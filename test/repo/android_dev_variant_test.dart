// « Notium dev » à côté de « Notium » sur le téléphone (demande de Bertrand
// du 19/12/2026) : --dart-define=NOTIUM_CHANNEL=dev change l'identifiant, le
// nom et le logo Android, et le nom affiché dans l'application.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/app/app_version.dart';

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

  test('le nom affiché porte « dev » pour la variante dev seulement', () {
    expect(appDisplayName('Notium', channel: 'dev'), 'Notium dev');
    expect(appDisplayName('Notium', channel: ''), 'Notium');
    expect(appDisplayName('Notium', channel: 'stable'), 'Notium');
  });
}
