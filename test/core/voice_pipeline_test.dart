// Notes vocales sous Windows (demande de Bertrand du 22/12/2026) : Windows
// partage avec Linux l'encodage Ogg Opus et la lecture du son décodé ; seules
// la capture (paquet `record`) et la sortie audio (waveOut) diffèrent. Ces
// tests vérifient la partie commune avec une capture et une sortie simulées,
// et la libopus du système (la sortie waveOut ne se teste que sous Windows).
@TestOn('linux')
library;

import 'dart:async';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:notium/app/voice.dart';
import 'package:notium/app/voice_device.dart';
import 'package:notium/core/audio/ogg_opus_reader.dart';

/// Capture simulée : le test pousse lui-même le son brut.
class _FakeCaptureRecorder extends OggOpusVoiceRecorder {
  _FakeCaptureRecorder({this.closes = true, this.tail})
    : super(opusLibrary: 'libopus.so.0');

  /// La source se ferme-t-elle quand on l'arrête ?
  final bool closes;

  /// Derniers échantillons livrés au moment de l'arrêt, comme un micro.
  final Uint8List? tail;

  late StreamController<List<int>> source;
  var closed = false;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<Stream<List<int>>> openCapture() async {
    source = StreamController<List<int>>();
    return source.stream;
  }

  @override
  Future<void> closeCapture() async {
    closed = true;
    if (!closes) return;
    if (tail != null) source.add(tail!);
    await source.close();
  }

  /// Pousse [seconds] de la à 440 Hz, par morceaux de taille irrégulière.
  void push(double seconds) {
    final samples = (seconds * 48000).round();
    final bytes = ByteData(samples * 2);
    for (var i = 0; i < samples; i++) {
      bytes.setInt16(
        i * 2,
        (8000 * sin(2 * pi * 440 * i / 48000)).round(),
        Endian.little,
      );
    }
    final all = bytes.buffer.asUint8List();
    for (var at = 0; at < all.length; at += 1234) {
      source.add(all.sublist(at, min(at + 1234, all.length)));
    }
  }
}

/// Sortie simulée : note chaque démarrage ; le test décide de la fin du son.
class _FakeOutput implements PcmOutput {
  final starts = <int>[];
  final playing = <_FakePlayback>[];

  @override
  Future<PcmPlayback> start(DecodedVoice audio, int startFrame) async {
    starts.add(startFrame);
    final playback = _FakePlayback();
    playing.add(playback);
    return playback;
  }
}

class _FakePlayback implements PcmPlayback {
  final _done = Completer<void>();
  var stopped = false;

  void finish() => _done.complete();

  @override
  Future<void> get done => _done.future;

  @override
  Future<void> stop() async {
    stopped = true;
    if (!_done.isCompleted) _done.complete();
  }
}

