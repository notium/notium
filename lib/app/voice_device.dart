import 'dart:async';
import 'dart:io';

import 'dart:typed_data';

import 'package:just_audio/just_audio.dart' as ja;
import 'package:record/record.dart' as rec;

import '../core/audio/ogg_opus_writer.dart';
import 'opus_encoder.dart';

import 'voice.dart';

/// Services vocaux de l'appareil.
const deviceVoiceServices = VoiceServices(
  recorder: createDeviceRecorder,
  player: createDevicePlayer,
);

/// Enregistreur de la plateforme ; Windows viendra dans une étape séparée,
/// avec une libopus embarquée.
VoiceRecorder createDeviceRecorder() => switch (Platform.operatingSystem) {
  'linux' => LinuxVoiceRecorder(),
  'android' => AndroidVoiceRecorder(),
  _ => const UnavailableVoiceRecorder(),
};

/// Pas d'enregistrement sur cette plateforme : le bouton est masqué.
class UnavailableVoiceRecorder implements VoiceRecorder {
  const UnavailableVoiceRecorder();

  @override
  String get extension => '.ogg';

  @override
  Future<bool> isAvailable() async => false;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> start(File file) => throw UnsupportedError('voice');

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> stop() async {}

  @override
  Future<void> cancel() async {}
}

/// Lecteur de la plateforme.
VoicePlayer createDevicePlayer() =>
    Platform.isLinux ? PipewireVoicePlayer() : JustAudioVoicePlayer();

/// Android : lecture par `just_audio` (ExoPlayer, qui lit l'Ogg Opus).
class JustAudioVoicePlayer implements VoicePlayer {
  JustAudioVoicePlayer() {
    _subs = [
      _player.playerStateStream.listen((state) {
        if (state.processingState == ja.ProcessingState.completed) {
          unawaited(_player.pause());
          unawaited(_player.seek(Duration.zero));
        }
        _emit();
      }),
      _player.positionStream.listen((_) => _emit()),
      _player.durationStream.listen((_) => _emit()),
    ];
  }

  final _player = ja.AudioPlayer();
  final _controller = StreamController<VoicePlayback>.broadcast();
  late final List<StreamSubscription<Object?>> _subs;

  void _emit() => _controller.add(
    VoicePlayback(
      playing:
          _player.playing &&
          _player.processingState != ja.ProcessingState.completed,
      position: _player.position,
      duration: _player.duration,
    ),
  );

  @override
  Stream<VoicePlayback> get playback => _controller.stream;

  @override
  bool get canSeek => true;

  @override
  Future<void> play(File file) async {
    await _player.setFilePath(file.path);
    unawaited(_player.play());
  }

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> resume() async => unawaited(_player.play());

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> dispose() async {
    for (final sub in _subs) {
      await sub.cancel();
    }
    await _player.dispose();
    await _controller.close();
  }
}

/// Linux : lecture par `pw-play` (PipeWire, installé avec le bureau), qui
/// lit l'Ogg Opus. La pause suspend le processus ; la position est comptée
/// par Notium, la durée lue dans le fichier.
class PipewireVoicePlayer implements VoicePlayer {
  PipewireVoicePlayer({this.command = 'pw-play'});

  final String command;
  final _controller = StreamController<VoicePlayback>.broadcast();
  final _clock = Stopwatch();
  Process? _process;
  Timer? _tick;
  Duration? _duration;

  void _emit() => _controller.add(
    VoicePlayback(
      playing: _process != null && _clock.isRunning,
      position: _clock.elapsed,
      duration: _duration,
    ),
  );

  @override
  Stream<VoicePlayback> get playback => _controller.stream;

  @override
  bool get canSeek => false;

  @override
  Future<void> play(File file) async {
    _duration = oggOpusDuration(file);
    _clock
      ..reset()
      ..start();
    final process = _process = await Process.start(command, [file.path]);
    unawaited(process.stdout.drain<void>());
    unawaited(process.stderr.drain<void>());
    _tick = Timer.periodic(const Duration(milliseconds: 200), (_) => _emit());
    unawaited(
      process.exitCode.then((_) {
        if (_process != process) return;
        _process = null;
        _tick?.cancel();
        _clock
          ..stop()
          ..reset();
        if (!_controller.isClosed) _emit();
      }),
    );
    _emit();
  }

  @override
  Future<void> pause() async {
    _process?.kill(ProcessSignal.sigstop);
    _clock.stop();
    _emit();
  }

  @override
  Future<void> resume() async {
    final process = _process;
    if (process == null) return;
    process.kill(ProcessSignal.sigcont);
    _clock.start();
    _emit();
  }

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> dispose() async {
    _tick?.cancel();
    final process = _process;
    _process = null;
    if (process != null) {
      process
        ..kill(ProcessSignal.sigcont)
        ..kill();
    }
    await _controller.close();
  }
}

/// Durée d'un fichier Ogg Opus : position de sa dernière page, moins
/// l'avance de l'en-tête. Null si le fichier n'est pas lisible ainsi.
Duration? oggOpusDuration(File file) {
  try {
    final bytes = file.readAsBytesSync();
    if (bytes.length < 47) return null;
    final head = ByteData.sublistView(bytes);
    // Première page : 27 octets d'en-tête, 1 segment, puis OpusHead, dont
    // l'avance est à l'octet 10.
    final preSkip = head.getUint16(38, Endian.little);
    for (var at = bytes.length - 27; at >= 0; at--) {
      if (bytes[at] == 0x4f &&
          bytes[at + 1] == 0x67 &&
          bytes[at + 2] == 0x67 &&
          bytes[at + 3] == 0x53) {
        final granule = head.getInt64(at + 6, Endian.little);
        final samples = granule - preSkip;
        if (samples <= 0) return null;
        return Duration(microseconds: samples * 1000000 ~/ 48000);
      }
    }
  } catch (_) {
    // Fichier illisible : durée inconnue.
  }
  return null;
}

