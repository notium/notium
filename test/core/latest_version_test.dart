// Lecture du numéro de la dernière version (§8.5, D-62), contre un faux
// notium.org sur 127.0.0.1.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/core/updates/latest_version.dart';
import 'package:notium/core/updates/version_number.dart';

void main() {
  late HttpServer server;
  late int port;
  late List<HttpRequest> requests;
  late FutureOr<void> Function(HttpResponse response) answer;

  setUp(() async {
    server = await HttpServer.bind('127.0.0.1', 0);
    port = server.port;
    requests = [];
    server.listen((request) async {
      requests.add(request);
      await answer(request.response);
      await request.response.close();
    });
  });
  tearDown(() => server.close(force: true));

  Future<String?> read({Duration timeout = const Duration(seconds: 5)}) async {
    final source = WebLatestVersionSource(
      url: Uri.parse('http://127.0.0.1:$port/latest/notium.txt'),
      timeout: timeout,
    );
    return (await source.read())?.toString();
  }

  test('l\'adresse lue ne change jamais', () {
    expect(
      WebLatestVersionSource.address.toString(),
      'https://notium.org/latest/notium.txt',
    );
  });

  test('CA-8.5-2 : comparaison nombre par nombre', () {
    VersionNumber v(String text) => VersionNumber.tryParse(text)!;
    expect(v('2.10.0') > v('2.9.0'), isTrue);
    expect(v('3.0.0') > v('2.10.5'), isTrue);
    expect(v('2.1.10') > v('2.1.9'), isTrue);
    expect(v('2.1.0') > v('2.1.0'), isFalse);
    expect(v('2.0.9') > v('2.1.0'), isFalse);
  });

  for (final (name, body) in [
    ('un numéro seul', '2.1.0'),
    ('un retour à la ligne', '2.1.0\n'),
    ('un retour à la ligne de Windows', '2.1.0\r\n'),
    ('d\'autres lignes', '2.1.0\nautre chose\n'),
  ]) {
    test('CA-8.5-3 : $name est accepté', () async {
      answer = (response) => response.write(body);
      expect(await read(), '2.1.0');
    });
  }

  for (final (name, body) in [
    ('fichier vide', ''),
    ('première ligne vide', '\n2.1.0\n'),
    ('page de connexion d\'un Wi-Fi public', '<html><body>Wi-Fi</body></html>'),
    ('texte en trop', '2.1.0 disponible'),
    ('version de développement', '2.1.0-dev'),
    ('numéro incomplet', '2.1'),
    ('préfixe', 'v2.1.0'),
    ('réponse trop longue', '2.1.0\n${'x' * 1100}'),
  ]) {
    test('CA-8.5-3 : $name, échec', () async {
      answer = (response) => response.write(body);
      expect(await read(), isNull);
    });
  }

  test('CA-8.5-3 : octets illisibles, échec', () async {
    answer = (response) => response.add([0xff, 0xfe, 0x32]);
    expect(await read(), isNull);
  });

  test('CA-8.5-3 : page introuvable, échec', () async {
    answer = (response) => response
      ..statusCode = 404
      ..write('2.1.0');
    expect(await read(), isNull);
  });

  test('CA-8.5-3 : redirection hors HTTPS, échec sans la suivre', () async {
    answer = (response) => response
      ..statusCode = 302
      ..headers.set('location', '/ailleurs');
    expect(await read(), isNull);
    expect(requests, hasLength(1));
  });

  test('CA-8.5-3 : pas de réseau, échec', () async {
    await server.close(force: true);
    expect(await read(), isNull);
  });

  test('CA-8.5-10 : un serveur muet est abandonné', () async {
    final never = Completer<void>();
    answer = (_) => never.future;
    expect(await read(timeout: const Duration(milliseconds: 200)), isNull);
  });

  test('CA-8.5-9 : la requête ne dit rien de l\'appareil', () async {
    answer = (response) => response.write('2.1.0');
    await read();
    final request = requests.single;
    expect(request.method, 'GET');
    expect(request.uri.toString(), '/latest/notium.txt');
    final headers = <String, String>{};
    request.headers.forEach((name, values) => headers[name] = values.join());
    expect(headers.remove('host'), isNotNull);
    expect(headers.remove('content-length'), anyOf(isNull, '0'));
    expect(headers, {'user-agent': 'Notium', 'accept-encoding': 'gzip'});
  });
}
