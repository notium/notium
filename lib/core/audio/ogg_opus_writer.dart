import 'dart:io';
import 'dart:typed_data';

/// Écrit un fichier Ogg Opus (RFC 7845) à partir de paquets Opus déjà
/// encodés, mono, à 48 kHz. Sert sous Linux, où l'encodage passe par la
/// libopus du système (enregistrements vocaux, demande de Bertrand du
/// 18/12/2026).
class OggOpusWriter {
  OggOpusWriter(this._sink, {required this.preSkip, this.vendor = 'Notium'})
    : _serial = DateTime.now().microsecondsSinceEpoch & 0x7fffffff {
    _writePage(_opusHead(), granule: 0, bos: true);
    _writePage(_opusTags(), granule: 0);
  }

  final IOSink _sink;

  /// Échantillons à ignorer au début (latence de l'encodeur).
  final int preSkip;
  final String vendor;
  final int _serial;
  int _sequence = 0;

  /// Paquets en attente de la page en cours.
  final _packets = <Uint8List>[];
  int _segments = 0;

  /// Échantillons (à 48 kHz) des paquets écrits ou en attente.
  int _samples = 0;

  /// Ajoute un paquet qui couvre [samples] échantillons à 48 kHz.
  void add(Uint8List packet, int samples) {
    final lacing = packet.length ~/ 255 + 1;
    if (_segments + lacing > 255 || _packets.length >= 50) _flush();
    _packets.add(packet);
    _segments += lacing;
    _samples += samples;
  }

  /// Termine le flux. [validSamples] : échantillons réellement enregistrés,
  /// pour couper le silence de bourrage du dernier paquet.
  Future<void> close({int? validSamples}) async {
    final end = preSkip + (validSamples ?? _samples);
    _flush(eos: true, granuleOverride: end);
    await _sink.flush();
    await _sink.close();
  }

  void _flush({bool eos = false, int? granuleOverride}) {
    if (_packets.isEmpty && !eos) return;
    final body = BytesBuilder(copy: false);
    final lacing = <int>[];
    for (final packet in _packets) {
      var left = packet.length;
      while (left >= 255) {
        lacing.add(255);
        left -= 255;
      }
      lacing.add(left);
      body.add(packet);
    }
    _writePage(
      body.takeBytes(),
      lacing: lacing,
      granule: granuleOverride ?? preSkip + _samples,
      eos: eos,
    );
    _packets.clear();
    _segments = 0;
  }

  void _writePage(
    Uint8List data, {
    List<int>? lacing,
    required int granule,
    bool bos = false,
    bool eos = false,
  }) {
    lacing ??= [
      for (var i = 0; i < data.length ~/ 255; i++) 255,
      data.length % 255,
    ];
    final header = ByteData(27 + lacing.length);
    header
      ..setUint8(0, 0x4f) // OggS
      ..setUint8(1, 0x67)
      ..setUint8(2, 0x67)
      ..setUint8(3, 0x53)
      ..setUint8(4, 0)
      ..setUint8(5, (bos ? 2 : 0) | (eos ? 4 : 0))
      ..setInt64(6, granule, Endian.little)
      ..setUint32(14, _serial, Endian.little)
      ..setUint32(18, _sequence++, Endian.little)
      ..setUint32(22, 0, Endian.little)
      ..setUint8(26, lacing.length);
    for (var i = 0; i < lacing.length; i++) {
      header.setUint8(27 + i, lacing[i]);
    }
    final page = Uint8List(header.lengthInBytes + data.length)
      ..setAll(0, header.buffer.asUint8List())
      ..setAll(header.lengthInBytes, data);
    ByteData.sublistView(page).setUint32(22, oggCrc(page), Endian.little);
    _sink.add(page);
  }

  Uint8List _opusHead() {
    final head = ByteData(19);
    const magic = 'OpusHead';
    for (var i = 0; i < magic.length; i++) {
      head.setUint8(i, magic.codeUnitAt(i));
    }
    head
      ..setUint8(8, 1) // version
      ..setUint8(9, 1) // mono
      ..setUint16(10, preSkip, Endian.little)
      ..setUint32(12, 48000, Endian.little)
      ..setInt16(16, 0, Endian.little)
      ..setUint8(18, 0);
    return head.buffer.asUint8List();
  }

  Uint8List _opusTags() {
    final out = BytesBuilder();
    out.add('OpusTags'.codeUnits);
    final v = Uint8List.fromList(vendor.codeUnits);
    out
      ..add(_u32(v.length))
      ..add(v)
      ..add(_u32(0));
    return out.takeBytes();
  }

  static Uint8List _u32(int v) =>
      (ByteData(4)..setUint32(0, v, Endian.little)).buffer.asUint8List();
}

final _crcTable = List<int>.generate(256, (i) {
  var r = i << 24;
  for (var j = 0; j < 8; j++) {
    r = (r & 0x80000000) != 0 ? ((r << 1) ^ 0x04c11db7) : (r << 1);
  }
  return r & 0xffffffff;
});

/// CRC des pages Ogg (polynôme 0x04c11db7, sans réflexion).
int oggCrc(Uint8List data) {
  var crc = 0;
  for (final byte in data) {
    crc = ((crc << 8) ^ _crcTable[((crc >> 24) ^ byte) & 0xff]) & 0xffffffff;
  }
  return crc;
}
