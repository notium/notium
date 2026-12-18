/// The SSH address of a remote repository (spec S13).
class SshAddress {
  const SshAddress._(this.url, this.user, this.host, [this.port = 22]);

  final String url;
  final String user;
  final String host;

  /// SSH port: 22 unless an `ssh://` address gives another one.
  final int port;

  static final _scp = RegExp(r'^([^\s@:/]+)@([^\s@:/]+):(?!/?$)\S+$');

  /// Accepts `git@host:owner/repo.git` and `ssh://git@host[:port]/path`.
  /// Returns null for anything else, such as an https address (CA-S13-1).
  static SshAddress? tryParse(String input) {
    final url = input.trim();
    if (url.startsWith('ssh://')) {
      final uri = Uri.tryParse(url);
      if (uri == null || uri.host.isEmpty || uri.path.length < 2) return null;
      if (uri.userInfo.contains(':')) return null;
      return SshAddress._(
        url,
        uri.userInfo.isEmpty ? 'git' : uri.userInfo,
        uri.host,
        uri.hasPort ? uri.port : 22,
      );
    }
    final match = _scp.firstMatch(url);
    if (match == null) return null;
    return SshAddress._(url, match[1]!, match[2]!);
  }
}
