import 'dart:ffi';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

/// Encodeur Opus de la libopus du système (Linux : `libopus.so.0`, installée
/// avec le bureau). Mono, 48 kHz, profil voix (VOIP), débit variable.
class OpusEncoder {
  OpusEncoder({int bitrate = 32000, String library = 'libopus.so.0'})
    : _lib = _OpusLib(DynamicLibrary.open(library)) {
    final error = calloc<Int32>();
    try {
      _encoder = _lib.create(sampleRate, 1, _applicationVoip, error);
      if (error.value != 0 || _encoder == nullptr) {
        throw StateError('opus_encoder_create: ${error.value}');
      }
    } finally {
      calloc.free(error);
    }
    _check(_lib.ctlInt(_encoder, _setBitrate, bitrate), 'bitrate');
    final lookahead = calloc<Int32>();
    try {
      _check(_lib.ctlPtr(_encoder, _getLookahead, lookahead), 'lookahead');
      preSkip = lookahead.value;
    } finally {
      calloc.free(lookahead);
    }
  }

  static const sampleRate = 48000;

  /// Trame de 20 ms.
  static const frameSamples = 960;

  static const _applicationVoip = 2048;
  static const _setBitrate = 4002;
  static const _getLookahead = 4027;

  final _OpusLib _lib;
  late final Pointer<Void> _encoder;

  /// Latence de l'encodeur, à écrire dans l'en-tête Ogg.
  late final int preSkip;

  final _pcm = calloc<Int16>(frameSamples);
  final _out = calloc<Uint8>(4000);

  /// Encode une trame de [frameSamples] échantillons.
  Uint8List encode(Int16List frame) {
    _pcm.asTypedList(frameSamples).setAll(0, frame);
    final n = _lib.encode(_encoder, _pcm, frameSamples, _out, 4000);
    if (n < 0) throw StateError('opus_encode: $n');
    return Uint8List.fromList(_out.asTypedList(n));
  }

  void dispose() {
    _lib.destroy(_encoder);
    calloc
      ..free(_pcm)
      ..free(_out);
  }

  void _check(int code, String what) {
    if (code != 0) throw StateError('opus_encoder_ctl $what: $code');
  }
}

class _OpusLib {
  _OpusLib(DynamicLibrary lib)
    : create = lib
          .lookupFunction<
            Pointer<Void> Function(Int32, Int32, Int32, Pointer<Int32>),
            Pointer<Void> Function(int, int, int, Pointer<Int32>)
          >('opus_encoder_create'),
      encode = lib
          .lookupFunction<
            Int32 Function(
              Pointer<Void>,
              Pointer<Int16>,
              Int32,
              Pointer<Uint8>,
              Int32,
            ),
            int Function(
              Pointer<Void>,
              Pointer<Int16>,
              int,
              Pointer<Uint8>,
              int,
            )
          >('opus_encode'),
      ctlInt = lib
          .lookupFunction<
            Int32 Function(Pointer<Void>, Int32, VarArgs<(Int32,)>),
            int Function(Pointer<Void>, int, int)
          >('opus_encoder_ctl'),
      ctlPtr = lib
          .lookupFunction<
            Int32 Function(Pointer<Void>, Int32, VarArgs<(Pointer<Int32>,)>),
            int Function(Pointer<Void>, int, Pointer<Int32>)
          >('opus_encoder_ctl'),
      destroy = lib
          .lookupFunction<
            Void Function(Pointer<Void>),
            void Function(Pointer<Void>)
          >('opus_encoder_destroy');

  final Pointer<Void> Function(int, int, int, Pointer<Int32>) create;
  final int Function(Pointer<Void>, Pointer<Int16>, int, Pointer<Uint8>, int)
  encode;
  final int Function(Pointer<Void>, int, int) ctlInt;
  final int Function(Pointer<Void>, int, Pointer<Int32>) ctlPtr;
  final void Function(Pointer<Void>) destroy;
}

/// Décodeur Opus de la libopus du système, à 48 kHz, pour la lecture sous
/// Linux.
class OpusDecoder {
  OpusDecoder({this.channels = 1, String library = 'libopus.so.0'}) {
    final lib = DynamicLibrary.open(library);
    _decode = lib
        .lookupFunction<
          Int32 Function(
            Pointer<Void>,
            Pointer<Uint8>,
            Int32,
            Pointer<Int16>,
            Int32,
            Int32,
          ),
          int Function(
            Pointer<Void>,
            Pointer<Uint8>,
            int,
            Pointer<Int16>,
            int,
            int,
          )
        >('opus_decode');
    _destroy = lib
        .lookupFunction<
          Void Function(Pointer<Void>),
          void Function(Pointer<Void>)
        >('opus_decoder_destroy');
    final create = lib
        .lookupFunction<
          Pointer<Void> Function(Int32, Int32, Pointer<Int32>),
          Pointer<Void> Function(int, int, Pointer<Int32>)
        >('opus_decoder_create');
    final error = calloc<Int32>();
    try {
      _decoder = create(OpusEncoder.sampleRate, channels, error);
      if (error.value != 0 || _decoder == nullptr) {
        throw StateError('opus_decoder_create: ${error.value}');
      }
    } finally {
      calloc.free(error);
    }
  }

  /// Plus longue trame Opus : 120 ms.
  static const _maxFrame = 5760;

  final int channels;
  late final int Function(
    Pointer<Void>,
    Pointer<Uint8>,
    int,
    Pointer<Int16>,
    int,
    int,
  )
  _decode;
  late final void Function(Pointer<Void>) _destroy;
  late final Pointer<Void> _decoder;
  late final _pcm = calloc<Int16>(_maxFrame * channels);
  Pointer<Uint8> _in = calloc<Uint8>(1500);
  int _inSize = 1500;

  /// Décode un paquet ; échantillons entrelacés, 16 bits.
  Int16List decode(Uint8List packet) {
    if (packet.length > _inSize) {
      calloc.free(_in);
      _inSize = packet.length;
      _in = calloc<Uint8>(_inSize);
    }
    _in.asTypedList(packet.length).setAll(0, packet);
    final n = _decode(_decoder, _in, packet.length, _pcm, _maxFrame, 0);
    if (n < 0) throw StateError('opus_decode: $n');
    return Int16List.fromList(_pcm.asTypedList(n * channels));
  }

  void dispose() {
    _destroy(_decoder);
    calloc
      ..free(_pcm)
      ..free(_in);
  }
}
