// Partage d'une note en PDF (demande de Bertrand du 19/12/2026) : partage
// natif sous Android, export dans ~/notium avec notification sur PC.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notium/app/note_sharing.dart';
import 'package:path/path.dart' as p;

const _texts = ShareTexts(
  chooserTitle: 'Partager la note',
  notificationTitle: 'Note exportée en PDF',
  notificationBody: 'Le PDF est dans votre dossier notium :',
  openFolder: 'Ouvrir le dossier',
);

final _pdf = Uint8List.fromList(latin1.encode('%PDF-1.4 test'));

/// Processus lancé par la doublure : sa sortie est écrite par le test.
class _FakeProcess implements Process {
  _FakeProcess({
    String stdoutText = '',
    int exitCode = 0,
    Stream<List<int>>? stdout,
    Future<int>? exited,
  }) : stdout = stdout ?? Stream.value(utf8.encode(stdoutText)),
       exitCode = exited ?? Future.value(exitCode);

  @override
  final Stream<List<int>> stdout;

  @override
  Stream<List<int>> get stderr => const Stream.empty();

  @override
  final Future<int> exitCode;

  @override
  IOSink get stdin => throw UnimplementedError();

  @override
  int get pid => 1;

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) => true;
}

/// Commandes lancées, et réponse de chacune.
class _Processes {
  _Processes([this.reply]);

  final _FakeProcess Function(String command, List<String> args)? reply;
  final launched = <(String, List<String>)>[];
  final _changed = StreamController<void>.broadcast();

  Future<Process> start(
    String command,
    List<String> args, {
    ProcessStartMode mode = ProcessStartMode.normal,
  }) async {
    launched.add((command, args));
    _changed.add(null);
    return reply?.call(command, args) ?? _FakeProcess();
  }

