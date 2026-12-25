import 'dart:async';
import 'dart:ffi' show DynamicLibrary;
import 'dart:io';
import 'dart:isolate';

import 'dart:typed_data';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/services.dart';
import 'package:just_audio/just_audio.dart' as ja;
import 'package:record/record.dart' as rec;

import '../core/audio/ogg_opus_reader.dart';
import '../core/audio/ogg_opus_writer.dart';
import '../l10n/app_localizations.dart';
import 'locale.dart';
import 'opus.dart';
import 'windows_audio.dart';

import 'voice.dart';

/// Services vocaux de l'appareil.
const deviceVoiceServices = VoiceServices(
  recorder: createDeviceRecorder,
  player: createDevicePlayer,
);

/// Nom de la libopus : celle du système sous Linux, celle livrée à côté de
/// `notium.exe` sous Windows (construite depuis le fork `notium/opus`).
String get opusLibraryName => Platform.isWindows ? 'opus.dll' : 'libopus.so.0';

/// Enregistreur de la plateforme.
VoiceRecorder createDeviceRecorder() => switch (Platform.operatingSystem) {
  'linux' => LinuxVoiceRecorder(),
  'android' => AndroidVoiceRecorder(),
  'windows' => WindowsVoiceRecorder(),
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
VoicePlayer createDevicePlayer() => switch (Platform.operatingSystem) {
  'linux' => PipewireVoicePlayer(),
  'windows' => WindowsVoicePlayer(),
  _ => JustAudioVoicePlayer(),
};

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

/// Lecture d'un son déjà décodé ([DecodedVoice]) sur une sortie audio.
abstract interface class PcmOutput {
  /// Joue [audio] à partir de l'échantillon [startFrame] (par canal).
  Future<PcmPlayback> start(DecodedVoice audio, int startFrame);
}

/// Une lecture en cours sur une [PcmOutput].
abstract interface class PcmPlayback {
  /// Se termine quand le son est fini ou que la lecture est arrêtée.
  Future<void> get done;

  /// Arrête la lecture, sans attendre la fin du son.
  Future<void> stop();
}

/// Linux et Windows : Notium décode l'Ogg Opus avec la libopus, puis envoie
/// le son à la sortie audio de la plateforme ([output]). Pause et saut
/// arrêtent la sortie puis la relancent à la bonne position.
class DecodedVoicePlayer implements VoicePlayer {
  DecodedVoicePlayer({required this.output, required this.opusLibrary});

  final PcmOutput output;
  final String opusLibrary;
  final _controller = StreamController<VoicePlayback>.broadcast();
  final _clock = Stopwatch();
  String? _path;
  DecodedVoice? _audio;
  PcmPlayback? _playing;
  Timer? _tick;
  Duration _offset = Duration.zero;
  bool _disposed = false;

  Duration get _duration => _audio?.duration ?? Duration.zero;

  Duration get _position {
    final at = _offset + _clock.elapsed;
    return at > _duration ? _duration : at;
  }

  void _emit({bool completed = false}) {
    if (_controller.isClosed) return;
    _controller.add(
      VoicePlayback(
        playing: _playing != null,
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
    // Lecteur retiré de l'écran pendant le décodage : plus rien ne pourrait
    // arrêter ce son (bug du 24/12/2026).
    if (_disposed) return;
    final audio = _audio!;
    _offset = from < Duration.zero
        ? Duration.zero
        : (from > audio.duration ? audio.duration : from);
    final playing = _playing = await output.start(
      audio,
      _offset.inMicroseconds * 48000 ~/ 1000000,
    );
    if (_disposed) return playing.stop();
    _clock
      ..reset()
      ..start();
    _tick = Timer.periodic(const Duration(milliseconds: 200), (_) => _emit());
    unawaited(
      playing.done.then((_) {
        if (_playing != playing) return;
        // Fin naturelle : retour au début.
        _playing = null;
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

  /// Arrête la sortie sans signaler de fin de lecture.
  Future<void> _stop() async {
    _tick?.cancel();
    final playing = _playing;
    _playing = null;
    if (playing == null) return;
    _offset = _position;
    _clock
      ..stop()
      ..reset();
    await playing.stop();
  }

  @override
  Future<void> pause() async {
    await _stop();
    _emit();
  }

  @override
  Future<void> resume() async {
    if (_audio == null || _playing != null) return;
    await _startAt(_offset);
  }

  @override
  Future<void> seek(Duration position) async {
    if (_audio == null) return;
    if (_playing != null) {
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
    _disposed = true;
    await _stop();
    await _controller.close();
  }
}

/// Linux : son envoyé à `pw-play` (PipeWire, installé avec le bureau).
class PipewireVoicePlayer extends DecodedVoicePlayer {
  PipewireVoicePlayer({
    String command = 'pw-play',
    super.opusLibrary = 'libopus.so.0',
  }) : super(output: PipewirePcmOutput(command));
}

/// Windows : son envoyé à la sortie audio par défaut (API waveOut de
/// Windows) ; libopus livrée avec l'application.
class WindowsVoicePlayer extends DecodedVoicePlayer {
  WindowsVoicePlayer({super.opusLibrary = 'opus.dll'})
    : super(output: WaveOutPcmOutput());
}

/// Sortie par `pw-play` : un processus par lecture, qui reçoit le son brut
/// sur son entrée standard.
class PipewirePcmOutput implements PcmOutput {
  PipewirePcmOutput(this.command);

  final String command;

  @override
  Future<PcmPlayback> start(DecodedVoice audio, int startFrame) async {
    final process = await Process.start(command, [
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
    final start = startFrame * audio.channels;
    process.stdin.add(
      audio.pcm.buffer.asUint8List(
        audio.pcm.offsetInBytes + start * 2,
        (audio.pcm.length - start) * 2,
      ),
    );
    // Le processus arrêté pour une pause ferme le tube : erreur attendue.
    unawaited(process.stdin.close().then((_) {}, onError: (_) {}));
    return _ProcessPlayback(process);
  }
}

class _ProcessPlayback implements PcmPlayback {
  _ProcessPlayback(this._process);

  final Process _process;

  @override
  Future<void> get done => _process.exitCode;

  @override
  Future<void> stop() async {
    _process.kill();
    await _process.exitCode;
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
  static const deviceChannel = MethodChannel('org.notium.notium/device');

  final _recorder = rec.AudioRecorder();

  /// Dit à Android où en est l'enregistrement (bug du 25/12/2026 : le son se
  /// perdait dès que l'écran s'éteignait). Pendant l'enregistrement, l'écran
  /// reste allumé ; du début à la fin, un service garde le micro si l'écran
  /// est éteint à la main ou si une autre application s'ouvre. Un échec ici
  /// n'arrête pas l'enregistrement.
  Future<void> _announce(String state) async {
    final l10n = lookupAppLocalizations(
      resolveAppLocale(PlatformDispatcher.instance.locales),
    );
    try {
      await deviceChannel.invokeMethod<void>('voiceRecording', {
        'state': state,
        'text': state == 'paused' ? l10n.voicePaused : l10n.voiceRecording,
      });
    } on PlatformException {
      // L'enregistrement continue, sans cette protection.
    } on MissingPluginException {
      // Idem.
    }
  }

  @override
  String get extension => '.ogg';

  @override
  Future<bool> isAvailable() =>
      _recorder.isEncoderSupported(rec.AudioEncoder.opus);

  @override
  Future<bool> requestPermission() => _recorder.hasPermission();

  @override
  Future<void> start(File file) async {
    await _recorder.start(
      const rec.RecordConfig(
        encoder: rec.AudioEncoder.opus,
        bitRate: voiceBitrate,
        sampleRate: voiceSampleRate,
        numChannels: 1,
        // Par défaut, la bibliothèque se met en pause sans le dire quand une
        // autre application joue un son ou qu'un casque est débranché.
        audioInterruption: rec.AudioInterruptionMode.none,
        audioRouteChange: rec.AudioRouteChangeMode.follow,
      ),
      path: file.path,
    );
    await _announce('recording');
  }

  /// En pause, l'écran peut s'éteindre.
  @override
  Future<void> pause() async {
    await _recorder.pause();
    await _announce('paused');
  }

  @override
  Future<void> resume() async {
    await _recorder.resume();
    await _announce('recording');
  }

  @override
  Future<void> stop() async {
    try {
      await _recorder.stop();
    } finally {
      await _announce('stopped');
    }
    await _recorder.dispose();
  }

  @override
  Future<void> cancel() async {
    try {
      await _recorder.cancel();
    } finally {
      await _announce('stopped');
    }
    await _recorder.dispose();
  }
}

/// Enregistreur Ogg Opus écrit par Notium : une source de son brut (mono,
/// 48 kHz, 16 bits) est encodée par la libopus, trame par trame.
///
/// En pause, la capture continue mais les échantillons sont ignorés.
abstract class OggOpusVoiceRecorder implements VoiceRecorder {
  OggOpusVoiceRecorder({required this.opusLibrary});

  final String opusLibrary;

  @override
  String get extension => '.ogg';

  OpusEncoder? _encoder;
  OggOpusWriter? _writer;
  File? _file;
  bool _paused = false;
  final _pending = BytesBuilder();
  int _samples = 0;
  StreamSubscription<List<int>>? _reading;
  Future<void>? _readingDone;

  /// Démarre la capture : son brut, mono, 48 kHz, 16 bits petit-boutiste.
  Future<Stream<List<int>>> openCapture();

  /// Vérifie, juste après le démarrage, que la capture tourne ; lève une
  /// erreur sinon (l'enregistrement est alors annulé).
  Future<void> checkCapture() async {}

  /// Arrête la capture ; le flux de [openCapture] se termine.
  Future<void> closeCapture();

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
  Future<void> start(File file) async {
    _file = file;
    _samples = 0;
    _paused = false;
    _pending.clear();
    final encoder = _encoder = OpusEncoder(
      bitrate: voiceBitrate,
      library: opusLibrary,
    );
    _writer = OggOpusWriter(file.openWrite(), preSkip: encoder.preSkip);
    final stream = await openCapture();
    final done = Completer<void>();
    _readingDone = done.future;
    _reading = stream.listen(
      _onPcm,
      onDone: done.complete,
      onError: (Object _) {},
      cancelOnError: false,
    );
    try {
      await checkCapture();
    } catch (_) {
      await cancel();
      rethrow;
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
    final reading = _reading;
    _reading = null;
    if (reading == null) return;
    await closeCapture();
    // Les derniers échantillons arrivent avant la fin du flux ; une source
    // qui ne se fermerait pas ne bloque pas l'arrêt pour autant.
    await _readingDone!.timeout(const Duration(seconds: 2), onTimeout: () {});
    await reading.cancel();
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
    _writer = null;
    _encoder!.dispose();
    _encoder = null;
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

/// Linux : capture par PipeWire (`pw-record`, installé avec le bureau),
/// encodage par la libopus du système, conteneur Ogg écrit par Notium. Rien
/// n'est à installer en plus.
class LinuxVoiceRecorder extends OggOpusVoiceRecorder {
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
    super.opusLibrary = 'libopus.so.0',
  });

  final String command;
  final List<String> arguments;
  Process? _process;

  @override
  Future<bool> requestPermission() async => true;

  @override
  Future<Stream<List<int>>> openCapture() async {
    final process = _process = await Process.start(command, arguments);
    unawaited(process.stderr.drain<void>());
    return process.stdout;
  }

  @override
  Future<void> checkCapture() async {
    final process = _process!;
    final early = await process.exitCode
        .then<int?>((code) => code)
        .timeout(const Duration(milliseconds: 300), onTimeout: () => null);
    if (early != null) {
      throw ProcessException(command, arguments, 'exited with $early', early);
    }
  }

  @override
  Future<void> closeCapture() async {
    final process = _process;
    _process = null;
    if (process == null) return;
    process.kill();
    await process.exitCode;
  }
}

/// Bibliothèques Media Foundation dont le paquet `record` a besoin. Elles sont
/// absentes des éditions « N » de Windows sans le « Pack de fonctionnalités
/// multimédias ». `windows/CMakeLists.txt` les charge à la demande : appeler
/// `record` sans elles arrêterait l'application.
const windowsMediaLibraries = ['mf.dll', 'mfplat.dll', 'mfreadwrite.dll'];

/// Windows : capture du micro par le paquet `record` (son brut, sans
/// encodage), encodage par la libopus livrée avec l'application.
class WindowsVoiceRecorder extends OggOpusVoiceRecorder {
  WindowsVoiceRecorder({
    super.opusLibrary = 'opus.dll',
    this.mediaLibraries = windowsMediaLibraries,
  });

  final List<String> mediaLibraries;

  rec.AudioRecorder? _recorder;

  bool get _hasMediaLibraries {
    try {
      mediaLibraries.forEach(DynamicLibrary.open);
      return true;
    } on ArgumentError {
      return false;
    }
  }

  @override
  Future<bool> isAvailable() async {
    // Avant tout appel à `record`.
    if (!_hasMediaLibraries) return false;
    if (!await super.isAvailable()) return false;
    final recorder = rec.AudioRecorder();
    try {
      return await recorder.isEncoderSupported(rec.AudioEncoder.pcm16bits);
    } finally {
      await recorder.dispose();
    }
  }

  @override
  Future<bool> requestPermission() async {
    final recorder = rec.AudioRecorder();
    try {
      return await recorder.hasPermission();
    } finally {
      await recorder.dispose();
    }
  }

  @override
  Future<Stream<List<int>>> openCapture() async {
    final recorder = _recorder = rec.AudioRecorder();
    return recorder.startStream(
      const rec.RecordConfig(
        encoder: rec.AudioEncoder.pcm16bits,
        sampleRate: voiceSampleRate,
        numChannels: 1,
      ),
    );
  }

  @override
  Future<void> closeCapture() async {
    final recorder = _recorder;
    _recorder = null;
    if (recorder == null) return;
    await recorder.stop();
    await recorder.dispose();
  }
}
