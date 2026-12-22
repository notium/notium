// Lecture des versions publiées sur pub.dev.

import 'dart:convert';
import 'dart:io';

import 'forks.dart';

class PubDev {
  final _client = HttpClient();

  /// Toutes les versions publiées du paquet [name].
  Future<List<PublishedVersion>> versionsOf(String name) async {
    final body = await _get(Uri.https('pub.dev', '/api/packages/$name'));
    final json = jsonDecode(utf8.decode(body)) as Map<String, dynamic>;
    return [
      for (final v in json['versions'] as List)
        PublishedVersion.fromJson(v as Map<String, dynamic>),
    ];
  }

  Future<List<int>> download(String url) => _get(Uri.parse(url));

  Future<List<int>> _get(Uri uri) async {
    final response = await (await _client.getUrl(uri)).close();
    final body = await response.expand((chunk) => chunk).toList();
    if (response.statusCode != HttpStatus.ok) {
      throw HttpException('réponse ${response.statusCode}', uri: uri);
    }
    return body;
  }

  void close() => _client.close(force: true);
}
