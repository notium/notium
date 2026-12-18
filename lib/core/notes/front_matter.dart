import 'dart:convert';

import 'package:yaml/yaml.dart';

/// En-tête YAML d'une note (§8.4) : un bloc entre deux lignes `---` au tout
/// début du fichier. Il reste invisible dans les éditeurs.
///
/// La lecture passe par le paquet `yaml` ; l'écriture est faite ici, ligne par
/// ligne, pour que les clés et les lignes non touchées gardent leurs octets.
class FrontMatter {
  const FrontMatter._(this.header, this.body);

  /// Sépare l'en-tête du corps. Sans en-tête, [header] est vide.
  factory FrontMatter.split(String text) {
    final match = _block.firstMatch(text);
    if (match == null) return FrontMatter._('', text);
    return FrontMatter._(match[0]!, text.substring(match.end));
  }

  /// L'en-tête avec ses deux lignes `---` et le saut de ligne final.
  final String header;

  /// Le texte qui suit l'en-tête.
  final String body;

  static final _block = RegExp(
    r'^---[ \t]*\r?\n(?:.*\r?\n)*?(?:---|\.\.\.)[ \t]*(?:\r?\n|$)',
  );

  /// Les valeurs de l'en-tête, ou une table vide s'il est absent ou illisible.
  Map<String, Object?> get values {
    if (header.isEmpty) return const {};
    final lines = const LineSplitter().convert(header);
    try {
      final yaml = loadYaml(lines.sublist(1, lines.length - 1).join('\n'));
      if (yaml is YamlMap) {
        return {
          for (final entry in yaml.entries)
            if (entry.key is String) entry.key as String: entry.value,
        };
      }
    } on YamlException {
      // En-tête mal formé : on le garde tel quel, sans en lire les valeurs.
    }
    return const {};
  }

  /// Rend le texte complet après avoir donné à chaque clé de [changes] sa
  /// valeur, ou retiré la clé si la valeur est nulle. Une clé déjà à la bonne
  /// valeur n'est pas réécrite ; les autres lignes restent identiques.
  String apply(Map<String, String?> changes) {
    final current = values;
    final pending = <String, String?>{};
    for (final MapEntry(:key, :value) in changes.entries) {
      final present = current.containsKey(key);
      final differs = value == null
          ? present
          : !present || current[key]?.toString() != value;
      if (differs) pending[key] = value;
    }
    if (pending.isEmpty) return header + body;

    final eol = header.contains('\r\n') || body.contains('\r\n')
        ? '\r\n'
        : '\n';
    final lines = header.isEmpty
        ? ['---', '---']
        : const LineSplitter().convert(header);
    for (final MapEntry(:key, :value) in pending.entries) {
      final at = lines.indexWhere(
        (line) => RegExp('^${RegExp.escape(key)}[ \t]*:').hasMatch(line),
      );
      if (at > 0 && at < lines.length - 1) {
        // Retire aussi les lignes indentées qui prolongent l'ancienne valeur.
        var end = at + 1;
        while (end < lines.length - 1 && lines[end].startsWith(' ')) {
          end++;
        }
        lines.removeRange(at, end);
        if (value != null) lines.insert(at, '$key: ${yamlScalar(value)}');
      } else if (value != null) {
        lines.insert(lines.length - 1, '$key: ${yamlScalar(value)}');
      }
    }
    if (lines.length == 2 && header.isEmpty) return body;
    return '${lines.join(eol)}$eol$body';
  }
}

/// Écrit [value] en scalaire YAML : tel quel quand c'est sans ambiguïté, sinon
/// entre guillemets doubles (la syntaxe JSON est une syntaxe YAML valide).
String yamlScalar(String value) {
  if (value.isEmpty ||
      value != value.trim() ||
      RegExp(r'''[:#\[\]{},&*!|>'"%@`\\\n\r\t]''').hasMatch(value) ||
      RegExp(r'^[-?~]').hasMatch(value)) {
    return jsonEncode(value);
  }
  bool plain;
  try {
    plain = loadYaml(value) == value;
  } on YamlException {
    plain = false;
  }
  return plain ? value : jsonEncode(value);
}
