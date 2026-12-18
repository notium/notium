// Lecteur des enregistrements vocaux sur les cartes de la liste des notes, à
// la place de la ligne {{Voice}}(…), demandé par Bertrand le 18/12/2026.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/app/voice.dart';
import 'package:notium/core/audio/ogg_opus_writer.dart';
import 'package:notium/ui/screens/editor_screen.dart';
import 'package:notium/ui/screens/notes_list_screen.dart';

import '../fakes.dart';
import 'helpers.dart';

class _Player implements VoicePlayer {
  final calls = <String>[];
  final _states = StreamController<VoicePlayback>.broadcast();

  @override
  Stream<VoicePlayback> get playback => _states.stream;

  @override
  Future<void> play(File file, {Duration from = Duration.zero}) async {
    calls.add('play ${file.path.split('/').last}');
    _states.add(
      VoicePlayback(
        playing: true,
        position: from,
        duration: const Duration(seconds: 30),
      ),
    );
  }

  @override
  Future<void> pause() async => calls.add('pause');

  @override
  Future<void> resume() async => calls.add('resume');

  @override
  Future<void> seek(Duration position) async => calls.add('seek');

  @override
  Future<void> dispose() async => _states.close();
}

/// Image PNG de 1 × 1 pixel.
const _png =
    'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==';

const _voice = '{{Voice}}({{notium_voice}}/2026/12/18/memo.ogg)';

void main() {
  late Directory root;
  late _Player player;

  setUp(() {
    root = Directory.systemTemp.createTempSync('notium_card_voice');
    player = _Player();
  });
  tearDown(() => root.deleteSync(recursive: true));

  Future<FakeNotesController> pumpList(WidgetTester tester) async {
    // Enregistrement de 30 s ; seuls les en-têtes et la durée comptent.
    final file = File('${root.path}/.notium_voice/2026/12/18/memo.ogg')
      ..createSync(recursive: true);
    await tester.runAsync(() async {
      final writer = OggOpusWriter(file.openWrite(), preSkip: 312);
      for (var i = 0; i < 1500; i++) {
        writer.add(Uint8List.fromList([0xf8, 0xff, 0xfe]), 960);
      }
      await writer.close();
    });
    final notes = await pumpScreen(
      tester,
      NotesListScreen(
        voice: VoiceServices(
          recorder: () => throw UnimplementedError(),
          player: () => player,
        ),
      ),
      notes: [
        ('v.md', 'Mémo\n$_voice\n'),
        (
          'iv.md',
          'Photo et voix\n![Image]({{notium_img}}/2026/12/18/p.png)\n'
              '$_voice\n',
        ),
        ('m.md', 'Voix absente\n{{Voice}}({{notium_voice}}/2026/12/18/x.ogg)'),
        (
          'vi.md',
          '$_voice\nEntre les deux\n'
              '![Image]({{notium_img}}/2026/12/18/p.png)\nFin',
        ),
      ],
    );
    notes
      ..voiceRoot = root
      ..notifyListeners();
    await tester.pumpAndSettle();
    return notes;
  }

  testWidgets('la carte montre un lecteur au lieu de la ligne {{Voice}}', (
    tester,
  ) async {
    await pumpList(tester);
    final tile = find.byKey(const ValueKey('note-card-voice-v.md'));
    expect(tile, findsOneWidget);
    expect(find.byKey(const ValueKey('note-card-voice-iv.md')), findsOneWidget);
    // Le texte de la carte ne montre plus la ligne brute.
    expect(find.textContaining('{{Voice}}'), findsNothing);
    expect(find.textContaining('notium_voice'), findsNothing);
    expect(find.text('Mémo'), findsOneWidget);
    // Durée lue dans le fichier, avant toute lecture.
    expect(
      find.descendant(of: tile, matching: find.text('0:30')),
      findsOneWidget,
    );
    // Enregistrement introuvable : ni lecteur, ni ligne brute.
    expect(find.byKey(const ValueKey('note-card-voice-m.md')), findsNothing);
    expect(find.text('Voix absente'), findsOneWidget);
  });

  testWidgets('play lit l\'enregistrement sans ouvrir la note', (tester) async {
    await pumpList(tester);
    final tile = find.byKey(const ValueKey('note-card-voice-v.md'));
    await tester.tap(
      find.descendant(of: tile, matching: find.byIcon(Icons.play_arrow)),
    );
    await tester.pumpAndSettle();
    expect(player.calls, ['play memo.ogg']);
    expect(find.byType(EditorScreen), findsNothing);
    expect(
      find.descendant(of: tile, matching: find.byIcon(Icons.pause)),
      findsOneWidget,
    );
  });

  testWidgets('en sélection, toucher le lecteur sélectionne la carte', (
    tester,
  ) async {
    await pumpList(tester);
    await tester.longPress(find.byKey(const ValueKey('note-card-m.md')));
    await tester.pumpAndSettle();
    final tile = find.byKey(const ValueKey('note-card-voice-v.md'));
    await tester.tap(
      find.descendant(of: tile, matching: find.byIcon(Icons.play_arrow)),
    );
    await tester.pumpAndSettle();
    expect(player.calls, isEmpty);
    expect(find.byIcon(Icons.check_circle), findsNWidgets(2));
  });

  testWidgets('sur un téléphone, image, lecteur et texte tiennent dans la '
      'carte', (tester) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    await pumpList(tester);
    final card = tester.getRect(find.byKey(const ValueKey('note-card-v.md')));
    expect(card.width, lessThan(200));
    final tile = tester.getRect(
      find.byKey(const ValueKey('note-card-voice-v.md')),
    );
    expect(tile.left, greaterThanOrEqualTo(card.left));
    expect(tile.right, lessThanOrEqualTo(card.right));
    expect(find.text('Photo et voix'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('la carte garde l\'ordre de la note : texte, image et lecteur '
      'chacun dans son bloc (18/12/2026)', (tester) async {
    tester.view
      ..physicalSize = const Size(1080, 2340)
      ..devicePixelRatio = 3;
    addTearDown(tester.view.reset);
    File('${root.path}/.notium_img/2026/12/18/p.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(base64Decode(_png));
    final notes = await pumpList(tester);
    notes
      ..imageRoot = root
      ..notifyListeners();
    await tester.pumpAndSettle();
    Rect rect(String key) => tester.getRect(find.byKey(ValueKey(key)));

    // Texte, image, puis voix.
    final text = tester.getRect(find.text('Photo et voix'));
    final image = rect('note-card-image-iv.md');
    final voice = rect('note-card-voice-iv.md');
    expect(text.bottom, lessThanOrEqualTo(image.top));
    expect(image.bottom, lessThanOrEqualTo(voice.top));

    // Voix, texte, puis image.
    final voiceFirst = rect('note-card-voice-vi.md');
    final middle = tester.getRect(find.text('Entre les deux'));
    final imageLast = rect('note-card-image-vi.md');
    final card = rect('note-card-vi.md');
    // En haut de la carte (sa marge Material est de 4 px).
    expect(voiceFirst.top, lessThanOrEqualTo(card.top + 4));
    expect(voiceFirst.bottom, lessThanOrEqualTo(middle.top));
    expect(middle.bottom, lessThanOrEqualTo(imageLast.top));
    expect(tester.takeException(), isNull);
  });
}
