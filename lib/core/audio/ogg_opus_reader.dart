import 'dart:io';
import 'dart:typed_data';

/// Contenu d'un fichier Ogg Opus (RFC 7845) : paquets audio, avance de
/// l'encodeur et nombre d'échantillons à 48 kHz. Sert à la lecture sous
/// Linux et à afficher la durée avant la lecture.
class OggOpusStream {
  OggOpusStream._(this.channels, this.preSkip, this.packets, this.samples);

  final int channels;
  final int preSkip;

  /// Paquets audio, sans les en-têtes OpusHead et OpusTags.
  final List<Uint8List> packets;

  /// Échantillons utiles, avance retirée.
  final int samples;

  Duration get duration => Duration(microseconds: samples * 1000000 ~/ 48000);

  /// Lit [bytes] ; [FormatException] si ce n'est pas de l'Ogg Opus.
  factory OggOpusStream.parse(Uint8List bytes) {
    final packets = <Uint8List>[];
    final current = BytesBuilder(copy: false);
    var granule = 0;
    int? serial;
    var at = 0;
    while (at + 27 <= bytes.length) {
      if (bytes[at] != 0x4f ||
          bytes[at + 1] != 0x67 ||
          bytes[at + 2] != 0x67 ||
          bytes[at + 3] != 0x53) {
        throw const FormatException('page Ogg attendue');
      }
      final page = ByteData.sublistView(bytes, at);
      final pageSerial = page.getUint32(14, Endian.little);
      serial ??= pageSerial;
      final count = page.getUint8(26);
      var data = at + 27 + count;
      if (data > bytes.length) break;
      final pageGranule = page.getInt64(6, Endian.little);
      for (var i = 0; i < count; i++) {
        final size = page.getUint8(27 + i);
        if (data + size > bytes.length) break;
        if (pageSerial == serial) {
          current.add(Uint8List.sublistView(bytes, data, data + size));
          if (size < 255) packets.add(current.takeBytes());
        }
        data += size;
      }
      if (pageSerial == serial && pageGranule > 0) granule = pageGranule;
      at = data;
    }
    if (packets.length < 2 ||
        packets[0].length < 19 ||
        String.fromCharCodes(packets[0].sublist(0, 8)) != 'OpusHead') {
      throw const FormatException('en-tête OpusHead absent');
    }
    final head = ByteData.sublistView(packets[0]);
    final preSkip = head.getUint16(10, Endian.little);
    final samples = granule - preSkip;
    return OggOpusStream._(
      head.getUint8(9),
      preSkip,
      packets.sublist(2),
      samples < 0 ? 0 : samples,
    );
  }
}

/// Durée d'un fichier Ogg Opus ; null s'il n'est pas lisible ainsi.
Duration? oggOpusDuration(File file) {
  try {
    return OggOpusStream.parse(file.readAsBytesSync()).duration;
  } on Object {
    return null;
  }
}