  /// Attend que [count] commandes aient été lancées.
  Future<void> waitFor(int count) async {
    while (launched.length < count) {
      await _changed.stream.first.timeout(const Duration(seconds: 5));
    }
  }
}

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('notium-share'));
  tearDown(() => tmp.deleteSync(recursive: true));

  group('pdfFileName', () {
    test('demande du 19/12/2026 : le PDF porte le titre de la note', () {
      expect(pdfFileName('Courses de la semaine'), 'Courses de la semaine.pdf');
    });

    test('caractères interdits retirés, longueur limitée', () {
      expect(pdfFileName('a/b\\c:d*e?"f<g>h|i'), 'a b c d e f g h i.pdf');
      expect(pdfFileName('x' * 100), '${'x' * 60}.pdf');
      expect(pdfFileName('Fin.'), 'Fin.pdf');
    });

    test('note vide : « note.pdf »', () {
      expect(pdfFileName(''), 'note.pdf');
      expect(pdfFileName('  \n  '), 'note.pdf');
    });
  });

  group('PC', () {
    test('demande du 19/12/2026 : le PDF est exporté dans ~/notium', () async {
      final processes = _Processes();
      final sharing = DesktopNoteSharing(
        home: tmp.path,
        operatingSystem: 'linux',
        start: processes.start,
      );
      final outcome = await sharing.share(_pdf, 'Courses.pdf', _texts);
      final file = (outcome as ExportedToFolder).file;
      expect(file.path, p.join(tmp.path, 'notium', 'Courses.pdf'));
      expect(file.readAsBytesSync(), _pdf);
    });

    test('un export précédent n\'est jamais écrasé', () async {
      final sharing = DesktopNoteSharing(
        home: tmp.path,
        operatingSystem: 'linux',
        start: _Processes().start,
      );
      final names = [
        for (var i = 0; i < 3; i++)
          p.basename(
            ((await sharing.share(
              _pdf,
              'Courses.pdf',
              _texts,
            )) as ExportedToFolder).file.path,
          ),
      ];
      expect(names, ['Courses.pdf', 'Courses (2).pdf', 'Courses (3).pdf']);
    });

    test('demande du 19/12/2026 : Linux montre une notification ; son bouton '
        'ouvre le dossier', () async {
      final processes = _Processes(
        (command, _) =>
            _FakeProcess(stdoutText: command == 'notify-send' ? 'open\n' : ''),
      );
      final sharing = DesktopNoteSharing(
        home: tmp.path,
        operatingSystem: 'linux',
        start: processes.start,
      );
      final outcome = await sharing.share(_pdf, 'Courses.pdf', _texts);
      final file = (outcome as ExportedToFolder).file;
      await processes.waitFor(2);
      final (notify, args) = processes.launched.first;
      expect(notify, 'notify-send');
      expect(args, contains('--action=open=Ouvrir le dossier'));
      expect(args, contains('--expire-time=5000'));
      expect(args, contains('Note exportée en PDF'));
      expect(args.last, contains(file.path));
      expect(processes.launched[1].$1, 'xdg-open');
      expect(processes.launched[1].$2, [p.join(tmp.path, 'notium')]);
    });

    test('bug du 19/12/2026 : la notification se ferme d\'elle-même après '
        '5 secondes', () async {
      final output = StreamController<List<int>>();
      final running = Completer<int>();
      final processes = _Processes(
        (command, _) => command == 'notify-send'
            ? _FakeProcess(stdout: output.stream, exited: running.future)
            : _FakeProcess(),
      );
      await DesktopNoteSharing(
        home: tmp.path,
        operatingSystem: 'linux',
        start: processes.start,
        notificationDuration: const Duration(milliseconds: 50),
      ).share(_pdf, 'Courses.pdf', _texts);
      await processes.waitFor(1);
      expect(processes.launched.first.$2, contains('--print-id'));
      expect(processes.launched.first.$2, contains('--expire-time=50'));
      output.add(utf8.encode('42\n'));
      await processes.waitFor(2);
      final (command, args) = processes.launched[1];
      expect(command, 'gdbus');
      expect(
        args,
        contains('--method=org.freedesktop.Notifications.CloseNotification'),
      );
      expect(args.last, '42');
      running.complete(0);
      await output.close();
    });

    test(
      'notification fermée sans clic : le dossier ne s\'ouvre pas',
      () async {
        final processes = _Processes();
        await DesktopNoteSharing(
          home: tmp.path,
          operatingSystem: 'linux',
          start: processes.start,
        ).share(_pdf, 'Courses.pdf', _texts);
        await processes.waitFor(1);
        await pumpEventQueue();
        expect(processes.launched.map((l) => l.$1), ['notify-send']);
      },
    );

    test('notify-send sans boutons (ancien) : notification simple', () async {
      final processes = _Processes(
        (_, args) => _FakeProcess(
          exitCode: args.any((a) => a.startsWith('--action')) ? 1 : 0,
        ),
      );
      await DesktopNoteSharing(
        home: tmp.path,
        operatingSystem: 'linux',
        start: processes.start,
      ).share(_pdf, 'Courses.pdf', _texts);
      await processes.waitFor(2);
      final (command, args) = processes.launched[1];
      expect(command, 'notify-send');
      expect(args.where((a) => a.startsWith('--action')), isEmpty);
    });

    test('sans notify-send, l\'export réussit quand même', () async {
      final sharing = DesktopNoteSharing(
        home: tmp.path,
        operatingSystem: 'linux',
        start: (_, _, {mode = ProcessStartMode.normal}) =>
            Future.error(const ProcessException('notify-send', [])),
      );
      final outcome = await sharing.share(_pdf, 'Courses.pdf', _texts);
      expect((outcome as ExportedToFolder).file.existsSync(), isTrue);
      await pumpEventQueue();
    });

    test('Windows : dossier de l\'utilisateur, l\'explorateur montre le '
        'fichier', () async {
      final processes = _Processes();
      final sharing = DesktopNoteSharing(
        home: tmp.path,
        operatingSystem: 'windows',
        start: processes.start,
      );
      final outcome = await sharing.share(_pdf, 'Courses.pdf', _texts);
      final file = (outcome as ExportedToFolder).file;
      expect(processes.launched, isEmpty);
      await sharing.reveal(file);
      expect(processes.launched.single.$1, 'explorer.exe');
      expect(processes.launched.single.$2, ['/select,${file.path}']);
    });
  });

  group('Android', () {
    TestWidgetsFlutterBinding.ensureInitialized();
    final calls = <MethodCall>[];
    setUp(() {
      calls.clear();
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AndroidNoteSharing.channel, (call) async {
            calls.add(call);
            return null;
          });
    });
    tearDown(
      () => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(AndroidNoteSharing.channel, null),
    );

    test(
      'demande du 19/12/2026 : le PDF est confié au partage natif',
      () async {
        final sharing = AndroidNoteSharing(cacheDirectory: () async => tmp);
        final outcome = await sharing.share(_pdf, 'Courses.pdf', _texts);
        expect(outcome, isA<SharedNatively>());
        final call = calls.single;
        expect(call.method, 'sharePdf');
        final path = (call.arguments as Map)['path'] as String;
        expect(path, p.join(tmp.path, 'share', 'Courses.pdf'));
        expect((call.arguments as Map)['title'], 'Partager la note');
        expect(File(path).readAsBytesSync(), _pdf);
      },
    );

    test('les PDF des partages précédents ne s\'accumulent pas', () async {
      final sharing = AndroidNoteSharing(cacheDirectory: () async => tmp);
      await sharing.share(_pdf, 'Un.pdf', _texts);
      await sharing.share(_pdf, 'Deux.pdf', _texts);
      expect(
        Directory(p.join(tmp.path, 'share'))
            .listSync()
            .map((f) => p.basename(f.path)),
        ['Deux.pdf'],
      );
    });

    test('un échec du partage natif remonte à l\'écran', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            AndroidNoteSharing.channel,
            (_) async => throw PlatformException(code: 'share'),
          );
      final sharing = AndroidNoteSharing(cacheDirectory: () async => tmp);
      await expectLater(
        sharing.share(_pdf, 'Courses.pdf', _texts),
        throwsA(isA<PlatformException>()),
      );
    });
  });
}
