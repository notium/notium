import 'dart:async';
import 'dart:io';

import 'ssh_address.dart';

/// Tells whether the sync server can be reached right now, so that a failed
/// sync can be told apart from a missing connection.
abstract interface class Reachability {
  Future<bool> canReach(SshAddress address);
}

/// Opens, then closes at once, a TCP connection to the server's SSH port. No
/// data is sent. Works the same on Android, Linux and Windows, without any
/// extra permission or dependency.
class SocketReachability implements Reachability {
  const SocketReachability({this.timeout = const Duration(seconds: 5)});

  final Duration timeout;

  @override
  Future<bool> canReach(SshAddress address) async {
    try {
      final socket = await Socket.connect(
        address.host,
        address.port,
        timeout: timeout,
      );
      socket.destroy();
      return true;
    } on SocketException {
      return false;
    } on TimeoutException {
      return false;
    }
  }
}

/// Never reports a missing connection. The default when none is given.
class AlwaysReachable implements Reachability {
  const AlwaysReachable();

  @override
  Future<bool> canReach(SshAddress address) async => true;
}
