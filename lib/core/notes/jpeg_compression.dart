import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Compression des photos JPEG à l'import (§8.3, D-48 ; demande de Bertrand
/// du 21/12/2026), pour réduire la place prise dans le dépôt.
///
/// Une image JPEG de plus de [maxSide] pixels de côté ou de plus de
/// [maxBytes] octets est réencodée en qualité [quality], son plus grand côté
/// ramené à [maxSide] pixels s'il le dépasse. Les autres images, et tous les
/// autres formats, sont copiés tels quels.
///
/// Les métadonnées sont gardées : les segments APPn (EXIF avec orientation,
/// date de prise de vue et position GPS, XMP, profil de couleur ICC, IPTC…)
/// et les commentaires du fichier d'origine sont recopiés octet pour octet
/// dans le nouveau fichier. Seules les dimensions en pixels de l'EXIF sont
/// mises à jour. Les pixels ne sont pas tournés : l'étiquette d'orientation
/// reste valable telle quelle.
///
/// Ne sont pas repris : les segments propres à l'ancien encodage (Adobe
/// APP14) et l'index MPF des images secondaires rangées après la fin de
/// l'image principale (carte de gain HDR, profondeur, vidéo des « photos
/// animées »), qui ne sont pas recopiées.
abstract final class JpegCompression {
  /// Plus grand côté, en pixels, des images compressées.
  static const maxSide = 2048;

  /// Taille (1 Mo) au-delà de laquelle une image JPEG est compressée, même
  /// si elle ne dépasse pas [maxSide].
  static const maxBytes = 1000000;

  /// Qualité JPEG des images compressées.
  static const quality = 85;

  /// Vrai si [bytes] commence comme un fichier JPEG.
  static bool isJpeg(Uint8List bytes) =>
      bytes.length > 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF;

  /// Octets à écrire à la place de [bytes], ou null s'il faut garder
  /// l'original : autre format que JPEG, image assez petite, fichier
  /// illisible, ou résultat qui ne serait pas plus léger.
  static Uint8List? compress(Uint8List bytes) {
    if (!isJpeg(bytes)) return null;
    try {
      return _compress(bytes);
    } catch (_) {
      // Une image que la compression ne sait pas lire est copiée telle
      // quelle : l'import ne doit jamais échouer pour autant.
      return null;
    }
  }

  static Uint8List? _compress(Uint8List bytes) {
    final source = _JpegFile.parse(bytes);
    final frame = source.frame;
    // Niveaux de gris et CMJN : laissés tels quels (rares, et leur profil
    // de couleur ne vaudrait plus pour une image réencodée en couleur).
    if (frame == null || frame.components != 3) return null;
    final longest = math.max(frame.width, frame.height);
    if (longest <= maxSide && bytes.length <= maxBytes) return null;

    // Décodage à l'échelle 1/2, 1/4 ou 1/8 quand l'image reste au moins
    // aussi grande que la cible : plus rapide, et bien moins de mémoire pour
    // les photos de 50 mégapixels et plus.
    var scale = 1;
    while (scale < 8 && (longest + 2 * scale - 1) ~/ (2 * scale) >= maxSide) {
      scale *= 2;
    }
    // Sans l'EXIF, le décodeur ne tourne pas les pixels selon l'orientation.
    var image = img.decodeJpg(source.withoutExif(), scale: scale);
    if (image == null) return null;
    image
      ..exif = img.ExifData()
      ..iccProfile = null;
    if (math.max(image.width, image.height) > maxSide) {
      final landscape = image.width >= image.height;
      image = img.copyResize(
        image,
        width: landscape ? maxSide : null,
        height: landscape ? null : maxSide,
        interpolation: img.Interpolation.average,
      );
    }
    final encoded = _JpegFile.parse(
      img.encodeJpg(image, quality: quality, chroma: img.JpegChroma.yuv420),
    );

    final out = BytesBuilder(copy: false)..add(const [0xFF, 0xD8]);
    for (final segment in source.metadata) {
      out.add(
        _isExif(segment)
            ? _withExifSize(segment, image.width, image.height)
            : segment,
      );
    }
    for (final segment in encoded.header) {
      if (!_isMetadataMarker(segment[1])) out.add(segment);
    }
    out.add(encoded.scan);
    final result = out.takeBytes();
    return result.length < bytes.length ? result : null;
  }

  /// APPn et commentaires.
  static bool _isMetadataMarker(int marker) =>
      (marker >= 0xE0 && marker <= 0xEF) || marker == 0xFE;

  static bool _hasSignature(Uint8List segment, int marker, String signature) {
    if (segment[1] != marker || segment.length < 4 + signature.length) {
      return false;
    }
    for (var i = 0; i < signature.length; i++) {
      if (segment[4 + i] != signature.codeUnitAt(i)) return false;
    }
    return true;
  }

  static bool _isExif(Uint8List segment) =>
      _hasSignature(segment, 0xE1, 'Exif\x00\x00');

