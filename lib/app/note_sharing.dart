import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Textes montrés autour du partage, dans la langue de l'application.
class ShareTexts {
  const ShareTexts({
    required this.chooserTitle,
    required this.notificationTitle,
    required this.notificationBody,
    required this.openFolder,
  });

  /// Titre de la feuille de partage d'Android.
  final String chooserTitle;

  /// Notification du PC, une fois le PDF exporté.
  final String notificationTitle;
  final String notificationBody;

  /// Bouton de la notification qui ouvre le dossier.
  final String openFolder;
}

/// Ce qu'est devenu le PDF partagé.
sealed class ShareOutcome {
  const ShareOutcome();
}

/// Android : le PDF a été confié au partage natif.
final class SharedNatively extends ShareOutcome {
  const SharedNatively();
}

/// PC : le PDF a été écrit dans [file], dans le dossier `notium` de
/// l'utilisateur.
final class ExportedToFolder extends ShareOutcome {
  const ExportedToFolder(this.file);
  final File file;
}

/// Partage du PDF d'une note (demande de Bertrand du 19/12/2026) : partage
/// natif sous Android, export dans `~/notium` sur PC. Les écrans ne
/// dépendent que de cette interface.
abstract interface class NoteSharing {
  Future<ShareOutcome> share(Uint8List pdf, String fileName, ShareTexts texts);

  /// Ouvre le dossier qui contient [file] (PC).
  Future<void> reveal(File file);
}

/// Partage de la plateforme courante.
NoteSharing deviceNoteSharing() =>
    Platform.isAndroid ? AndroidNoteSharing() : DesktopNoteSharing();

/// Android : le PDF est écrit dans le cache de l'application (sous-dossier
/// `share`, exposé par le FileProvider déclaré dans le manifeste), puis
/// confié au partage natif par MainActivity.
class AndroidNoteSharing implements NoteSharing {
  AndroidNoteSharing({Future<Directory> Function()? cacheDirectory})
    : _cacheDirectory = cacheDirectory ?? getTemporaryDirectory;

  static const channel = MethodChannel('org.notium.notium/share');

  final Future<Directory> Function() _cacheDirectory;

  @override
  Future<ShareOutcome> share(
    Uint8List pdf,
    String fileName,
    ShareTexts texts,
  ) async {
    final dir = Directory(p.join((await _cacheDirectory()).path, 'share'));
    // Un seul PDF à la fois : les partages précédents ne s'accumulent pas.
    if (dir.existsSync()) await dir.delete(recursive: true);
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, fileName));
    await file.writeAsBytes(pdf, flush: true);
    await channel.invokeMethod<void>('sharePdf', {
      'path': file.path,
      'title': texts.chooserTitle,
    });
    return const SharedNatively();
  }

  @override
  Future<void> reveal(File file) async {}
}

/// Lance une commande sans l'attendre (doublure dans les tests).
typedef StartProcess = Future<Process> Function(
  String executable,
  List<String> arguments, {
  ProcessStartMode mode,
});

Future<Process> _startProcess(
  String executable,
  List<String> arguments, {
  ProcessStartMode mode = ProcessStartMode.normal,
}) => Process.start(executable, arguments, mode: mode);

/// PC : le PDF est écrit dans le sous-dossier `notium` du dossier de
/// l'utilisateur, sans écraser un export précédent. Sous Linux, une
/// notification du bureau propose d'ouvrir le dossier ; l'application
/// montre aussi son propre message, avec le même bouton.
class DesktopNoteSharing implements NoteSharing {
  DesktopNoteSharing({
    this.home,
    String? operatingSystem,
    this.start = _startProcess,
    this.notificationDuration = const Duration(seconds: 5),
  }) : _os = operatingSystem ?? Platform.operatingSystem;

  /// Dossier de l'utilisateur ; par défaut `HOME`, ou `USERPROFILE` sous
  /// Windows.
  final String? home;
  final String _os;
  final StartProcess start;

  /// Durée d'affichage de la notification du bureau.
  final Duration notificationDuration;

  /// Dossier des exports : `~/notium`.
  Directory get exportDirectory {
    final env = Platform.environment;
    final dir =
        home ?? (_os == 'windows' ? env['USERPROFILE'] : env['HOME']) ?? '.';
    return Directory(p.join(dir, 'notium'));
  }

