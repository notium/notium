import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'dart:typed_data';

import 'package:just_audio/just_audio.dart' as ja;
import 'package:record/record.dart' as rec;

import '../core/audio/ogg_opus_reader.dart';
import '../core/audio/ogg_opus_writer.dart';
import 'opus.dart';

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
        if (state.processingState == ja.ProcessingState.completed &&
            !_completed) {
          // Fin de lecture : just_audio reste « en lecture » et ignore
          // play() tant qu'on ne repositionne pas (bug du 18/12/2026).
          _completed = true;
          unawaited(_player.pause());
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
  String? _path;
  bool _completed = false;

  void _emit() {
    if (_controller.isClosed) return;
    _controller.add(
      VoicePlayback(
        playing: _player.playing && !_completed,
        position: _completed ? Duration.zero : _player.position,
        duration: _player.duration,
        completed: _completed,
      ),
    );
  }

  @override
  Stream<VoicePlayback> get playback => _controller.stream;

  @override
  Future<void> play(File file, {Duration from = Duration.zero}) async {
    if (_path != file.path) {
      await _player.setFilePath(file.path);
      _path = file.path;
    }
    _completed = false;
    await _player.seek(from);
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

/// Linux : Notium décode l'Ogg Opus avec la libopus du système et envoie le
/// son à `pw-play` (PipeWire, installé avec le bureau). Pause et saut
/// arrêtent `pw-play` puis le relancent à la bonne position.
class PipewireVoicePlayer implements VoicePlayer {
  PipewireVoicePlayer({
    this.command = 'pw-play',
    this.opusLibrary = 'libopus.so.0',
  });

  final String command;
  final String opusLibrary;
  final _controller = StreamController<VoicePlayback>.broadcast();
  final _clock = Stopwatch();
  String? _path;
  DecodedVoice? _audio;
  Process? _process;
  Timer? _tick;
  Duration _offset = Duration.zero;

  Duration get _duration => _audio?.duration ?? Duration.zero;

  Duration get _position {
    final at = _offset + _clock.elapsed;
    return at > _duration ? _duration : at;
  }

  void _emit({bool completed = false}) {
    if (_controller.isClosed) return;
    _controller.add(
      VoicePlayback(
        playing: _process != null,
        position: completed ? Duration.zero : _position,
        duration: _audio?.duration,
        completed: completed,
      ),
    );
  }

  @override
  Stream<VoicePlayback> get playback => _controller.stream;

  @override
  Future<void> play(File file, {Duration from = Duration.zero}) async {
    if (_path != file.path) {
      final path = file.path;
      final library = opusLibrary;
      _audio = await Isolate.run(() => decodeVoiceFile(path, library));
      _path = path;
    }
    await _startAt(from);
  }

  Future<void> _startAt(Duration from) async {
    await _stop();
    final audio = _audio!;
    _offset = from < Duration.zero
        ? Duration.zero
        : (from > audio.duration ? audio.duration : from);
    final process = _process = await Process.start(command, [
      '--raw',
      '--rate',
      '48000',
      '--channels',
      '${audio.channels}',
      '--format',
      's16',
      '-',
    ]);
    unawaited(process.stdout.drain<void>());
    unawaited(process.stderr.drain<void>());
    final start = _offset.inMicroseconds * 48000 ~/ 1000000 * audio.channels;
    process.stdin.add(
      audio.pcm.buffer.asUint8List(
        audio.pcm.offsetInBytes + start * 2,
        (audio.pcm.length - start) * 2,
      ),
    );
    // Le processus arrêté pour une pause ferme le tube : erreur attendue.
    unawaited(process.stdin.close().then((_) {}, onError: (_) {}));
    _clock
      ..reset()
      ..start();
    _tick = Timer.periodic(const Duration(milliseconds: 200), (_) => _emit());
    unawaited(
      process.exitCode.then((_) {
        if (_process != process) return;
        // Fin naturelle : retour au début.
        _process = null;
        _tick?.cancel();
        _clock
          ..stop()
          ..reset();
        _offset = Duration.zero;
        _emit(completed: true);
      }),
    );
    _emit();
  }

  /// Arrête `pw-play` sans signaler de fin de lecture.
  Future<void> _stop() async {
    _tick?.cancel();
    final process = _process;
    _process = null;
    if (process == null) return;
    _offset = _position;
    _clock
      ..stop()
      ..reset();
    process.kill();
    await process.exitCode;
  }

  @override
  Future<void> pause() async {
    await _stop();
    _emit();
  }

  @override
  Future<void> resume() async {
    if (_audio == null || _process != null) return;
    await _startAt(_offset);
  }

  @override
  Future<void> seek(Duration position) async {
    if (_audio == null) return;
    if (_process != null) {
      await _startAt(position);
    } else {
      _offset = position < Duration.zero
          ? Duration.zero
          : (position > _duration ? _duration : position);
      _emit();
    }
  }

  @override
  Future<void> dispose() async {
    await _stop();
    await _controller.close();
  }
}

/// Son décodé d'un enregistrement : échantillons 16 bits entrelacés, 48 kHz.
class DecodedVoice {
  const DecodedVoice(this.channels, this.pcm);

  final int channels;
  final Int16List pcm;

  Duration get duration =>
      Duration(microseconds: pcm.length ~/ channels * 1000000 ~/ 48000);
}

/// Décode un fichier Ogg Opus, avance de l'encodeur retirée.
DecodedVoice decodeVoiceFile(String path, String opusLibrary) {
  final stream = OggOpusStream.parse(File(path).readAsBytesSync());
  final decoder = OpusDecoder(channels: stream.channels, library: opusLibrary);
  try {
    final total = (stream.preSkip + stream.samples) * stream.channels;
    final pcm = Int16List(total);
    var at = 0;
    for (final packet in stream.packets) {
      if (at >= total) break;
      final frame = decoder.decode(packet);
      final take = frame.length < total - at ? frame.length : total - at;
      pcm.setRange(at, at + take, frame);
      at += take;
    }
    final skip = stream.preSkip * stream.channels;
    return DecodedVoice(
      stream.channels,
      Int16List.sublistView(pcm, skip < at ? skip : at, at),
    );
  } finally {
    decoder.dispose();
  }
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
    if (_samples > 0) {
      // Trame de silence : fait sortir de l'encodeur ses derniers
      // échantillons (son avance), sans quoi la fin serait tronquée.
      _encodeFrame(Uint8List(OpusEncoder.frameSamples * 2), valid: 0);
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
