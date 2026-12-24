// Enregistrement vocal dans une note, demandé par Bertrand le 18/12/2026 :
// bouton à gauche de l'image (depuis le 19/12/2026), enregistrement sans rester
// appuyé, pause, suppression ou arrêt qui l'ajoute à la note ; lecture et pause
// dans la vue.
import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/app/voice.dart';
import 'package:notium/core/audio/ogg_opus_writer.dart';
import 'package:notium/ui/screens/editor_screen.dart';

import '../fakes.dart';
import 'helpers.dart';

class _FakeRecorder implements VoiceRecorder {
  final calls = <String>[];
  bool allowed = true;
  File? file;

  bool available = true;

  @override
  String get extension => '.ogg';

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<bool> requestPermission() async => allowed;

  @override
  Future<void> start(File file) async {
    calls.add('start');
    this.file = file..writeAsStringSync('mp3');
  }

  @override
  Future<void> pause() async => calls.add('pause');

  @override
  Future<void> resume() async => calls.add('resume');

  @override
  Future<void> stop() async => calls.add('stop');

  @override
  Future<void> cancel() async {
    calls.add('cancel');
    if (file?.existsSync() ?? false) file!.deleteSync();
  }
}

String _clock(Duration d) =>
    '${d.inMinutes}:${(d.inSeconds % 60).toString().padLeft(2, '0')}';

/// Lecteur simulé : note les appels ; le test fait avancer la position et
/// annonce la fin de lecture.
class _FakePlayer implements VoicePlayer {
  final calls = <String>[];
  final _states = StreamController<VoicePlayback>.broadcast();
  Duration position = Duration.zero;
  bool playing = false;

  @override
  Stream<VoicePlayback> get playback => _states.stream;

  void emit({bool completed = false}) => _states.add(
    VoicePlayback(
      playing: playing,
      position: position,
      duration: const Duration(seconds: 30),
      completed: completed,
    ),
  );

  /// Lecture allée jusqu'au bout.
  void finish() {
    playing = false;
    position = Duration.zero;
    emit(completed: true);
  }

  @override
  Future<void> play(File file, {Duration from = Duration.zero}) async {
    calls.add('play ${file.path.split('/').last} ${_clock(from)}');
    position = from;
    playing = true;
    emit();
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    playing = false;
    emit();
  }

  @override
  Future<void> resume() async {
    calls.add('resume');
    playing = true;
    emit();
  }

  @override
  Future<void> seek(Duration to) async {
    calls.add('seek ${_clock(to)}');
    position = to;
    emit();
  }

  @override
  Future<void> dispose() async => _states.close();
}

const _line =
    '{{Voice}}({{notium_voice}}/2026/12/18/20261218_204517_123456.ogg)\n';
final _text = find.byKey(const Key('editor-text'));
String _fieldText(WidgetTester tester) =>
    tester.widget<TextField>(_text).controller!.text;

