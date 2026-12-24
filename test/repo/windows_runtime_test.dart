// Bug signalé le 24/12/2026 : sur un PC sans les bibliothèques Visual C++,
// Notium ne se lançait pas (« VCRUNTIME140.dll est introuvable », puis
// msvcp140.dll). Le zip Windows doit les contenir. Ces tests vérifient la
// construction et les contrôles lancés par la CI. Même jour, sur un Windows
// sans Media Foundation : MF.dll, MFPlat.DLL et MFReadWrite.dll introuvables.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/app/voice_device.dart';

const _script = 'tool/check_windows_runtime.sh';
const _runtime = ['msvcp140.dll', 'vcruntime140.dll', 'vcruntime140_1.dll'];

void main() {
  test('bug du 24/12/2026 : les bibliothèques Visual C++ sont livrées à côté '
      'de notium.exe', () {
    final cmake = File('windows/CMakeLists.txt').readAsStringSync();
    expect(cmake, contains('include(InstallRequiredSystemLibraries)'));
    expect(cmake, contains('foreach(VC_RUNTIME_DLL ${_runtime.join(' ')})'));
    expect(
      cmake,
      contains(
        'install(FILES "\${VC_RUNTIME_PATH}" '
        'DESTINATION "\${INSTALL_BUNDLE_LIB_DIR}"',
      ),
    );
  });

  test('bug du 24/12/2026 : la CI contrôle les bibliothèques avant de faire '
      'le zip', () {
    final workflow = File('.github/workflows/windows-release.yml')
        .readAsStringSync();
    final check = workflow.indexOf('run: $_script');
    expect(check, isNonNegative);
    expect(check, lessThan(workflow.indexOf('Compress-Archive')));
  });

  test('bug du 24/12/2026 : Media Foundation, absent de Windows N, n\'est '
      'chargé qu\'à la demande', () {
    final cmake = File('windows/CMakeLists.txt').readAsStringSync();
    expect(cmake, contains('record_windows_plugin PRIVATE delayimp.lib'));
    for (final dll in windowsMediaLibraries) {
      expect(cmake, contains('/DELAYLOAD:$dll'));
    }
  });

  test('bug du 24/12/2026 : le zip est lancé sans ces bibliothèques avant '
      'd\'être joint à la release', () {
    final workflow = File('.github/workflows/windows-release.yml')
        .readAsStringSync();
    final launch = workflow.indexOf('run: tool/windows_launch_test.ps1');
    expect(launch, isNonNegative);
    expect(launch, lessThan(workflow.indexOf('gh release upload')));
    final script = File('tool/windows_launch_test.ps1').readAsStringSync();
    for (final dll in [..._runtime, ...windowsMediaLibraries]) {
      expect(script, contains("'$dll'"));
    }
  });

  group('contrôle du dossier construit', () {
    late Directory temp;

    setUp(() {
      temp = Directory.systemTemp.createTempSync('notium_windows');
      // Les noms des DLL importées sont en clair dans un binaire Windows.
      File('${temp.path}/notium.exe').writeAsBytesSync([
        0x4d, 0x5a, 0x90, 0, 0xff, //
        ...'MSVCP140.dll'.codeUnits, 0,
        ...'VCRUNTIME140.dll'.codeUnits, 0,
      ]);
      File('${temp.path}/plugin.dll').writeAsBytesSync([
        0xfe, 0, ...'VCRUNTIME140_1.dll'.codeUnits, 0, //
      ]);
    });
    tearDown(() => temp.deleteSync(recursive: true));

    ProcessResult run() => Process.runSync('bash', [_script, temp.path]);

    test('bug du 24/12/2026 : échoue s\'il manque une bibliothèque, même '
        'citée par une seule DLL', () {
      File('${temp.path}/msvcp140.dll').writeAsStringSync('');
      File('${temp.path}/vcruntime140.dll').writeAsStringSync('');
      final result = run();
      expect(result.exitCode, isNot(0));
      expect('${result.stderr}'.trim(), 'vcruntime140_1.dll : MANQUANTE');
    });

    test('réussit quand toutes les bibliothèques sont là', () {
      for (final dll in _runtime) {
        File('${temp.path}/$dll').writeAsStringSync('');
      }
      final result = run();
      expect(result.exitCode, 0, reason: '${result.stderr}');
    });

    test('échoue si le dossier n\'est pas celui de l\'application', () {
      File('${temp.path}/notium.exe').deleteSync();
      expect(run().exitCode, isNot(0));
    });
  }, skip: Platform.isWindows ? 'bash requis' : false);
}