void main() {
  final hasOpus =
      File('/usr/lib/x86_64-linux-gnu/libopus.so.0').existsSync() ||
      File('/usr/lib/aarch64-linux-gnu/libopus.so.0').existsSync();
  final skip = hasOpus ? false : 'libopus absente';

  late Directory temp;
  setUp(() => temp = Directory.systemTemp.createTempSync('notium_voice_pipe'));
  tearDown(() => temp.deleteSync(recursive: true));

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test('Windows, demande du 22/12/2026 : le son capturé devient un Ogg Opus '
      'de la bonne durée, sans la pause', () async {
    final file = File('${temp.path}/a.ogg');
    final recorder = _FakeCaptureRecorder(tail: Uint8List(4800 * 2));
    expect(recorder.extension, '.ogg');
    expect(await recorder.isAvailable(), isTrue);

    await recorder.start(file);
    recorder.push(1);
    await settle();
    await recorder.pause();
    recorder.push(1);
    await settle();
    await recorder.resume();
    recorder.push(0.5);
    await settle();
    await recorder.stop();

    expect(recorder.closed, isTrue);
    // 1 s + 0,5 s + 0,1 s livrés à l'arrêt ; la seconde en pause est ignorée.
    expect(oggOpusDuration(file)!.inMilliseconds, 1600);
    final audio = decodeVoiceFile(file.path, 'libopus.so.0');
    expect(audio.channels, 1);
    expect(audio.duration.inMilliseconds, 1600);
    final middle = audio.pcm.sublist(10000, 40000);
    expect(middle.map((v) => v.abs()).reduce(max), greaterThan(4000));
  }, skip: skip);

  test(
    'Windows : une capture qui ne se ferme pas ne bloque pas l\'arrêt',
    () async {
      final file = File('${temp.path}/b.ogg');
      final recorder = _FakeCaptureRecorder(closes: false);
      await recorder.start(file);
      recorder.push(0.5);
      await settle();
      await recorder.stop().timeout(const Duration(seconds: 5));
      expect(oggOpusDuration(file)!.inMilliseconds, 500);
    },
    skip: skip,
  );

  test('Windows : arrêt sans son, puis annulation : aucun fichier', () async {
    final empty = File('${temp.path}/c.ogg');
    final recorder = _FakeCaptureRecorder();
    await recorder.start(empty);
    await expectLater(recorder.stop(), throwsA(isA<FileSystemException>()));
    expect(empty.existsSync(), isFalse);

    final cancelled = File('${temp.path}/d.ogg');
    await recorder.start(cancelled);
    recorder.push(0.3);
    await settle();
    await recorder.cancel();
    expect(cancelled.existsSync(), isFalse);
  }, skip: skip);

  test('Windows : libopus introuvable, enregistrement indisponible', () async {
    expect(
      await WindowsVoiceRecorder(
        opusLibrary: 'absente.dll',
        mediaLibraries: const [],
      ).isAvailable(),
      isFalse,
    );
  });

  test('bug du 24/12/2026 : sans Media Foundation (Windows N), '
      'l\'enregistrement est indisponible, sans appeler record', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('com.llfbandit.record/messages');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    final calls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call.method);
      return call.method == 'isEncoderSupported' ? true : null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    Future<bool> available(List<String> libraries) => WindowsVoiceRecorder(
      opusLibrary: 'libopus.so.0',
      mediaLibraries: libraries,
    ).isAvailable();

    expect(windowsMediaLibraries, ['mf.dll', 'mfplat.dll', 'mfreadwrite.dll']);
    expect(await available(['libc.so.6', 'absente.dll']), isFalse);
    expect(calls, isEmpty);

    expect(await available(['libc.so.6']), isTrue);
    expect(calls, contains('isEncoderSupported'));
  }, skip: skip);

  test('Windows : lecture, pause, saut et fin sur la sortie audio', () async {
    final voice = File('${temp.path}/v.ogg');
    final recorder = _FakeCaptureRecorder();
    await recorder.start(voice);
    recorder.push(2);
    await settle();
    await recorder.stop();

    final output = _FakeOutput();
    final player = DecodedVoicePlayer(
      output: output,
      opusLibrary: 'libopus.so.0',
    );
    final states = <VoicePlayback>[];
    player.playback.listen(states.add);

    await player.play(voice, from: const Duration(milliseconds: 500));
    await settle();
    expect(output.starts, [24000], reason: '0,5 s à 48 kHz');
    expect(states.last.playing, isTrue);
    expect(states.last.duration, const Duration(seconds: 2));

    await player.pause();
    await settle();
    expect(output.playing.single.stopped, isTrue);
    expect(states.last.playing, isFalse);
    expect(states.any((s) => s.completed), isFalse, reason: 'pas une fin');

    await player.seek(const Duration(seconds: 1));
    await settle();
    expect(states.last.position, const Duration(seconds: 1));
    expect(output.starts, hasLength(1), reason: 'en pause, rien ne joue');

    await player.resume();
    await settle();
    expect(output.starts.last, 48000);

    // Fin naturelle du son : retour au début, et play relit depuis le début.
    output.playing.last.finish();
    await settle();
    expect(states.last.completed, isTrue);
    expect(states.last.playing, isFalse);
    await player.play(voice);
    expect(output.starts.last, 0);
    await player.dispose();
  }, skip: skip);

  test('bug du 24/12/2026 : un lecteur fermé pendant le décodage ne lance pas '
      'un son que rien n\'arrêterait', () async {
    final voice = File('${temp.path}/v.ogg');
    final recorder = _FakeCaptureRecorder();
    await recorder.start(voice);
    recorder.push(1);
    await settle();
    await recorder.stop();

    final output = _FakeOutput();
    final player = DecodedVoicePlayer(
      output: output,
      opusLibrary: 'libopus.so.0',
    );
    final starting = player.play(voice);
    await player.dispose();
    await starting;
    expect(output.starts, isEmpty);
  }, skip: skip);
}
