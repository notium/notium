import 'dart:convert';
import 'dart:io';

import 'package:path/path.dart' as p;

/// Une ligne du journal.
class LogEntry {
  const LogEntry({
    required this.time,
    required this.level,
    required this.event,
    this.detail,
  });

  factory LogEntry.fromJson(Map<String, Object?> json) => LogEntry(
    time: DateTime.parse(json['t']! as String),
    level: json['level']! as String,
    event: json['event']! as String,
    detail: json['detail'] as String?,
  );

  final DateTime time;

  /// `info` ou `error`.
  final String level;

  /// Ce qui s'est passé, en mots fixes : jamais de nom ni de texte de note.
  final String event;
  final String? detail;

  Map<String, Object?> toJson() => {
    't': time.toIso8601String(),
    'level': level,
    'event': event,
    'detail': ?detail,
  };
}

/// Journal de l'application (S15, D-20) : local uniquement, aucun envoi
/// réseau, aucun contenu ni nom de note (CA-S15-1).
abstract class AppLog {
  /// Ajoute une ligne. Une erreur d'écriture est ignorée : le journal ne doit
  /// jamais bloquer l'application.
  Future<void> info(String event, [String? detail]) =>
      _add(LogEntry(time: now(), level: 'info', event: event, detail: detail));

  Future<void> error(String event, Object error) => _add(
    LogEntry(
      time: now(),
      level: 'error',
      event: event,
      detail: describeError(error),
    ),
  );

  DateTime now() => DateTime.now();

  Future<void> _add(LogEntry entry);

  /// Jours qui ont un journal, le plus récent en premier.
  Future<List<DateTime>> days();

  /// Lignes du jour [day], la plus récente en premier.
  Future<List<LogEntry>> read(DateTime day);

  /// Texte d'une erreur sans rien qui puisse nommer une note : les chemins
  /// de fichiers `.md` et les noms de fichiers sont masqués (CA-S15-1).
  static String describeError(Object error) {
    final text = error is Exception || error is Error
        ? '$error'
        : '${error.runtimeType}';
    return text.replaceAll(
      RegExp(
        r'''[^\s'"`()\[\]{}<>,;]*\.(md|png|jpe?g|gif|webp|heic)\b''',
        caseSensitive: false,
      ),
      '<fichier>',
    );
  }
}

/// Journal en mémoire, pour les tests et quand aucun dossier n'est donné.
class MemoryAppLog extends AppLog {
  MemoryAppLog({this._clock});

  final DateTime Function()? _clock;
  final entries = <LogEntry>[];

  @override
  DateTime now() => _clock?.call() ?? DateTime.now();

  @override
  Future<void> _add(LogEntry entry) async => entries.add(entry);

  @override
  Future<List<DateTime>> days() async {
    final days = {for (final e in entries) _day(e.time)}.toList()
      ..sort((a, b) => b.compareTo(a));
    return days;
  }

  @override
  Future<List<LogEntry>> read(DateTime day) async => [
    for (final e in entries.reversed)
      if (_day(e.time) == _day(day)) e,
  ];
}

DateTime _day(DateTime time) => DateTime(time.year, time.month, time.day);

/// Journal en fichiers JSON lignes, un par jour, dans [directory] (S15) :
/// gardé [keepDays] jours, [maxBytes] au plus par fichier. Au-delà, le
/// fichier du jour est archivé sous un suffixe `_1`, `_2`… ; passé
/// [maxFilesPerDay] fichiers, les lignes du jour ne sont plus écrites.
class FileAppLog extends AppLog {
  FileAppLog(
    this.directory, {
    this._clock,
    this.keepDays = 7,
    this.maxBytes = 1024 * 1024,
    this.maxFilesPerDay = 5,
  });

  final Directory directory;
  final int keepDays;
  final int maxBytes;
  final int maxFilesPerDay;
  final DateTime Function()? _clock;
  Future<void> _last = Future.value();

  @override
  DateTime now() => _clock?.call() ?? DateTime.now();

  static String _name(DateTime day) =>
      '${day.year.toString().padLeft(4, '0')}-'
      '${day.month.toString().padLeft(2, '0')}-'
      '${day.day.toString().padLeft(2, '0')}';

  static final _filePattern = RegExp(
    r'^(\d{4})-(\d{2})-(\d{2})(?:_(\d+))?\.jsonl$',
  );

  /// Jour et numéro d'archive d'un fichier du journal, ou null.
  static (DateTime, int)? _parse(String path) {
    final match = _filePattern.firstMatch(p.basename(path));
    if (match == null) return null;
    return (
      DateTime(
        int.parse(match[1]!),
        int.parse(match[2]!),
        int.parse(match[3]!),
      ),
      int.parse(match[4] ?? '0'),
    );
  }

  /// Les écritures se suivent : deux lignes ne se mélangent jamais.
  @override
  Future<void> _add(LogEntry entry) {
    final done = _last.then((_) => _write(entry));
    _last = done.catchError((_) {});
    return _last;
  }

  Future<void> _write(LogEntry entry) async {
    await directory.create(recursive: true);
    final name = _name(entry.time);
    final current = File(p.join(directory.path, '$name.jsonl'));
    final line = '${jsonEncode(entry.toJson())}\n';
    final size = await current.exists() ? await current.length() : 0;
    if (size + utf8.encode(line).length > maxBytes) {
      final archived = await _archives(name);
      if (archived + 1 >= maxFilesPerDay) return;
      await current.rename(
        p.join(directory.path, '${name}_${archived + 1}.jsonl'),
      );
    }
    await current.writeAsString(line, mode: FileMode.append, flush: true);
  }

  Future<int> _archives(String name) async {
    var count = 0;
    await for (final file in directory.list()) {
      final base = p.basename(file.path);
      if (base.startsWith('${name}_') && _parse(file.path) != null) count++;
    }
    return count;
  }

  /// Supprime les fichiers de plus de [keepDays] jours (CA-S15-2). À appeler
  /// au démarrage.
  Future<void> purge() async {
    if (!await directory.exists()) return;
    final today = _day(now());
    final oldest = DateTime(today.year, today.month, today.day - keepDays + 1);
    await for (final file in directory.list()) {
      final parsed = _parse(file.path);
      if (parsed != null && parsed.$1.isBefore(oldest)) await file.delete();
    }
  }

  @override
  Future<List<DateTime>> days() async {
    if (!await directory.exists()) return const [];
    final days = <DateTime>{};
    await for (final file in directory.list()) {
      if (_parse(file.path) case (final day, _)) days.add(day);
    }
    return days.toList()..sort((a, b) => b.compareTo(a));
  }

  @override
  Future<List<LogEntry>> read(DateTime day) async {
    if (!await directory.exists()) return const [];
    final files = <(int, File)>[];
    await for (final file in directory.list()) {
      if (file is! File) continue;
      if (_parse(file.path) case (final d, final n) when d == _day(day)) {
        files.add((n == 0 ? 1 << 30 : n, file));
      }
    }
    files.sort((a, b) => a.$1.compareTo(b.$1));
    final entries = <LogEntry>[];
    for (final (_, file) in files) {
      for (final line in await file.readAsLines()) {
        if (line.trim().isEmpty) continue;
        try {
          entries.add(
            LogEntry.fromJson(jsonDecode(line) as Map<String, Object?>),
          );
        } on FormatException {
          // Ligne abîmée (arrêt brutal) : ignorée.
        }
      }
    }
    return entries.reversed.toList();
  }
}
