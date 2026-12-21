import 'dart:math' as math;
import 'dart:typed_data';

import 'package:image/image.dart' as img;

/// Compression des images à l'import (§8.3), pour réduire la place prise
/// dans le dépôt.
///
/// Une image de plus de [maxSide] pixels de côté ou de plus de [maxBytes]
/// octets est réencodée dans son format, son plus grand côté ramené à
/// [maxSide] pixels s'il le dépasse, proportions gardées. Le résultat n'est
/// gardé que s'il est plus léger que l'original.
///
/// - **JPEG** (D-48 ; demande de Bertrand du 21/12/2026) : qualité
///   [quality]. Les segments APPn (EXIF avec orientation, date de prise de
///   vue et position GPS, XMP, profil ICC, IPTC…) et les commentaires de
///   l'original sont recopiés octet pour octet ; seules les dimensions en
///   pixels de l'EXIF sont mises à jour. Les pixels ne sont pas tournés :
///   l'étiquette d'orientation reste valable telle quelle. Ne sont pas
///   repris le segment Adobe APP14 (paramètres de l'ancien encodage) et
///   l'index MPF des images secondaires rangées après l'image principale
///   (carte de gain HDR, profondeur, vidéo des « photos animées »), qui ne
///   sont pas recopiées.
/// - **PNG** et **BMP** (D-50 ; demande de Bertrand du 21/12/2026) :
///   formats sans perte, réencodés sans perte ; seule la réduction à
///   [maxSide] pixels change l'image. Les blocs de métadonnées du PNG
///   (EXIF, XMP et autres textes, profil ICC, espace de couleur, densité,
///   date) sont recopiés, et la densité d'un BMP est gardée.
///
/// Les autres formats sont copiés tels quels : GIF (256 couleurs, la
/// réduction en perdrait), WebP (que la bibliothèque ne sait pas écrire),
/// TIFF et TGA (métadonnées non recopiables), HEIC et les autres.
abstract final class ImageCompression {
  /// Plus grand côté, en pixels, des images compressées.
  static const maxSide = 2048;

  /// Taille (1 Mo) au-delà de laquelle une image est compressée, même si
  /// elle ne dépasse pas [maxSide].
  static const maxBytes = 1000000;

  /// Qualité JPEG des images compressées.
  static const quality = 85;

  /// Vrai si [bytes] commence comme un fichier JPEG.
  static bool isJpeg(Uint8List bytes) =>
      bytes.length > 3 &&
      bytes[0] == 0xFF &&
      bytes[1] == 0xD8 &&
      bytes[2] == 0xFF;

  /// Vrai si [bytes] commence comme un fichier PNG.
  static bool isPng(Uint8List bytes) =>
      bytes.length > _pngSignature.length && _startsWith(bytes, _pngSignature);

  /// Vrai si [bytes] commence comme un fichier BMP.
  static bool isBmp(Uint8List bytes) =>
      bytes.length > 54 && bytes[0] == 0x42 && bytes[1] == 0x4D;

  /// Vrai si [bytes] est d'un format que [compress] sait réduire.
  static bool isSupported(Uint8List bytes) =>
      isJpeg(bytes) || isPng(bytes) || isBmp(bytes);

  /// Octets à écrire à la place de [bytes], ou null s'il faut garder
  /// l'original : format non pris en charge, image assez petite, fichier
  /// illisible, ou résultat qui ne serait pas plus léger.
  static Uint8List? compress(Uint8List bytes) {
    try {
      final Uint8List? result;
      if (isJpeg(bytes)) {
        result = _compressJpeg(bytes);
      } else if (isPng(bytes)) {
        result = _compressPng(bytes);
      } else if (isBmp(bytes)) {
        result = _compressBmp(bytes);
      } else {
        return null;
      }
      return result != null && result.length < bytes.length ? result : null;
    } catch (_) {
      // Une image que la compression ne sait pas lire est copiée telle
      // quelle : l'import ne doit jamais échouer pour autant.
      return null;
    }
  }

  /// Vrai si une image de [width] × [height] pixels et de [length] octets
  /// doit être compressée.
  static bool _needed(int width, int height, int length) =>
      math.max(width, height) > maxSide || length > maxBytes;

  /// [image] ramenée à [maxSide] pixels sur son plus grand côté, si elle les
  /// dépasse.
  static img.Image _fit(img.Image image) {
    // Sans EXIF, copyResize ne tourne pas les pixels selon l'orientation.
    image
      ..exif = img.ExifData()
      ..iccProfile = null
      ..textData = null;
    if (math.max(image.width, image.height) <= maxSide) return image;
    // Une image à palette se réduirait au plus proche voisin : elle passe
    // d'abord en couleurs directes, pour une réduction par moyenne.
    final source = image.hasPalette
        ? image.convert(numChannels: image.numChannels)
        : image;
    final landscape = source.width >= source.height;
    return img.copyResize(
      source,
      width: landscape ? maxSide : null,
      height: landscape ? null : maxSide,
      interpolation: img.Interpolation.average,
    );
  }

