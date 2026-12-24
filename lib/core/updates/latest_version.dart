import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'version_number.dart';

/// Donne le numéro de la dernière version publiée (§8.5).
abstract interface class LatestVersionSource {
  /// Null pour tout échec : réseau, page introuvable, ou réponse qui n'est
  /// pas un numéro de version.
  Future<VersionNumber?> read();
}

/// Lit le numéro sur notium.org. La requête ne dit rien de l'appareil ni de
/// la version installée (SEC-09).
class WebLatestVersionSource implements LatestVersionSource {
  WebLatestVersionSource({Uri? url, this.timeout = const Duration(seconds: 10)})
    : _url = url ?? address;

  /// Les versions installées la liront pendant des années : ne pas la changer.
  static final address = Uri.parse('https://notium.org/latest/notium.txt');

  static const maxBytes = 1024;
  static const _maxRedirects = 3;

  final Uri _url;
  final Duration timeout;

  @override
  Future<VersionNumber?> read() async {
    final client = HttpClient()..connectionTimeout = timeout;
    try {
      return await _read(client).timeout(timeout);
    } on Exception {
      return null;
    } finally {
      client.close(force: true);
    }
  }

  Future<VersionNumber?> _read(HttpClient client) async {
    var url = _url;
    for (var i = 0; i <= _maxRedirects; i++) {
      final request = await client.getUrl(url);
      request.followRedirects = false;
      request.headers.set(HttpHeaders.userAgentHeader, 'Notium');
      final response = await request.close();
      if (response.isRedirect) {
        final location = response.headers.value(HttpHeaders.locationHeader);
        if (location == null) return null;
        url = url.resolve(location);
        // Jamais de redirection hors HTTPS.
        if (!url.isScheme('https') || url.host.isEmpty) return null;
        continue;
      }
      if (response.statusCode != HttpStatus.ok) return null;
      final bytes = <int>[];
      await for (final chunk in response) {
        bytes.addAll(chunk);
        if (bytes.length > maxBytes) return null;
      }
      // Seule la première ligne compte, pour pouvoir compléter le fichier
      // plus tard.
      final lines = const LineSplitter().convert(utf8.decode(bytes));
      return lines.isEmpty ? null : VersionNumber.tryParse(lines.first.trim());
    }
    return null;
  }
}
