// Enregistrement vocal sous Linux (demande de Bertrand du 18/12/2026) : Opus
// mono 48 kHz, 32 kbit/s, en Ogg, par la libopus du système. La capture
// PipeWire est remplacée par un générateur de son.
@TestOn('linux')
library;

import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:notium/app/voice.dart';
import 'package:notium/app/voice_device.dart';
import 'package:notium/core/audio/ogg_opus_reader.dart';
import 'package:notium/core/audio/ogg_opus_writer.dart';

/// Un la à 440 Hz, en continu, au format de `pw-record --raw` (s16, mono,
/// 48 kHz), au rythme réel.
const _tone = '''
import math, struct, sys, time
t = 0
while True:
    sys.stdout.buffer.write(b"".join(
        struct.pack("<h", int(8000 * math.sin(2 * math.pi * 440 * (t + i) / 48000)))
        for i in range(4800)))
    sys.stdout.flush()
    t += 4800
    time.sleep(0.1)
''';

/// Pages Ogg du fichier : (indicateurs, position, données).
List<(int, int, Uint8List)> _pages(Uint8List bytes) {
  final pages = <(int, int, Uint8List)>[];
  var at = 0;
  while (at < bytes.length) {
    final view = ByteData.sublistView(bytes, at);
    expect(String.fromCharCodes(bytes.sublist(at, at + 4)), 'OggS');
    final count = view.getUint8(26);
    var size = 0;
    for (var i = 0; i < count; i++) {
      size += view.getUint8(27 + i);
    }
    final length = 27 + count + size;
    final page = Uint8List.fromList(bytes.sublist(at, at + length));
    final crc = ByteData.sublistView(page).getUint32(22, Endian.little);
    ByteData.sublistView(page).setUint32(22, 0, Endian.little);
    expect(oggCrc(page), crc, reason: 'CRC de la page');
    pages.add((
      view.getUint8(5),
      view.getInt64(6, Endian.little),
      Uint8List.sublistView(bytes, at + 27 + count, at + length),
    ));
    at += length;
  }
  return pages;
}