void main() {
  late Directory root;
  late _FakeRecorder recorder;
  late _FakePlayer player;
  setUp(() {
    root = Directory.systemTemp.createTempSync('notium_ui_voice');
    recorder = _FakeRecorder();
    player = _FakePlayer();
  });
  tearDown(() => root.deleteSync(recursive: true));

  VoiceServices services() =>
      VoiceServices(recorder: () => recorder, player: () => player);

  Future<FakeNotesController> record(
    WidgetTester tester, {
    String text = 'Idée',
    int? cursor,
  }) async {
    final notes = await pumpScreen(
      tester,
      EditorScreen(initialText: text, voice: services()),
    );
    notes.voiceRoot = root;
    await tapBelowEditorText(tester);
    if (cursor != null) {
      tester.widget<TextField>(_text).controller!.selection =
          TextSelection.collapsed(offset: cursor);
      await tester.pump();
    }
    await tester.tap(find.byKey(const Key('editor-add-voice')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return notes;
  }

  testWidgets('un appui lance l\'enregistrement ; pause, reprise, puis arrêt '
      'qui l\'ajoute à la note et l\'enregistre avec elle', (tester) async {
    final notes = await record(tester);
    expect(recorder.calls, ['start']);
    expect(find.text(fr.voiceRecording), findsOneWidget);

    await tester.tap(find.byKey(const Key('voice-pause')));
    await tester.pump();
    expect(find.text(fr.voicePaused), findsOneWidget);
    await tester.tap(find.byKey(const Key('voice-pause')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('voice-stop')));
    await tester.pumpAndSettle();
    expect(recorder.calls, ['start', 'pause', 'resume', 'stop']);
    expect(_fieldText(tester), 'Idée\n$_line');

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(notes.savedImages, [
      '.notium_voice/2026/12/18/20261218_204517_123456.ogg',
    ]);
  });

  testWidgets('bug du 22/12/2026 : le vocal arrive toujours en fin de note au '
      'lieu de l\'emplacement du curseur', (tester) async {
    await record(tester, text: 'Avant\nAprès\nFin', cursor: 5);
    await tester.tap(find.byKey(const Key('voice-stop')));
    await tester.pumpAndSettle();
    expect(_fieldText(tester), 'Avant\n${_line}Après\nFin');
    expect(
      tester.widget<TextField>(_text).controller!.selection,
      TextSelection.collapsed(offset: 'Avant\n$_line'.length),
    );
  });

  testWidgets('bug du 22/12/2026 : au milieu d\'un mot, le vocal va après le '
      'mot', (tester) async {
    await record(tester, text: 'Bonjour Bertrand', cursor: 3);
    await tester.tap(find.byKey(const Key('voice-stop')));
    await tester.pumpAndSettle();
    expect(_fieldText(tester), 'Bonjour \n${_line}Bertrand');
  });

  testWidgets('barre du bas réorganisée (demandes du 19/12/2026) : '
      'déplacement à gauche ; vocal, image puis menu tout à droite', (
    tester,
  ) async {
    await pumpScreen(tester, EditorScreen(voice: services()));
    await tapBelowEditorText(tester);
    final bar = tester.getRect(find.byKey(const Key('editor-bottom-bar')));
    Rect rect(String key) => tester.getRect(find.byKey(Key(key)));
    final order = [
      'editor-move',
      'editor-add-voice',
      'editor-add-image',
      'editor-menu',
    ].map((key) => rect(key).center.dx).toList();
    expect(order, orderedEquals([...order]..sort()));
    // Déplacement tout à gauche, vocal, image et menu côté droit.
    expect(rect('editor-move').left, lessThanOrEqualTo(bar.left + 8));
    expect(order[1], greaterThan(bar.center.dx));
    expect(rect('editor-menu').right, greaterThanOrEqualTo(bar.right - 8));
  });

  testWidgets('supprimer avant d\'arrêter : rien n\'est ajouté', (
    tester,
  ) async {
    await record(tester);
    await tester.tap(find.byKey(const Key('voice-delete')));
    await tester.pumpAndSettle();
    expect(recorder.calls, ['start', 'cancel']);
    expect(_fieldText(tester), 'Idée');
    expect(recorder.file!.existsSync(), isFalse);
  });

  testWidgets('CA-8.3-15, bug du 22/12/2026 : un vocal retiré du texte avant '
      'd\'enregistrer d\'autres changements n\'est pas gardé', (tester) async {
    final notes = await record(tester);
    await tester.tap(find.byKey(const Key('voice-stop')));
    await tester.pumpAndSettle();
    expect(_fieldText(tester), 'Idée\n$_line');
    await tester.enterText(_text, 'Idée changée');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(notes.savedImages, isEmpty, reason: 'pas dans le commit');
    expect(notes.discardedImages, [
      '.notium_voice/2026/12/18/20261218_204517_123456.ogg',
    ]);
  });

  testWidgets('plateforme sans enregistrement : pas de bouton micro', (
    tester,
  ) async {
    recorder.available = false;
    await pumpScreen(tester, EditorScreen(voice: services()));
    await tapBelowEditorText(tester);
    expect(find.byKey(const Key('editor-add-voice')), findsNothing);
    expect(find.byTooltip(fr.editorAddImage), findsOneWidget);
  });

  testWidgets('micro refusé : message, rien n\'est ajouté', (tester) async {
    recorder.allowed = false;
    await record(tester);
    await tester.pumpAndSettle();
    expect(find.text(fr.voicePermissionDenied), findsOneWidget);
    expect(recorder.calls, isEmpty);
    expect(_fieldText(tester), 'Idée');
  });

  /// Écrit un enregistrement Ogg Opus de 30 s (paquets factices : seule la
  /// durée compte ici) et ouvre la note, rendue en direct.
  Future<void> openReading(WidgetTester tester) async {
    final file = File(
      '${root.path}/.notium_voice/2026/12/18/20261218_204517_123456.ogg',
    )..createSync(recursive: true);
    await tester.runAsync(() async {
      final writer = OggOpusWriter(file.openWrite(), preSkip: 312);
      for (var i = 0; i < 1500; i++) {
        writer.add(Uint8List.fromList([0xf8, 0xff, 0xfe]), 960);
      }
      await writer.close();
    });
    final notes = await pumpScreen(
      tester,
      EditorScreen(
        path: 'n.md',
        initialText: '# Titre\n\n$_line\nFin',
        voice: services(),
      ),
      notes: [('n.md', '# Titre\n\n$_line\nFin')],
    );
    notes.voiceRoot = root;
    // Le curseur part en fin de note, hors de la ligne de l'enregistrement.
    await tapBelowEditorText(tester);
  }

  String key(String what) =>
      'voice-$what-${root.path}/.notium_voice/2026/12/18/'
      '20261218_204517_123456.ogg';

  testWidgets('CA-S03-H-5 : rendu en direct, le lecteur remplace la ligne, '
      'lecture et pause', (tester) async {
    await openReading(tester);
    final shown = editorShownText(tester);
    expect(shown, contains('Titre'));
    expect(shown, contains('Fin'));
    expect(shown, isNot(contains('{{Voice}}')));
    // Durée connue avant la lecture.
    expect(find.text('0:00 / 0:30'), findsOneWidget);

    final play = find.byIcon(Icons.play_arrow);
    expect(play, findsOneWidget);
    await tester.tap(play);
    await tester.pump();
    expect(find.byIcon(Icons.pause), findsOneWidget);
    player
      ..position = const Duration(seconds: 2)
      ..emit();
    await tester.pump();
    expect(find.text('0:02 / 0:30'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.pause));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();
    expect(player.calls, [
      'play 20261218_204517_123456.ogg 0:00',
      'pause',
      'resume',
    ]);
  });

  testWidgets('bug signalé le 19/12/2026 : un tap sur le lecteur, hors de '
      'ses boutons, place le curseur en fin de sa ligne', (tester) async {
    await openReading(tester);
    await tester.tap(find.text('0:00 / 0:30'));
    await tester.pumpAndSettle();
    const lineEnd = '# Titre\n\n'.length + _line.length - 1;
    final controller = tester.widget<TextField>(_text).controller!;
    expect(
      controller.selection,
      const TextSelection.collapsed(offset: lineEnd),
    );
    expect(player.calls, isEmpty);
  });

  for (final (label, frames) in [
    ('l\'écran redessiné pendant le clic', true),
    ('relâché avant l\'image suivante', false),
  ]) {
    testWidgets('bug du 24/12/2026 : sur PC, un clic un peu long sur lecture '
        'd\'une note pas encore enregistrée garde le lecteur, qui avance '
        '($label)', (tester) async {
      await record(tester);
      await tester.tap(find.byKey(const Key('voice-stop')));
      await tester.pumpAndSettle();
      final controller = tester.widget<TextField>(_text).controller!;
      final cursor = controller.selection;

      final click = await tester.startGesture(
        tester.getCenter(find.byIcon(Icons.play_arrow)),
        kind: PointerDeviceKind.mouse,
      );
      const hold = Duration(milliseconds: 150);
      await (frames ? tester.pump(hold) : tester.binding.delayed(hold));
      await click.up();
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      expect(player.calls, ['play 20261218_204517_123456.ogg 0:00']);
      expect(find.byIcon(Icons.pause), findsOneWidget);
      player
        ..position = const Duration(seconds: 2)
        ..emit();
      await tester.pumpAndSettle();
      expect(find.textContaining('0:02'), findsOneWidget);
      expect(controller.selection, cursor);

      // Le curseur se place de nouveau ensuite.
      controller.selection = const TextSelection.collapsed(offset: 1);
      expect(controller.selection.baseOffset, 1);
    }, variant: TargetPlatformVariant.desktop());
  }

  testWidgets(
    'bug du 18/12/2026 : après une première lecture complète, play relit '
    "l'enregistrement",
    (tester) async {
      await openReading(tester);
      await tester.tap(find.byIcon(Icons.play_arrow));
      await tester.pump();
      player.finish();
      await tester.pump();
      expect(find.byIcon(Icons.play_arrow), findsOneWidget);
      expect(find.text('0:00 / 0:30'), findsOneWidget);

      await tester.tap(find.byIcon(Icons.play_arrow));
      await tester.pump();
      expect(find.byIcon(Icons.pause), findsOneWidget);
      expect(player.calls, [
        'play 20261218_204517_123456.ogg 0:00',
        'play 20261218_204517_123456.ogg 0:00',
      ]);
    },
  );

  testWidgets('reculer et avancer de 10 secondes, avant et pendant la '
      'lecture (demande du 18/12/2026)', (tester) async {
    await openReading(tester);
    final back = find.byKey(ValueKey(key('back')));
    final forward = find.byKey(ValueKey(key('forward')));
    expect(find.byTooltip(fr.voiceBack), findsOneWidget);
    expect(find.byTooltip(fr.voiceForward), findsOneWidget);

    // Avant la lecture : la position choisie sert de départ.
    await tester.tap(forward);
    await tester.tap(forward);
    await tester.pump();
    expect(find.text('0:20 / 0:30'), findsOneWidget);
    await tester.tap(back);
    await tester.pump();
    expect(find.text('0:10 / 0:30'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();

    // Pendant la lecture : saut, borné au début et à la fin.
    player
      ..position = const Duration(seconds: 25)
      ..emit();
    await tester.pump();
    await tester.tap(forward);
    await tester.pump();
    expect(find.text('0:30 / 0:30'), findsOneWidget);
    player
      ..position = const Duration(seconds: 4)
      ..emit();
    await tester.pump();
    await tester.tap(back);
    await tester.pump();
    expect(player.calls, [
      'play 20261218_204517_123456.ogg 0:10',
      'seek 0:30',
      'seek 0:00',
    ]);
  });

  testWidgets('toucher la barre de lecture va au moment visé (demande du '
      '18/12/2026)', (tester) async {
    await openReading(tester);
    final bar = find.byKey(ValueKey(key('seek')));
    final rect = tester.getRect(bar);
    // Les extrémités de la piste sont en retrait du bord du curseur.
    final slider = tester.widget<Slider>(bar);
    expect(slider.onChanged, isNotNull);

    // Avant la lecture.
    await tester.tapAt(Offset(rect.center.dx, rect.center.dy));
    await tester.pump();
    expect(find.text('0:15 / 0:30'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();
    expect(player.calls.single, 'play 20261218_204517_123456.ogg 0:15');

    // Pendant la lecture, vers la fin de la barre.
    await tester.tapAt(Offset(rect.right - 1, rect.center.dy));
    await tester.pump();
    expect(player.calls.last, 'seek 0:30');
  });
}
