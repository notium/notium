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

  group('S14 (asked by Bertrand on 18/12/2026): conflict screen', () {
    late Git2dartEngine a, b;

    /// `n.md` and `m.md` changed on both devices, `d.md` deleted on A and
    /// changed on B, `ok.md` changed on A only, `dir/x.md` in a folder.
    setUp(() async {
      a = await device('a');
      b = await device('b');
      Directory('${a.path}/dir').createSync();
      for (final file in ['n.md', 'm.md', 'd.md', 'ok.md', 'dir/x.md']) {
        await write(a, file, 'base $file');
      }
      await a.sync(remote());
      await b.sync(remote());
      await write(a, 'n.md', 'A n');
      await write(a, 'm.md', 'A m');
      await write(a, 'ok.md', 'A ok');
      await write(a, 'dir/x.md', 'A x');
      File('${a.path}/d.md').deleteSync();
      expect(await a.commit(['d.md'], message: 'd'), isTrue);
      await a.sync(remote());
      await write(b, 'n.md', 'B n');
      await write(b, 'm.md', 'B m');
      await write(b, 'd.md', 'B d');
      await write(b, 'dir/x.md', 'B x');
    });

    test('lists the conflicts with both versions', () async {
      final result = await b.sync(remote());
      expect(result.outcome, SyncOutcome.conflict);
      expect(
        [for (final c in result.conflicts) (c.path, c.local, c.remote)],
        [
          ('d.md', 'B d', null),
          ('dir/x.md', 'B x', 'A x'),
          ('m.md', 'B m', 'A m'),
          ('n.md', 'B n', 'A n'),
        ],
      );
    });

    test(
      'keeps the chosen versions in one merge commit, then sends it',
      () async {
        await b.sync(remote());
        await expectLater(
          b.resolve({'n.md': ConflictChoice.local}, message: 'x'),
          throwsA(isA<GitFailure>()),
          reason: 'every conflict needs a choice',
        );
        await b.resolve({
          'n.md': ConflictChoice.local,
          'm.md': ConflictChoice.remote,
          'd.md': ConflictChoice.remote,
          'dir/x.md': ConflictChoice.both,
        }, message: 'Résolution : d.md, dir/x.md, m.md, n.md');
        expect(read(b, 'n.md'), 'B n');
        expect(read(b, 'm.md'), 'A m');
        expect(File('${b.path}/d.md').existsSync(), isFalse);
        expect(read(b, 'dir/x.md'), 'B x');
        expect(read(b, 'dir/x_1.md'), 'A x');
        expect(read(b, 'ok.md'), 'A ok');
        expect(git(['-C', b.path, 'status', '--porcelain']), isEmpty);
        expect(
          git(['-C', b.path, 'log', '-1', '--format=%p']).split(' '),
          hasLength(2),
          reason: 'one commit with two parents',
        );

        expect((await b.sync(remote())).outcome, SyncOutcome.pushed);
        expect((await a.sync(remote())).outcome, SyncOutcome.pulled);
        expect(read(a, 'dir/x_1.md'), 'A x');
        expect(read(a, 'n.md'), 'B n');
      },
    );

    test('bug du 18/12/2026 : « Appliquer » échouait après une fusion '
        'automatique antérieure', () async {
      // Une première fusion sans conflit, comme sur le téléphone de Bertrand,
      // laisse sa référence de travail derrière elle. B reprend les
      // versions de A, et un troisième appareil ajoute une note.
      final fresh = await device('fresh');
      await fresh.sync(remote());
      await write(fresh, 'f.md', 'F');
      await write(b, 'n.md', 'A n');
      await write(b, 'm.md', 'A m');
      File('${b.path}/d.md').deleteSync();
      await b.commit(['d.md'], message: 'd');
      await write(b, 'dir/x.md', 'A x');
      await fresh.sync(remote());
      expect((await b.sync(remote())).outcome, SyncOutcome.merged);
      expect(git(['-C', b.path, 'show-ref', 'refs/notium/merge']), isNotEmpty);

      // Puis un vrai conflit, résolu.
      await write(a, 'n.md', 'A n 2');
      await a.sync(remote());
      await write(b, 'n.md', 'B n 2');
      final result = await b.sync(remote());
      expect(result.outcome, SyncOutcome.conflict);
      expect(result.conflicts.map((c) => c.path), ['n.md']);
      await b.resolve({'n.md': ConflictChoice.remote}, message: 'r');
      expect(read(b, 'n.md'), 'A n 2');
      expect((await b.sync(remote())).outcome, SyncOutcome.pushed);
    });

    test('CA-8.3-17 (22/12/2026) : la version gardée retrouve l\'image et le vocal que '
        'l\'autre appareil a supprimés', () async {
      const image = '.notium_img/2026/12/18/a.png';
      const voice = '.notium_voice/2026/12/18/v.ogg';
      const transcript = '.notium_voice/2026/12/18/v.transcript.json';
      const files = [image, voice, transcript];
      const text =
          '![Image]({{notium_img}}/2026/12/18/a.png)\n'
          '{{Voice}}({{notium_voice}}/2026/12/18/v.ogg)\n';
      final c = await device('c');
      await c.sync(remote());
      for (final file in files) {
        File('${c.path}/$file').parent.createSync(recursive: true);
        await write(c, file, file);
      }
      await write(c, 'p.md', text);
      await c.sync(remote());
      final d = await device('d');
      await d.sync(remote());

      // C retire l'image et le vocal ; D change la même note en les gardant.
      File('${c.path}/p.md').writeAsStringSync('C');
      for (final file in files) {
        File('${c.path}/$file').deleteSync();
      }
      await c.commit(['p.md', ...files], message: 'p');
      await c.sync(remote());
      await write(d, 'p.md', 'D\n$text');
      expect((await d.sync(remote())).outcome, SyncOutcome.conflict);
      await d.resolve({'p.md': ConflictChoice.local}, message: 'r');
      expect(read(d, 'p.md'), 'D\n$text');
      for (final file in files) {
        expect(read(d, file), file);
      }
      expect(git(['-C', d.path, 'status', '--porcelain']), isEmpty);
      await d.sync(remote());
      await c.sync(remote());
      expect(read(c, image), image, reason: 'revenue aussi sur C');
    });

    test('keeping both of a deleted note keeps the one left', () async {
      await b.sync(remote());
      await b.resolve({
        'n.md': ConflictChoice.both,
        'm.md': ConflictChoice.both,
        'd.md': ConflictChoice.both,
        'dir/x.md': ConflictChoice.local,
      }, message: 'r');
      expect(read(b, 'd.md'), 'B d');
      expect(File('${b.path}/d_1.md').existsSync(), isFalse);
      expect((read(b, 'n.md'), read(b, 'n_1.md')), ('B n', 'A n'));
    });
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
        throwsA(isA<AccessDenied>()),
      );
    },
  );

  test('CA-S12-4 (D-60) : une clé retirée est un refus, un serveur arrêté n\'en est pas un', () async {
    final a = await device('a');
    await write(a, '1.md', 'un');
    await a.sync(remote());

    server.revokeAll();
    await expectLater(a.sync(remote()), throwsA(isA<AccessDenied>()));
    // Rien n'est perdu : la note revient avec l'accès (CA-7.3-1).
    await write(a, '2.md', 'deux');
    server.authorize(keys.publicKey);
    expect((await a.sync(remote())).outcome, SyncOutcome.pushed);

    await server.pause();
    await expectLater(
      a.sync(remote()),
      throwsA(
        isA<GitFailure>().having(
          (error) => error is AccessDenied,
          'refus',
          isFalse,
        ),
      ),
    );
  });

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
