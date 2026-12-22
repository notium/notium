import 'dart:async';
import 'dart:ffi';

import 'package:ffi/ffi.dart';

import 'voice_device.dart';

/// Sortie audio de Windows par l'API waveOut (`winmm.dll`, fournie avec
/// Windows) : le son décodé est confié en un seul tampon au périphérique de
/// sortie par défaut. Notes vocales sous Windows, demandées par Bertrand le
/// 22/12/2026.
class WaveOutPcmOutput implements PcmOutput {
  WaveOutPcmOutput({this.pollInterval = const Duration(milliseconds: 50)});

  /// Intervalle de vérification de la fin du son.
  final Duration pollInterval;

  static _WinMm? _winmm;

  @override
  Future<PcmPlayback> start(DecodedVoice audio, int startFrame) async {
    final winmm = _winmm ??= _WinMm(DynamicLibrary.open('winmm.dll'));
    final start = startFrame * audio.channels;
    final count = audio.pcm.length - start;
    final bytes = (count < 0 ? 0 : count) * 2;

    final format = calloc<_WaveFormatEx>();
    format.ref
      ..wFormatTag = _waveFormatPcm
      ..nChannels = audio.channels
      ..nSamplesPerSec = 48000
      ..wBitsPerSample = 16
      ..nBlockAlign = audio.channels * 2
      ..nAvgBytesPerSec = 48000 * audio.channels * 2
      ..cbSize = 0;
    final handle = calloc<IntPtr>();
    try {
      _check(
        winmm.open(handle, _waveMapper, format, 0, 0, _callbackNull),
        'waveOutOpen',
      );
    } finally {
      calloc.free(format);
    }
    final device = handle.value;
    calloc.free(handle);

    // Au moins un octet : waveOut refuse un tampon vide.
    final data = calloc<Uint8>(bytes == 0 ? 2 : bytes);
    if (bytes > 0) {
      data
          .asTypedList(bytes)
          .setAll(
            0,
            audio.pcm.buffer.asUint8List(
              audio.pcm.offsetInBytes + start * 2,
              bytes,
            ),
          );
    }
    final header = calloc<_WaveHdr>();
    header.ref
      ..lpData = data
      ..dwBufferLength = bytes == 0 ? 2 : bytes
      ..dwFlags = 0
      ..dwLoops = 0;
    final playback = _WaveOutPlayback(winmm, device, header, data);
    try {
      _check(
        winmm.prepareHeader(device, header, sizeOf<_WaveHdr>()),
        'waveOutPrepareHeader',
      );
      playback._prepared = true;
      _check(winmm.write(device, header, sizeOf<_WaveHdr>()), 'waveOutWrite');
    } catch (_) {
      await playback.stop();
      rethrow;
    }
    playback._watch(pollInterval);
    return playback;
  }

  static void _check(int code, String what) {
    if (code != 0) throw StateError('$what: $code');
  }
}

class _WaveOutPlayback implements PcmPlayback {
  _WaveOutPlayback(this._winmm, this._device, this._header, this._data);

  final _WinMm _winmm;
  final int _device;
  final Pointer<_WaveHdr> _header;
  final Pointer<Uint8> _data;
  final _done = Completer<void>();
  bool _prepared = false;
  bool _closed = false;
  Timer? _timer;

  @override
  Future<void> get done => _done.future;

  void _watch(Duration interval) {
    _timer = Timer.periodic(interval, (_) {
      if (_header.ref.dwFlags & _whdrDone != 0) unawaited(stop());
    });
  }

  @override
  Future<void> stop() async {
    if (_closed) return _done.future;
    _closed = true;
    _timer?.cancel();
    // Arrête le son et rend le tampon (marqué « fini »), puis libère tout.
    _winmm.reset(_device);
    if (_prepared) {
      _winmm.unprepareHeader(_device, _header, sizeOf<_WaveHdr>());
    }
    _winmm.close(_device);
    calloc
      ..free(_data)
      ..free(_header);
    _done.complete();
  }
}

const _waveFormatPcm = 1;
const _waveMapper = 0xFFFFFFFF;
const _callbackNull = 0;
const _whdrDone = 0x00000001;

/// WAVEFORMATEX (mmeapi.h), structure compactée sur un octet.
@Packed(1)
final class _WaveFormatEx extends Struct {
  @Uint16()
  external int wFormatTag;
  @Uint16()
  external int nChannels;
  @Uint32()
  external int nSamplesPerSec;
  @Uint32()
  external int nAvgBytesPerSec;
  @Uint16()
  external int nBlockAlign;
  @Uint16()
  external int wBitsPerSample;
  @Uint16()
  external int cbSize;
}

/// WAVEHDR (mmeapi.h).
final class _WaveHdr extends Struct {
  external Pointer<Uint8> lpData;
  @Uint32()
  external int dwBufferLength;
  @Uint32()
  external int dwBytesRecorded;
  @IntPtr()
  external int dwUser;
  @Uint32()
  external int dwFlags;
  @Uint32()
  external int dwLoops;
  external Pointer<_WaveHdr> lpNext;
  @IntPtr()
  external int reserved;
}

class _WinMm {
  _WinMm(DynamicLibrary lib)
    : open = lib
          .lookupFunction<
            Uint32 Function(
              Pointer<IntPtr>,
              Uint32,
              Pointer<_WaveFormatEx>,
              IntPtr,
              IntPtr,
              Uint32,
            ),
            int Function(
              Pointer<IntPtr>,
              int,
              Pointer<_WaveFormatEx>,
              int,
              int,
              int,
            )
          >('waveOutOpen'),
      prepareHeader = lib
          .lookupFunction<
            Uint32 Function(IntPtr, Pointer<_WaveHdr>, Uint32),
            int Function(int, Pointer<_WaveHdr>, int)
          >('waveOutPrepareHeader'),
      unprepareHeader = lib
          .lookupFunction<
            Uint32 Function(IntPtr, Pointer<_WaveHdr>, Uint32),
            int Function(int, Pointer<_WaveHdr>, int)
          >('waveOutUnprepareHeader'),
      write = lib
          .lookupFunction<
            Uint32 Function(IntPtr, Pointer<_WaveHdr>, Uint32),
            int Function(int, Pointer<_WaveHdr>, int)
          >('waveOutWrite'),
      reset = lib.lookupFunction<Uint32 Function(IntPtr), int Function(int)>(
        'waveOutReset',
      ),
      close = lib.lookupFunction<Uint32 Function(IntPtr), int Function(int)>(
        'waveOutClose',
      );

  final int Function(
    Pointer<IntPtr>,
    int,
    Pointer<_WaveFormatEx>,
    int,
    int,
    int,
  )
  open;
  final int Function(int, Pointer<_WaveHdr>, int) prepareHeader;
  final int Function(int, Pointer<_WaveHdr>, int) unprepareHeader;
  final int Function(int, Pointer<_WaveHdr>, int) write;
  final int Function(int) reset;
  final int Function(int) close;
}
