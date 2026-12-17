// Trial S1 on Linux: the real engine against a real SSH server, started here on
// 127.0.0.1 with throwaway keys. Needs `git` and `sshd`.
@TestOn('linux')
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/core/git/git2dart_engine.dart';
import 'package:notium/core/git/git_engine.dart';
import 'package:notium/core/ssh/ssh_address.dart';
import 'package:notium/core/ssh/ssh_key.dart';

import '../ssh_server.dart';

void main() {
  late Directory temp;
  late TestSshServer server;
  late SshKeyPair keys;

  SyncRemote remote({String? knownHostKey, SshKeyPair? using}) => SyncRemote(
    address: SshAddress.tryParse(server.address)!,
    keys: using ?? keys,
    knownHostKey: knownHostKey,
  );

  Future<Git2dartEngine> device(String name) async {
    Directory('${temp.path}/$name').createSync();
    final engine = Git2dartEngine('${temp.path}/$name');
    await engine.init();
    return engine;
  }

  Future<void> write(Git2dartEngine on, String file, String text) async {
    File('${on.path}/$file').writeAsStringSync(text);
    expect(await on.commit([file], message: file), isTrue);
  }

  String read(Git2dartEngine on, String file) =>
      File('${on.path}/$file').readAsStringSync();

  const git = TestSshServer.git;

  setUp(() async {
    temp = Directory.systemTemp.createTempSync('notium_s1');
    keys = await generateEd25519KeyPair();
    server = await TestSshServer.start();
    server.authorize(keys.publicKey);
  });

  tearDown(() async {
    await server.dispose();
    temp.deleteSync(recursive: true);
  });

  test('CA-7.3-2: commits locally without a remote', () async {
    final a = await device('a');
    await write(a, '1.md', 'un');
    expect(await a.commit(['1.md'], message: 'rien'), isFalse);
    File('${a.path}/1.md').deleteSync();
    expect(await a.commit(['1.md'], message: 'suppression'), isTrue);
    expect(git(['-C', a.path, 'rev-list', '--count', 'HEAD']), '2');
    expect(
      git(['-C', a.path, 'log', '-1', '--format=%an <%ae>']),
      'Notium <notium@notium.org>',
    );
  });

  test(
    'CA-7.3-3 and CA-7.3-4: pushes everything, then fills a new device',
    () async {
      final a = await device('a');
      await write(a, '1.md', 'un');
      await write(a, '2.md', 'deux');
      expect((await a.sync(remote())).outcome, SyncOutcome.pushed);
      expect((await a.sync(remote())).outcome, SyncOutcome.upToDate);
      expect(
        git(['-C', server.repository, 'rev-list', '--count', 'main']),
        '2',
      );

      final b = await device('b');
      expect((await b.sync(remote())).outcome, SyncOutcome.pulled);
      expect(read(b, '2.md'), 'deux');
      expect(git(['-C', b.path, 'status', '--porcelain']), isEmpty);

      await write(b, '3.md', 'trois');
      await b.sync(remote());
      expect((await a.sync(remote())).outcome, SyncOutcome.pulled);
      expect(read(a, '3.md'), 'trois');
    },
  );

  test('CA-7.3-5: joins two histories with nothing in common', () async {
    final a = await device('a'), b = await device('b');
    await write(a, 'a.md', 'A');
    await write(b, 'b.md', 'B');
    await a.sync(remote());
    expect((await b.sync(remote())).outcome, SyncOutcome.merged);
    await a.sync(remote());
    for (final one in [a, b]) {
      expect((read(one, 'a.md'), read(one, 'b.md')), ('A', 'B'));
    }
  });

  test('CA-S14-1: a conflict changes neither side', () async {
    final a = await device('a'), b = await device('b');
    await write(a, 'n.md', 'base');
    await a.sync(remote());
    await b.sync(remote());
    await write(a, 'n.md', 'version A');
    await write(b, 'n.md', 'version B');
    await a.sync(remote());
    expect((await b.sync(remote())).outcome, SyncOutcome.conflict);
    expect(read(b, 'n.md'), 'version B');
    expect(git(['-C', b.path, 'status', '--porcelain']), isEmpty);
    expect(git(['-C', server.repository, 'show', 'main:n.md']), 'version A');
  });

  test(
    'CA-7.3-1: keeps local commits while offline, then sends them',
    () async {
      final a = await device('a');
      await write(a, '1.md', 'un');
      await server.pause();
      await expectLater(a.sync(remote()), throwsA(isA<GitFailure>()));
      expect(read(a, '1.md'), 'un');
      await server.resume();
      expect((await a.sync(remote())).outcome, SyncOutcome.pushed);
    },
  );

  test(
    'refuses a server whose key has changed, and an unknown user key',
    () async {
      final a = await device('a');
      await write(a, '1.md', 'un');
      final hostKey = (await a.sync(remote())).hostKey;
      expect(hostKey, isNotNull);
      await a.sync(remote(knownHostKey: hostKey));
      await expectLater(
        a.sync(remote(knownHostKey: 'autre')),
        throwsA(isA<HostKeyChanged>()),
      );
      final stranger = await generateEd25519KeyPair();
      await expectLater(
        a.sync(remote(using: stranger)),
        throwsA(isA<GitFailure>()),
      );
    },
  );

  // When this fails, the library has gained SHA-256: support it, then remove
  // UnsupportedRemoteFormat.
  test('S1: a SHA-256 remote is refused with a clear error', () async {
    await server.dispose();
    server = await TestSshServer.start(objectFormat: 'sha256');
    server.authorize(keys.publicKey);
    final a = await device('a');
    await write(a, '1.md', 'un');
    await expectLater(
      a.sync(remote()),
      throwsA(isA<UnsupportedRemoteFormat>()),
    );
    expect(read(a, '1.md'), 'un');
  });
}