  /// Segments du fichier d'origine à recopier : APPn et commentaires, sauf
  /// Adobe APP14 (paramètres de l'ancien encodage) et l'index MPF (images
  /// secondaires non recopiées).
  static bool _keep(Uint8List segment) =>
      _isMetadataMarker(segment[1]) &&
      !_hasSignature(segment, 0xEE, 'Adobe') &&
      !_hasSignature(segment, 0xE2, 'MPF\x00');

  /// Copie du segment EXIF [segment] où PixelXDimension et PixelYDimension
  /// valent [width] et [height]. Laisse le reste intact, et le segment
  /// entier si sa structure n'est pas celle attendue.
  static Uint8List _withExifSize(Uint8List segment, int width, int height) {
    final copy = Uint8List.fromList(segment);
    const tiff = 10; // FF E1, longueur, « Exif\0\0 ».
    if (copy.length < tiff + 8) return copy;
    final data = ByteData.sublistView(copy, tiff);
    final Endian endian;
    if (copy[tiff] == 0x49 && copy[tiff + 1] == 0x49) {
      endian = Endian.little;
    } else if (copy[tiff] == 0x4D && copy[tiff + 1] == 0x4D) {
      endian = Endian.big;
    } else {
      return copy;
    }

    // Rend la position de l'entrée [tag] dans le répertoire à [ifd], ou null.
    int? entry(int ifd, int tag) {
      if (ifd + 2 > data.lengthInBytes) return null;
      final count = data.getUint16(ifd, endian);
      for (var i = 0; i < count; i++) {
        final at = ifd + 2 + 12 * i;
        if (at + 12 > data.lengthInBytes) return null;
        if (data.getUint16(at, endian) == tag) return at;
      }
      return null;
    }

    final exifPointer = entry(data.getUint32(4, endian), 0x8769);
    if (exifPointer == null) return copy;
    final exifIfd = data.getUint32(exifPointer + 8, endian);
    for (final (tag, value) in [(0xA002, width), (0xA003, height)]) {
      final at = entry(exifIfd, tag);
      if (at == null || data.getUint32(at + 4, endian) != 1) continue;
      switch (data.getUint16(at + 2, endian)) {
        case 3: // SHORT
          data.setUint16(at + 8, value, endian);
        case 4: // LONG
          data.setUint32(at + 8, value, endian);
      }
    }
    return copy;
  }
}

/// Dimensions et nombre de composantes d'une image JPEG (segment SOF).
typedef _Frame = ({int width, int height, int components});

/// Fichier JPEG découpé en segments jusqu'au premier balayage (SOS).
class _JpegFile {
  _JpegFile._(this.header, this.scan);

  /// Segments avant le premier balayage, marqueur compris, sans SOI.
  final List<Uint8List> header;

  /// Du premier balayage à la fin du fichier.
  final Uint8List scan;

  static _JpegFile parse(Uint8List bytes) {
    if (bytes.length < 4 || bytes[0] != 0xFF || bytes[1] != 0xD8) {
      throw const FormatException('Pas un fichier JPEG');
    }
    final header = <Uint8List>[];
    var pos = 2;
    while (true) {
      if (pos + 1 >= bytes.length || bytes[pos] != 0xFF) {
        throw const FormatException('Segment JPEG attendu');
      }
      // Octets de remplissage 0xFF avant le marqueur.
      while (pos + 1 < bytes.length && bytes[pos + 1] == 0xFF) {
        pos++;
      }
      final start = pos;
      final marker = bytes[pos + 1];
      if (marker == 0xDA) {
        return _JpegFile._(header, Uint8List.sublistView(bytes, start));
      }
      if (marker == 0xD9) throw const FormatException('Image sans balayage');
      if (marker == 0x01 || (marker >= 0xD0 && marker <= 0xD7)) {
        pos += 2; // Marqueur sans longueur.
        continue;
      }
      if (pos + 3 >= bytes.length) {
        throw const FormatException('Segment JPEG tronqué');
      }
      final end = pos + 2 + (bytes[pos + 2] << 8 | bytes[pos + 3]);
      if (end > bytes.length) {
        throw const FormatException('Segment JPEG tronqué');
      }
      header.add(Uint8List.sublistView(bytes, start, end));
      pos = end;
    }
  }

  /// Dimensions lues dans le segment SOF, ou null s'il manque.
  _Frame? get frame {
    for (final s in header) {
      final m = s[1];
      final isSof =
          m >= 0xC0 && m <= 0xCF && m != 0xC4 && m != 0xC8 && m != 0xCC;
      if (isSof && s.length >= 10) {
        return (
          height: s[5] << 8 | s[6],
          width: s[7] << 8 | s[8],
          components: s[9],
        );
      }
    }
    return null;
  }

  /// Segments de métadonnées à recopier, dans leur ordre d'origine.
  Iterable<Uint8List> get metadata => header.where(JpegCompression._keep);

  /// Le fichier sans ses segments EXIF, pour que le décodeur ne tourne pas
  /// les pixels selon l'orientation.
  Uint8List withoutExif() {
    final out = BytesBuilder(copy: false)..add(const [0xFF, 0xD8]);
    for (final s in header) {
      if (!JpegCompression._isExif(s)) out.add(s);
    }
    out.add(scan);
    return out.takeBytes();
  }
}