  @override
  Future<ShareOutcome> share(
    Uint8List pdf,
    String fileName,
    ShareTexts texts,
  ) async {
    final dir = exportDirectory;
    await dir.create(recursive: true);
    final file = File(p.join(dir.path, freeFileName(dir, fileName)));
    await file.writeAsBytes(pdf, flush: true);
    if (_os == 'linux') unawaited(_notify(file, texts));
    return ExportedToFolder(file);
  }

  /// Notification du bureau (libnotify), avec un bouton qui ouvre le
  /// dossier. Elle se ferme d'elle-même après [notificationDuration] (bug
  /// signalé par Bertrand le 19/12/2026 : elle restait affichée). Sans
  /// `notify-send`, rien n'est montré hors de l'application.
  Future<void> _notify(File file, ShareTexts texts) async {
    final body = '${texts.notificationBody}\n${file.path}';
    final common = [
      '--app-name=Notium',
      '--icon=org.notium.notium',
      '--expire-time=${notificationDuration.inMilliseconds}',
      // Pas de trace dans la liste des notifications une fois fermée.
      '--hint=int:transient:1',
    ];
    try {
      final process = await start('notify-send', [
        ...common,
        // Rend le numéro de la notification, pour la fermer à l'heure :
        // GNOME ignore --expire-time quand la notification a un bouton.
        '--print-id',
        '--action=open=${texts.openFolder}',
        texts.notificationTitle,
        body,
      ]);
      unawaited(process.stderr.drain<void>());
      Timer? close;
      var chosen = false;
      final exited = process.exitCode.whenComplete(() => close?.cancel());
      await for (final line
          in process.stdout
              .transform(utf8.decoder)
              .transform(const LineSplitter())) {
        final value = line.trim();
        if (value == 'open') {
          chosen = true;
        } else if (int.tryParse(value) case final id? when close == null) {
          close = Timer(notificationDuration, () => _close(id));
        }
      }
      close?.cancel();
      if (chosen) {
        await reveal(file);
      } else if (await exited != 0) {
        // notify-send trop ancien pour les boutons (avant 0.7.10).
        final plain = await start('notify-send', [
          ...common,
          texts.notificationTitle,
          body,
        ]);
        unawaited(plain.stdout.drain<void>());
        unawaited(plain.stderr.drain<void>());
      }
    } catch (_) {
      // Pas de notification du bureau : le message de l'application suffit.
    }
  }

  /// Ferme la notification [id] (spécification freedesktop des
  /// notifications) ; notify-send se termine alors.
  Future<void> _close(int id) async {
    try {
      final process = await start('gdbus', [
        'call',
        '--session',
        '--dest=org.freedesktop.Notifications',
        '--object-path=/org/freedesktop/Notifications',
        '--method=org.freedesktop.Notifications.CloseNotification',
        '$id',
      ]);
      unawaited(process.stdout.drain<void>());
      unawaited(process.stderr.drain<void>());
    } catch (_) {
      // Sans gdbus, la notification se ferme quand le bureau le décide.
    }
  }

  @override
  Future<void> reveal(File file) async {
    final (command, arguments) = switch (_os) {
      'windows' => ('explorer.exe', ['/select,${file.path}']),
      'macos' => ('open', ['-R', file.path]),
      _ => ('xdg-open', [file.parent.path]),
    };
    try {
      await start(command, arguments, mode: ProcessStartMode.detached);
    } catch (_) {
      // Pas de gestionnaire de fichiers : le chemin reste affiché.
    }
  }
}

/// [name] s'il est libre dans [dir], sinon `nom (2).pdf`, `nom (3).pdf`…
String freeFileName(Directory dir, String name) {
  final base = p.basenameWithoutExtension(name);
  final ext = p.extension(name);
  var candidate = name;
  for (var n = 2; File(p.join(dir.path, candidate)).existsSync(); n++) {
    candidate = '$base ($n)$ext';
  }
  return candidate;
}

/// Nom du PDF d'une note : son titre (première ligne de l'aperçu), sans les
/// caractères interdits dans un nom de fichier, 60 caractères au plus.
String pdfFileName(String title) {
  var name = title
      .split('\n')
      .firstWhere((l) => l.trim().isNotEmpty, orElse: () => '')
      .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  name = String.fromCharCodes(name.runes.take(60)).trim();
  // Windows refuse un nom qui finit par un point.
  name = name.replaceAll(RegExp(r'[. ]+$'), '');
  return '${name.isEmpty ? 'note' : name}.pdf';
}
