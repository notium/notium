import 'dart:io';

/// A throwaway SSH server on 127.0.0.1 that holds one empty Git repository.
/// Needs `git` and `sshd`.
class TestSshServer {
  TestSshServer._(this._dir, this._port);

  final Directory _dir;
  final int _port;
  late Process _process;

  String get repository => '${_dir.path}/remote.git';

  String get address =>
      'ssh://${Platform.environment['USER']}@127.0.0.1:$_port$repository';

  static Future<TestSshServer> start({String objectFormat = 'sha1'}) async {
    final dir = Directory.systemTemp.createTempSync('notium_ssh');
    final probe = await ServerSocket.bind('127.0.0.1', 0);
    final server = TestSshServer._(dir, probe.port);
    await probe.close();

    final path = dir.path;
    File('$path/authorized').createSync();
    _run('ssh-keygen', ['-q', '-t', 'ed25519', '-N', '', '-f', '$path/host']);
    File('$path/sshd_config').writeAsStringSync('''
Port ${server._port}
ListenAddress 127.0.0.1
HostKey $path/host
AuthorizedKeysFile $path/authorized
PidFile none
StrictModes no
UsePAM no
PasswordAuthentication no
KbdInteractiveAuthentication no
''');
    git([
      'init',
      '-q',
      '--bare',
      '--object-format=$objectFormat',
      '-b',
      'main',
      server.repository,
    ]);
    await server.resume();
    return server;
  }

  /// Adds [publicKey] to the keys allowed in; the earlier ones stay, so that
  /// two devices can share the repository.
  void authorize(String publicKey) =>
      File('${_dir.path}/authorized')
          .writeAsStringSync('$publicKey\n', mode: FileMode.append);

  /// Removes every allowed key.
  void revokeAll() => File('${_dir.path}/authorized').writeAsStringSync('');

  Future<void> resume() async {
    _process = await Process.start('/usr/sbin/sshd', [
      '-D',
      '-e',
      '-f',
      '${_dir.path}/sshd_config',
    ]);
    _process.stdout.drain<void>();
    _process.stderr.drain<void>();
    for (var i = 0; i < 50; i++) {
      try {
        (await Socket.connect('127.0.0.1', _port)).destroy();
        return;
      } on SocketException {
        await Future<void>.delayed(const Duration(milliseconds: 100));
      }
    }
    throw StateError('sshd did not start');
  }

  Future<void> pause() async {
    _process.kill();
    await _process.exitCode;
  }

  Future<void> dispose() async {
    await pause();
    _dir.deleteSync(recursive: true);
  }

  static String git(List<String> args) => _run('git', args);

  static String _run(String program, List<String> args) {
    final result = Process.runSync(program, args);
    if (result.exitCode != 0) {
      throw StateError('$program: ${result.stderr}');
    }
    return (result.stdout as String).trim();
  }
}
