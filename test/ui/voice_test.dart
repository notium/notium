// Enregistrement vocal dans une note, demandé par Bertrand le 18/12/2026 :
// bouton à droite de l'image, enregistrement sans rester appuyé, pause,
// suppression ou arrêt qui l'ajoute à la note ; lecture et pause dans la vue.
import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/app/voice.dart';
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

class _FakePlayer implements VoicePlayer {
  final calls = <String>[];
  final _states = StreamController<VoicePlayback>.broadcast();

  @override
  Stream<VoicePlayback> get playback => _states.stream;

  void _emit(bool playing) => _states.add(
    VoicePlayback(
      playing: playing,
      position: const Duration(seconds: 2),
      duration: const Duration(seconds: 5),
    ),
  );

  @override
  Future<void> play(File file) async {
    calls.add('play ${file.path.split('/').last}');
    _emit(true);
  }

  @override
  Future<void> pause() async {
    calls.add('pause');
    _emit(false);
  }

  @override
  Future<void> resume() async {
    calls.add('resume');
    _emit(true);
  }

  @override
  bool get canSeek => true;

  @override
  Future<void> seek(Duration position) async {}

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
  }) async {
    final notes = await pumpScreen(
      tester,
      EditorScreen(initialText: text, voice: services()),
    );
    notes.voiceRoot = root;
    await tapBelowEditorText(tester);
    // À droite du bouton d'image.
    final image = tester.getCenter(find.byTooltip(fr.editorAddImage));
    final voice = tester.getCenter(find.byKey(const Key('editor-add-voice')));
    expect(voice.dx, greaterThan(image.dx));
    await tester.tap(find.byKey(const Key('editor-add-voice')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return notes;
  }

  testWidgets('un appui lance l\'enregistrement ; pause, reprise, puis arrêt '
      'qui l\'ajoute en fin de note et l\'enregistre avec elle', (
    tester,
  ) async {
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

  testWidgets('en lecture : le lecteur remplace la ligne, lecture et pause', (
    tester,
  ) async {
    File('${root.path}/.notium_voice/2026/12/18/20261218_204517_123456.ogg')
      ..createSync(recursive: true)
      ..writeAsStringSync('mp3');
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
    await tapBelowEditorText(tester);
    await tester.tap(find.byKey(const Key('editor-toggle-mode')));
    await tester.pumpAndSettle();
    expect(find.text('Titre'), findsOneWidget);
    expect(find.text('Fin'), findsOneWidget);
    expect(find.textContaining('{{Voice}}'), findsNothing);

    final play = find.byIcon(Icons.play_arrow);
    expect(play, findsOneWidget);
    await tester.tap(play);
    await tester.pump();
    expect(find.byIcon(Icons.pause), findsOneWidget);
    expect(find.text('0:02 / 0:05'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.pause));
    await tester.pump();
    await tester.tap(find.byIcon(Icons.play_arrow));
    await tester.pump();
    expect(player.calls, [
      'play 20261218_204517_123456.ogg',
      'pause',
      'resume',
    ]);
  });
}
