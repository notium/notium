// Journaux (S15), demandés par Bertrand le 18/12/2026 : journal local, un
// fichier par jour, 7 jours, 1 Mo par fichier, sans nom ni texte de note.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/app/notes_controller.dart';
import 'package:notium/app/settings/app_settings.dart';
import 'package:notium/app/settings/preferences_store.dart';
import 'package:notium/core/git/git_engine.dart';
import 'package:notium/core/log/app_log.dart';
import 'package:notium/core/notes/note_store.dart';

import '../fakes.dart';

void main() {
  late Directory temp;
  late DateTime now;

  setUp(() {
    temp = Directory.systemTemp.createTempSync('notium_log');
    now = DateTime(2026, 12, 18, 15, 30);
  });
  tearDown(() => temp.deleteSync(recursive: true));

  Directory dir() => Directory('${temp.path}/logs');
  List<String> files() =>
      [for (final f in dir().listSync()) f.uri.pathSegments.last]..sort();
  FileAppLog log({int maxBytes = 1024 * 1024}) =>
      FileAppLog(dir(), clock: () => now, maxBytes: maxBytes);

  test(
    'un fichier JSON lignes par jour, relu du plus récent au plus ancien',
    () async {
      final journal = log();
      await journal.info('démarrage', '3 notes');
      now = now.add(const Duration(minutes: 1));
      await journal.error('synchronisation', const GitFailure('hors ligne'));
      now = DateTime(2026, 12, 19, 8);
      await journal.info('démarrage');

      expect(files(), ['2026-12-18.jsonl', '2026-12-19.jsonl']);
      expect(await journal.days(), [
        DateTime(2026, 12, 19),
        DateTime(2026, 12, 18),
      ]);
      final entries = await journal.read(DateTime(2026, 12, 18));
      expect(entries.map((e) => (e.level, e.event)), [
        ('error', 'synchronisation'),
        ('info', 'démarrage'),
      ]);
      expect(entries.first.detail, contains('hors ligne'));
      expect(entries.last.detail, '3 notes');
      expect(entries.last.time, DateTime(2026, 12, 18, 15, 30));
    },
  );

  test('une ligne abîmée est ignorée', () async {
    final journal = log();
    await journal.info('démarrage');
    File('${dir().path}/2026-12-18.jsonl')
        .writeAsStringSync('{"t": "2026', mode: FileMode.append);
    expect(await journal.read(DateTime(2026, 12, 18)), hasLength(1));
  });

  test('CA-S15-2 : au démarrage, les fichiers de plus de 7 jours sont '
      'supprimés', () async {
    dir().createSync(recursive: true);
    for (final name in [
      '2026-12-10.jsonl',
      '2026-12-11.jsonl',
      '2026-12-11_1.jsonl',
      '2026-12-12.jsonl',
      '2026-12-18.jsonl',
      'autre.txt',
    ]) {
      File('${dir().path}/$name').writeAsStringSync('');
    }
    await log().purge();
    expect(files(), ['2026-12-12.jsonl', '2026-12-18.jsonl', 'autre.txt']);
  });

  test(
    'CA-S15-3 : aucun fichier ne dépasse la taille maximale ; le fichier '
    'du jour est archivé avec un suffixe, puis le nombre est plafonné',
    () async {
      final journal = FileAppLog(
        dir(),
        clock: () => now,
        maxBytes: 300,
        maxFilesPerDay: 3,
      );
      for (var i = 0; i < 40; i++) {
        await journal.info('événement', 'numéro $i');
      }
      expect(files(), [
        '2026-12-18.jsonl',
        '2026-12-18_1.jsonl',
        '2026-12-18_2.jsonl',
      ]);
      for (final f in dir().listSync().whereType<File>()) {
        expect(f.lengthSync(), lessThanOrEqualTo(300));
      }
      // Les archives se relisent dans l'ordre, la plus récente en premier.
      final details = [
        for (final e in await journal.read(DateTime(2026, 12, 18))) e.detail,
      ];
      expect(details.first, isNot('numéro 0'));
      expect(details.last, 'numéro 0');
    },
  );

  test('CA-S15-1 : une erreur ne laisse passer aucun nom de note ni '
      'd\'image', () {
    final text = AppLog.describeError(
      const FileSystemException(
        'Cannot open file',
        '/data/notium/notes/Travail/20261218_101010_000001.md',
      ),
    );
    expect(text, isNot(contains('20261218_101010_000001')));
    expect(text, contains('Cannot open file'));
    expect(
      AppLog.describeError(
        const GitFailure("conflict in 'a.md' and photo.JPG"),
      ),
      isNot(anyOf(contains('a.md'), contains('photo'))),
    );
    // Un objet qui n'est pas une erreur ne montre que son type.
    expect(AppLog.describeError('texte de note'), 'String');
  });

  test('CA-S15-1 : les opérations sur les notes sont journalisées sans nom '
      'ni texte de note', () async {
    final journal = MemoryAppLog();
    final git = FakeGit()..failure = const GitFailure('échec sur secret.md');
    final notes = NotesController(
      store: NoteStore(Directory('${temp.path}/notes')),
      git: git,
      keys: MemoryKeyStore(),
      settings: await AppSettings.load(
        MemoryPreferencesStore({'syncAddress': 'git@example.org:a/b.git'}),
      ),
      log: journal,
    );
    await notes.start();
    await notes.createFolder('Dossier secret');
    final path = (await notes.save('Texte secret', folder: 'Dossier secret'))!;
    await notes.save('Texte encore plus secret', path: path);
    final moved = await notes.moveNote(path, '');
    await notes.moveToTrash(moved);
    await notes.restore([moved]);
    await notes.deleteFolders(['Dossier secret']);
    await notes.sync();

    final lines = [
      for (final e in journal.entries) '${e.event} ${e.detail ?? ''}',
    ].join('\n');
    expect(
      journal.entries.map((e) => e.event),
      containsAll([
        'démarrage',
        'note créée',
        'note modifiée',
        'corbeille',
        'dossiers',
      ]),
    );
    expect(
      journal.entries.where((e) => e.level == 'error').map((e) => e.event),
      contains('synchronisation'),
    );
    for (final secret in [
      'secret',
      path.split('/').last.replaceAll('.md', ''),
    ]) {
      expect(lines, isNot(contains(secret)));
    }
  });
}