  // --- JPEG ---------------------------------------------------------------

  static Uint8List? _compressJpeg(Uint8List bytes) {
    final source = _JpegFile.parse(bytes);
    final frame = source.frame;
    // Niveaux de gris et CMJN : laissés tels quels (rares, et leur profil
    // de couleur ne vaudrait plus pour une image réencodée en couleur).
    if (frame == null || frame.components != 3) return null;
    if (!_needed(frame.width, frame.height, bytes.length)) return null;

    // Décodage à l'échelle 1/2, 1/4 ou 1/8 quand l'image reste au moins
    // aussi grande que la cible : plus rapide, et bien moins de mémoire pour
    // les photos de 50 mégapixels et plus.
    final longest = math.max(frame.width, frame.height);
    var scale = 1;
    while (scale < 8 && (longest + 2 * scale - 1) ~/ (2 * scale) >= maxSide) {
      scale *= 2;
    }
    // Sans l'EXIF, le décodeur ne tourne pas les pixels selon l'orientation.
    final decoded = img.decodeJpg(source.withoutExif(), scale: scale);
    if (decoded == null) return null;
    final image = _fit(decoded);
    final encoded = _JpegFile.parse(
      img.encodeJpg(image, quality: quality, chroma: img.JpegChroma.yuv420),
    );

    final out = BytesBuilder(copy: false)..add(const [0xFF, 0xD8]);
    for (final segment in source.metadata) {
      out.add(
        _JpegFile.isExif(segment)
            ? _withExifSize(segment, 10, image.width, image.height)
            : segment,
      );
    }
    for (final segment in encoded.header) {
      if (!_JpegFile.isMetadata(segment)) out.add(segment);
    }
    out.add(encoded.scan);
    return out.takeBytes();
  }

  // --- PNG ----------------------------------------------------------------