/// Réglages retenus pour la dictée (Bertrand, 18/12/2026) : Opus mono,
/// 48 kHz (pleine bande), 32 kbit/s à débit variable, profil voix, `.ogg`.
const voiceBitrate = 32000;
const voiceSampleRate = 48000;

/// Android 10 et plus : MediaRecorder, Opus dans un conteneur Ogg. En
/// dessous, le bouton micro est masqué ([isAvailable] est faux).
class AndroidVoiceRecorder implements VoiceRecorder {
  final _recorder = rec.AudioRecorder();

  @override
  String get extension => '.ogg';

  @override
  Future<bool> isAvailable() =>
      _recorder.isEncoderSupported(rec.AudioEncoder.opus);

  @override
  Future<bool> requestPermission() => _recorder.hasPermission();

  @override
  Future<void> start(File file) => _recorder.start(
    const rec.RecordConfig(
      encoder: rec.AudioEncoder.opus,
      bitRate: voiceBitrate,
      sampleRate: voiceSampleRate,
      numChannels: 1,
    ),
    path: file.path,
  );

  @override
  Future<void> pause() => _recorder.pause();

  @override
  Future<void> resume() => _recorder.resume();

  @override
  Future<void> stop() async {
    await _recorder.stop();
    await _recorder.dispose();
  }

  @override
  Future<void> cancel() async {
    await _recorder.cancel();
    await _recorder.dispose();
  }
}

/// Linux : capture par PipeWire (`pw-record`, installé avec le bureau),
/// encodage par la libopus du système, conteneur Ogg écrit par Notium. Rien
/// n'est à installer en plus.
///
/// En pause, la capture continue mais les échantillons sont ignorés.
class LinuxVoiceRecorder implements VoiceRecorder {
  LinuxVoiceRecorder({
    this.command = 'pw-record',
    this.arguments = const [
      '--raw',
      '--rate',
      '48000',
      '--channels',
      '1',
      '--format',
      's16',
      '-',
    ],
    this.opusLibrary = 'libopus.so.0',
  });

  final String command;
  final List<String> arguments;
  final String opusLibrary;

  @override
  String get extension => '.ogg';

  Process? _process;
  OpusEncoder? _encoder;
  OggOpusWriter? _writer;
  File? _file;
  bool _paused = false;
  final _pending = BytesBuilder();
  int _samples = 0;
  Future<void>? _reading;

  @override
  Future<bool> isAvailable() async {
    try {
      OpusEncoder(library: opusLibrary).dispose();
      return true;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<void> start(File file) async {
    _file = file;
    final encoder = _encoder = OpusEncoder(
      bitrate: voiceBitrate,
      library: opusLibrary,
    );
    _writer = OggOpusWriter(file.openWrite(), preSkip: encoder.preSkip);
    final process = _process = await Process.start(command, arguments);
    unawaited(process.stderr.drain<void>());
    _reading = process.stdout.forEach(_onPcm);
    final early = await process.exitCode
        .then<int?>((code) => code)
        .timeout(const Duration(milliseconds: 300), onTimeout: () => null);
    if (early != null) {
      await cancel();
      throw ProcessException(command, arguments, 'exited with $early', early);
    }
  }

  void _onPcm(List<int> bytes) {
    if (_paused) return;
    _pending.add(bytes);
    const frameBytes = OpusEncoder.frameSamples * 2;
    if (_pending.length < frameBytes) return;
    final all = _pending.takeBytes();
    final whole = all.length - all.length % frameBytes;
    for (var at = 0; at < whole; at += frameBytes) {
      _encodeFrame(Uint8List.sublistView(all, at, at + frameBytes));
    }
    _pending.add(Uint8List.sublistView(all, whole));
  }

  void _encodeFrame(Uint8List bytes, {int? valid}) {
    final frame = Int16List(OpusEncoder.frameSamples);
    final data = ByteData.sublistView(bytes);
    for (var i = 0; i < bytes.length ~/ 2; i++) {
      frame[i] = data.getInt16(i * 2, Endian.little);
    }
    _writer!.add(_encoder!.encode(frame), OpusEncoder.frameSamples);
    _samples += valid ?? OpusEncoder.frameSamples;
  }

  Future<void> _stopCapture() async {
    final process = _process;
    _process = null;
    if (process == null) return;
    process.kill();
    await process.exitCode;
    await _reading;
  }

  @override
  Future<void> pause() async => _paused = true;

  @override
  Future<void> resume() async {
    _pending.clear();
    _paused = false;
  }

  @override
  Future<void> stop() async {
    await _stopCapture();
    final rest = _pending.takeBytes();
    if (!_paused && rest.length >= 2) {
      final padded = Uint8List(OpusEncoder.frameSamples * 2)..setAll(0, rest);
      _encodeFrame(padded, valid: rest.length ~/ 2);
    }
    await _writer!.close(validSamples: _samples);
    _encoder!.dispose();
    if (_samples == 0) {
      await _file!.delete();
      throw const FileSystemException('empty recording');
    }
  }

  @override
  Future<void> cancel() async {
    await _stopCapture();
    await _writer?.close();
    _writer = null;
    _encoder?.dispose();
    _encoder = null;
    final file = _file;
    if (file != null && await file.exists()) await file.delete();
  }
}
