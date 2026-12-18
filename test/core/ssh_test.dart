import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/core/ssh/ssh_address.dart';
import 'package:notium/core/ssh/ssh_key.dart';

void main() {
  group('SshAddress (CA-S13-1)', () {
    test('accepts SSH addresses', () {
      final scp = SshAddress.tryParse(' git@github.com:owner/notes.git ')!;
      expect(
        (scp.url, scp.user, scp.host),
        ('git@github.com:owner/notes.git', 'git', 'github.com'),
      );
      final url = SshAddress.tryParse('ssh://bob@example.org:2222/notes')!;
      expect((url.user, url.host), ('bob', 'example.org'));
    });

    for (final bad in [
      '',
      'https://github.com/owner/notes.git',
      'git@github.com',
      'git@github.com:',
      'ssh://git:secret@example.org/notes',
      '/home/me/notes',
    ]) {
      test('refuses "$bad"', () => expect(SshAddress.tryParse(bad), isNull));
    }
  });

  test(
    'OpenSSH reads the generated key and finds the same public key',
    () async {
      final dir = Directory.systemTemp.createTempSync('notium_key');
      addTearDown(() => dir.deleteSync(recursive: true));
      final pair = await generateEd25519KeyPair();
      final file = File('${dir.path}/key')..writeAsStringSync(pair.privateKey);
      Process.runSync('chmod', ['600', file.path]);

      final result = Process.runSync('ssh-keygen', ['-y', '-f', file.path]);

      expect(result.exitCode, 0, reason: '${result.stderr}');
      expect((result.stdout as String).trim(), pair.publicKey);
    },
    skip: Platform.isWindows,
  );

  test(
    'CA-S12-1: printing a key pair does not reveal the private key',
    () async {
      final pair = await generateEd25519KeyPair();
      expect('$pair', isNot(contains('PRIVATE')));
    },
  );
}
