// Bug du 29/12/2026 : sous Windows, Notium dev prenait le dossier de données de
// Notium, donc les vraies notes. Ce dossier vient de CompanyName et de
// ProductName dans Runner.rc (path_provider_windows). La CI le vérifie aussi en
// lançant Notium dev : tool/windows_dev_data_test.ps1.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

void main() {
  final resources = File('windows/runner/Runner.rc').readAsStringSync();

  test('bug du 29/12/2026 : Notium dev a son propre dossier de données '
      'sous Windows', () {
    expect(resources, contains('VALUE "ProductName", NOTIUM_NAME'));
    expect(
      resources.replaceAll('\r\n', '\n'),
      contains(
        '#ifdef NOTIUM_DEV\n'
        '#define NOTIUM_NAME "Notium dev"\n'
        '#else\n'
        '#define NOTIUM_NAME "Notium"\n'
        '#endif\n',
      ),
    );
    final cmake = File('windows/CMakeLists.txt').readAsStringSync();
    expect(cmake, contains(base64.encode(utf8.encode('NOTIUM_CHANNEL=dev'))));
    expect(
      File('windows/runner/CMakeLists.txt').readAsStringSync(),
      contains(
        r'target_compile_definitions(${BINARY_NAME} PRIVATE "NOTIUM_DEV")',
      ),
    );
  });

  test('le dossier de données de Notium ne change pas', () {
    expect(resources, contains(r'VALUE "CompanyName", "Notium" "\0"'));
  });

  test('bug du 29/12/2026 : la CI lance Notium dev avant l\'essai du zip, qui '
      'retire des bibliothèques de Windows', () {
    final workflow = File('.github/workflows/windows-release.yml')
        .readAsStringSync();
    final dev = workflow.indexOf('tool/windows_dev_data_test.ps1 -Folder');
    expect(dev, greaterThan(workflow.indexOf('Compress-Archive')));
    expect(
      dev,
      lessThan(workflow.indexOf('tool/windows_launch_test.ps1 -Zip')),
    );
  });
}