  static const _pngSignature = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A];

  /// Blocs de métadonnées recopiés de l'original. Les blocs liés à la
  /// palette ou à l'ancien codage des pixels (PLTE, tRNS, bKGD, sBIT, hIST,
  /// sPLT) sont ceux de l'encodeur.
  static const _pngMetadata = {
    'iCCP', 'sRGB', 'gAMA', 'cHRM', 'cICP', 'mDCV', 'cLLI', //
    'pHYs', 'eXIf', 'tEXt', 'zTXt', 'iTXt', 'tIME',
  };

  static Uint8List? _compressPng(Uint8List bytes) {
    final chunks = _pngChunks(bytes);
    final header = chunks.first;
    if (_pngType(header) != 'IHDR' || header.length < 8 + 13) return null;
    // Une image animée (APNG) perdrait son animation.
    if (chunks.any((c) => _pngType(c) == 'acTL')) return null;
    final width = _uint32(header, 8);
    final height = _uint32(header, 12);
    if (!_needed(width, height, bytes.length)) return null;

    final decoded = img.decodePng(bytes);
    if (decoded == null) return null;
    final image = _fit(decoded);
    final encoded = _pngChunks(
      img.encodePng(image, level: 9, filter: img.PngFilter.paeth),
    );

    final out = BytesBuilder(copy: false)
      ..add(_pngSignature)
      ..add(encoded.first); // IHDR
    for (final chunk in chunks) {
      if (!_pngMetadata.contains(_pngType(chunk))) continue;
      out.add(
        _pngType(chunk) == 'eXIf'
            ? _pngChunk(
                'eXIf',
                _withExifSize(
                  chunk,
                  8,
                  image.width,
                  image.height,
                ).sublist(8, chunk.length - 4),
              )
            : chunk,
      );
    }
    for (final chunk in encoded.skip(1)) {
      if (!_pngMetadata.contains(_pngType(chunk))) out.add(chunk);
    }
    return out.takeBytes();
  }

  /// Blocs d'un PNG, chacun entier (longueur, type, données, CRC).
  static List<Uint8List> _pngChunks(Uint8List bytes) {
    if (!_startsWith(bytes, _pngSignature)) {
      throw const FormatException('Pas un fichier PNG');
    }
    final chunks = <Uint8List>[];
    var pos = _pngSignature.length;
    while (pos + 12 <= bytes.length) {
      final end = pos + 12 + _uint32(bytes, pos);
      if (end > bytes.length) throw const FormatException('Bloc PNG tronqué');
      final chunk = Uint8List.sublistView(bytes, pos, end);
      chunks.add(chunk);
      pos = end;
      if (_pngType(chunk) == 'IEND') return chunks;
    }
    throw const FormatException('PNG sans fin');
  }

  static String _pngType(Uint8List chunk) =>
      String.fromCharCodes(chunk.sublist(4, 8));

  /// Bloc PNG [type] de contenu [data], avec sa longueur et son CRC.
  static Uint8List _pngChunk(String type, List<int> data) {
    final body = [...type.codeUnits, ...data];
    final out = ByteData(12 + data.length)..setUint32(0, data.length);
    final bytes = out.buffer.asUint8List()..setRange(4, 8 + data.length, body);
    out.setUint32(8 + data.length, _crc32(body));
    return bytes;
  }

  static final _crcTable = List<int>.generate(256, (n) {
    var c = n;
    for (var k = 0; k < 8; k++) {
      c = c & 1 != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
    }
    return c;
  });

  static int _crc32(List<int> data) {
    var c = 0xFFFFFFFF;
    for (final b in data) {
      c = _crcTable[(c ^ b) & 0xFF] ^ (c >> 8);
    }
    return c ^ 0xFFFFFFFF;
  }

  // --- BMP ----------------------------------------------------------------

  static Uint8List? _compressBmp(Uint8List bytes) {
    final info = ByteData.sublistView(bytes);
    // En-têtes de 40, 108 (V4) ou 124 (V5) octets. Les deux derniers ne sont
    // pris en charge qu'en sRGB ou dans l'espace de couleur du système :
    // un profil ou un calibrage serait perdu.
    final headerSize = info.getUint32(14, Endian.little);
    if (headerSize != 40 && headerSize != 108 && headerSize != 124) {
      return null;
    }
    if (headerSize >= 108) {
      final colorSpace = info.getUint32(70, Endian.little);
      const sRgb = 0x73524742, windows = 0x57696E20;
      if (colorSpace != sRgb && colorSpace != windows) return null;
    }
    final width = info.getInt32(18, Endian.little);
    final height = info.getInt32(22, Endian.little).abs();
    if (!_needed(width, height, bytes.length)) return null;

    final decoded = img.decodeBmp(bytes);
    if (decoded == null) return null;
    final encoded = img.encodeBmp(_fit(decoded));
    // Densité (pixels par mètre) de l'original.
    if (encoded.length > 46 &&
        ByteData.sublistView(encoded).getUint32(14, Endian.little) >= 40) {
      encoded.setRange(38, 46, bytes, 38);
    }
    return encoded;
  }

  // --- Commun -------------------------------------------------------------

  static bool _startsWith(Uint8List bytes, List<int> prefix) {
    if (bytes.length < prefix.length) return false;
    for (var i = 0; i < prefix.length; i++) {
      if (bytes[i] != prefix[i]) return false;
    }
    return true;
  }

  static int _uint32(Uint8List bytes, int at) =>
      ByteData.sublistView(bytes).getUint32(at);

  /// Copie de [block] où PixelXDimension et PixelYDimension de l'EXIF, qui
  /// commence à l'octet [tiff] (en-tête TIFF), valent [width] et [height].
  /// Laisse le reste intact, et le bloc entier si sa structure n'est pas
  /// celle attendue.
  static Uint8List _withExifSize(
    Uint8List block,
    int tiff,
    int width,
    int height,
  ) {
    final copy = Uint8List.fromList(block);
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

  /// APPn et commentaires.
  static bool isMetadata(Uint8List segment) =>
      (segment[1] >= 0xE0 && segment[1] <= 0xEF) || segment[1] == 0xFE;

  static bool _hasSignature(Uint8List segment, int marker, String signature) {
    if (segment[1] != marker || segment.length < 4 + signature.length) {
      return false;
    }
    for (var i = 0; i < signature.length; i++) {
      if (segment[4 + i] != signature.codeUnitAt(i)) return false;
    }
    return true;
  }

  static bool isExif(Uint8List segment) =>
      _hasSignature(segment, 0xE1, 'Exif\x00\x00');

  /// Segments du fichier d'origine à recopier : APPn et commentaires, sauf
  /// Adobe APP14 (paramètres de l'ancien encodage) et l'index MPF (images
  /// secondaires non recopiées).
  static bool _keep(Uint8List segment) =>
      isMetadata(segment) &&
      !_hasSignature(segment, 0xEE, 'Adobe') &&
      !_hasSignature(segment, 0xE2, 'MPF\x00');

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
  Iterable<Uint8List> get metadata => header.where(_keep);

  /// Le fichier sans ses segments EXIF, pour que le décodeur ne tourne pas
  /// les pixels selon l'orientation.
  Uint8List withoutExif() {
    final out = BytesBuilder(copy: false)..add(const [0xFF, 0xD8]);
    for (final s in header) {
      if (!isExif(s)) out.add(s);
    }
    out.add(scan);
    return out.takeBytes();
  }
}