void main() {
  final hasOpus =
      File('/usr/lib/x86_64-linux-gnu/libopus.so.0').existsSync() ||
      File('/usr/lib/aarch64-linux-gnu/libopus.so.0').existsSync();

  test('pause et reprise : un fichier Ogg Opus valide, mono 48 kHz, sans '
      'le temps de pause', () async {
    final temp = Directory.systemTemp.createTempSync('notium_voice_linux');
    addTearDown(() => temp.deleteSync(recursive: true));
    final file = File('${temp.path}/a.ogg');
    final recorder = LinuxVoiceRecorder(
      command: 'python3',
      arguments: ['-c', _tone],
    );
    expect(recorder.extension, '.ogg');
    expect(await recorder.isAvailable(), isTrue);

    await recorder.start(file);
    await Future<void>.delayed(const Duration(milliseconds: 800));
    await recorder.pause();
    await Future<void>.delayed(const Duration(milliseconds: 800));
    await recorder.resume();
    await Future<void>.delayed(const Duration(milliseconds: 800));
    await recorder.stop();

    final pages = _pages(file.readAsBytesSync());
    final head = pages.first.$3;
    expect(String.fromCharCodes(head.sublist(0, 8)), 'OpusHead');
    final headData = ByteData.sublistView(head);
    expect(headData.getUint8(9), 1, reason: 'mono');
    expect(headData.getUint32(12, Endian.little), 48000);
    final preSkip = headData.getUint16(10, Endian.little);
    expect(pages.first.$1 & 2, 2, reason: 'début du flux');
    expect(String.fromCharCodes(pages[1].$3.sublist(0, 8)), 'OpusTags');
    expect(pages.last.$1 & 4, 4, reason: 'fin du flux');

    // Environ 1,6 s gardée sur 2,4 s : la pause n'est pas enregistrée.
    final seconds = (pages.last.$2 - preSkip) / 48000;
    expect(seconds, inInclusiveRange(1.2, 2.0));
    // 32 kbit/s : environ 4 Ko par seconde, en-têtes compris.
    expect(file.lengthSync() / seconds, lessThan(6000));

    expect(
      oggOpusDuration(file)!.inMilliseconds,
      closeTo(seconds * 1000, 1),
      reason: 'durée lue par le lecteur Linux',
    );

    if (Process.runSync('sh', ['-c', 'command -v gst-launch-1.0']).exitCode ==
        0) {
      final decode = Process.runSync('gst-launch-1.0', [
        '-q',
        'filesrc',
        'location=${file.path}',
        '!',
        'oggdemux',
        '!',
        'opusdec',
        '!',
        'fakesink',
      ]);
      expect(decode.exitCode, 0, reason: '${decode.stderr}');
    }
  }, skip: hasOpus ? false : 'libopus absente');

  test('supprimer avant l\'arrêt : plus de fichier', () async {
    final temp = Directory.systemTemp.createTempSync('notium_voice_linux');
    addTearDown(() => temp.deleteSync(recursive: true));
    final file = File('${temp.path}/b.ogg');
    final recorder = LinuxVoiceRecorder(
      command: 'python3',
      arguments: ['-c', _tone],
    );
    await recorder.start(file);
    await Future<void>.delayed(const Duration(milliseconds: 400));
    await recorder.cancel();
    expect(file.existsSync(), isFalse);
  }, skip: hasOpus ? false : 'libopus absente');

  test('capture impossible : erreur, sans fichier', () async {
    final temp = Directory.systemTemp.createTempSync('notium_voice_linux');
    addTearDown(() => temp.deleteSync(recursive: true));
    final file = File('${temp.path}/c.ogg');
    final recorder = LinuxVoiceRecorder(command: 'false', arguments: const []);
    await expectLater(recorder.start(file), throwsA(isA<ProcessException>()));
    expect(file.existsSync(), isFalse);
  }, skip: hasOpus ? false : 'libopus absente');

  group('lecture sous Linux (pw-play simulé)', () {
    late Directory temp;
    late File voice;
    late File log;

    setUp(() async {
      temp = Directory.systemTemp.createTempSync('notium_voice_play');
      voice = File('${temp.path}/v.ogg');
      log = File('${temp.path}/starts.log');
      final recorder = LinuxVoiceRecorder(
        command: 'python3',
        arguments: ['-c', _tone],
      );
      await recorder.start(voice);
      await Future<void>.delayed(const Duration(milliseconds: 1500));
      await recorder.stop();
    });
    tearDown(() => temp.deleteSync(recursive: true));

    /// Faux `pw-play` : note son lancement et ses arguments, puis copie le son
    /// reçu (rapide) ou attend sans lire (lent, comme une lecture en cours).
    String fake({required bool slow}) {
      final script = File('${temp.path}/${slow ? 'slow' : 'fast'}-pw-play')
        ..writeAsStringSync(
          '#!/bin/sh\n'
          'echo "\$*" >> ${log.path}\n'
          '${slow ? 'exec sleep 30' : 'exec cat > ${temp.path}/pcm-\$\$'}\n',
        );
      Process.runSync('chmod', ['+x', script.path]);
      return script.path;
    }

    Iterable<File> outputs() => temp.listSync().whereType<File>().where(
      (f) => f.path.split('/').last.startsWith('pcm-'),
    );

    test('décodage : la durée du fichier, et du son, pas du silence', () {
      final audio = decodeVoiceFile(voice.path, 'libopus.so.0');
      expect(audio.channels, 1);
      expect(
        audio.duration.inMilliseconds,
        closeTo(oggOpusDuration(voice)!.inMilliseconds, 1),
      );
      final middle = audio.pcm.sublist(
        audio.pcm.length ~/ 4,
        audio.pcm.length * 3 ~/ 4,
      );
      final peak = middle.map((v) => v.abs()).reduce((a, b) => a > b ? a : b);
      expect(peak, greaterThan(4000), reason: 'le la à 440 Hz est restitué');
    }, skip: hasOpus ? false : 'libopus absente');

    test('bug du 18/12/2026 : après une lecture complète, play relit '
        "l'enregistrement depuis le début", () async {
      final player = PipewireVoicePlayer(command: fake(slow: false));
      final states = <VoicePlayback>[];
      player.playback.listen(states.add);
      final audio = decodeVoiceFile(voice.path, 'libopus.so.0');

      await player.play(voice);
      await _until(() => states.any((s) => s.completed));
      states.clear();
      await player.play(voice);
      await _until(() => states.any((s) => s.completed));
      await player.dispose();

      expect(log.readAsLinesSync(), [
        '--raw --rate 48000 --channels 1 --format s16 -',
        '--raw --rate 48000 --channels 1 --format s16 -',
      ]);
      for (final out in outputs()) {
        expect(out.lengthSync(), audio.pcm.length * 2);
      }
    }, skip: hasOpus ? false : 'libopus absente');

    test('lecture à partir d\'un moment précis', () async {
      final player = PipewireVoicePlayer(command: fake(slow: false));
      final states = <VoicePlayback>[];
      player.playback.listen(states.add);
      final audio = decodeVoiceFile(voice.path, 'libopus.so.0');
      await player.play(voice, from: const Duration(seconds: 1));
      await _until(() => states.any((s) => s.completed));
      await player.dispose();
      expect(outputs().single.lengthSync(), (audio.pcm.length - 48000) * 2);
    }, skip: hasOpus ? false : 'libopus absente');

    test(
      'pause, reprise et saut relancent pw-play à la bonne position',
      () async {
        final player = PipewireVoicePlayer(command: fake(slow: true));
        final states = <VoicePlayback>[];
        player.playback.listen(states.add);
        // Les états arrivent de façon asynchrone.
        Future<VoicePlayback> last() async {
          await Future<void>.delayed(Duration.zero);
          return states.last;
        }

        await player.play(voice);
        await Future<void>.delayed(const Duration(milliseconds: 300));
        expect((await last()).playing, isTrue);
        await player.pause();
        final paused = await last();
        expect(paused.playing, isFalse);
        expect(paused.position.inMilliseconds, inInclusiveRange(250, 600));

        // En pause : le saut déplace seulement la position.
        await player.seek(const Duration(milliseconds: 1000));
        expect((await last()).position, const Duration(milliseconds: 1000));
        expect(log.readAsLinesSync(), hasLength(1));

        await player.resume();
        expect((await last()).playing, isTrue);
        expect(
          (await last()).position.inMilliseconds,
          inInclusiveRange(1000, 1100),
        );
        await player.seek(Duration.zero);
        expect((await last()).playing, isTrue);
        expect((await last()).position.inMilliseconds, lessThan(100));
        expect(log.readAsLinesSync(), hasLength(3));
        expect(states.any((s) => s.completed), isFalse);
        await player.dispose();
      },
      skip: hasOpus ? false : 'libopus absente',
    );
  });
}

Future<void> _until(bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }
  expect(done(), isTrue);
}
