import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Stockage des réglages de l'application (hors notes), derrière une
/// interface pour pouvoir changer de mécanisme sans toucher aux écrans.
abstract interface class PreferencesStore {
  Future<Map<String, Object?>> load();
  Future<void> save(Map<String, Object?> values);
}

/// Stockage en mémoire, pour les tests.
class MemoryPreferencesStore implements PreferencesStore {
  MemoryPreferencesStore([Map<String, Object?>? initial])
    : values = {...?initial};

  final Map<String, Object?> values;

  @override
  Future<Map<String, Object?>> load() async => {...values};

  @override
  Future<void> save(Map<String, Object?> newValues) async {
    values
      ..clear()
      ..addAll(newValues);
  }
}

/// Stockage dans un fichier JSON du dossier privé de l'application, écrit de
/// façon atomique (fichier temporaire puis renommage, spécification §10).
class JsonFilePreferencesStore implements PreferencesStore {
  JsonFilePreferencesStore({Future<Directory> Function()? directory})
    : _directory = directory ?? getApplicationSupportDirectory;

  static const fileName = 'preferences.json';

  final Future<Directory> Function() _directory;

  Future<File> _file() async {
    final dir = await _directory();
    await dir.create(recursive: true);
    return File('${dir.path}${Platform.pathSeparator}$fileName');
  }

  @override
  Future<Map<String, Object?>> load() async {
    final file = await _file();
    if (!await file.exists()) return {};
    try {
      final decoded = jsonDecode(await file.readAsString());
      return decoded is Map<String, Object?> ? decoded : {};
    } on FormatException {
      // Fichier illisible : on repart des valeurs par défaut sans planter.
      return {};
    }
  }

  Future<void> _lastSave = Future.value();

  /// Un enregistrement à la fois : deux en même temps se disputeraient le
  /// fichier temporaire.
  @override
  Future<void> save(Map<String, Object?> values) {
    final done = _lastSave.then((_) => _write(values));
    _lastSave = done.catchError((Object _) {});
    return done;
  }

  Future<void> _write(Map<String, Object?> values) async {
    final file = await _file();
    final tmp = File('${file.path}.tmp');
    await tmp.writeAsString(jsonEncode(values), flush: true);
    await tmp.rename(file.path);
  }
}
