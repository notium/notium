// Compression des images à l'import (demandes de Bertrand du 21/12/2026) :
// photos JPEG en 2048 px, qualité 85, seulement au-delà de 2048 px ou de
// 1 Mo, orientation, date de prise de vue et métadonnées (GPS compris)
// gardées (D-48, CA-8.3-6 à CA-8.3-9) ; PNG et BMP réduits de même, sans
// perte et dans leur format (D-50, CA-8.3-10 à CA-8.3-13).
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:notium/core/notes/image_compression.dart';
import 'package:notium/core/notes/note_store.dart';

/// Segment JPEG : marqueur, longueur, [signature] puis [payload].
Uint8List segment(
  int marker,
  String signature, [
  List<int> payload = const [],
]) {
  final body = [...signature.codeUnits, ...payload];
  return Uint8List.fromList([
    0xFF,
    marker,
    (body.length + 2) >> 8,
    (body.length + 2) & 0xFF,
    ...body,
  ]);
}

/// Segments avant le premier balayage (marqueur compris), sans SOI.
List<Uint8List> headerOf(Uint8List jpeg) {
  final segments = <Uint8List>[];
  var pos = 2;
  while (jpeg[pos + 1] != 0xDA) {
    final end = pos + 2 + (jpeg[pos + 2] << 8 | jpeg[pos + 3]);
    segments.add(Uint8List.sublistView(jpeg, pos, end));
    pos = end;
  }
  return segments;
}

/// Octets des segments, pour les comparer.
List<List<int>> bytesOf(Iterable<Uint8List> segments) => [
  for (final s in segments) s.toList(),
];

bool isApp(Uint8List s) => s[1] >= 0xE0 && s[1] <= 0xEF || s[1] == 0xFE;

bool startsWith(Uint8List s, String signature) =>
    String.fromCharCodes(s.sublist(4, 4 + signature.length)) == signature;

/// Dimensions stockées (segment SOF), sans tenir compte de l'orientation.
(int, int) storedSize(Uint8List jpeg) {
  final sof = headerOf(jpeg).firstWhere((s) => s[1] == 0xC0 || s[1] == 0xC2);
  return (sof[7] << 8 | sof[8], sof[5] << 8 | sof[6]);
}

/// EXIF d'une photo de téléphone : orientation, date de prise de vue,
/// position GPS et dimensions.
img.ExifData photoExif(int width, int height, {int orientation = 6}) {
  final exif = img.ExifData();
  exif.imageIfd
    ..orientation = orientation
    ..['Make'] = 'Notium'
    ..['DateTime'] = '2026:12:21 10:15:00';
  exif.exifIfd
    ..[0x9003] = img.IfdValueAscii('2026:12:20 09:41:27')
    ..[0xA002] = img.IfdValueShort(width)
    ..[0xA003] = img.IfdValueShort(height);
  exif.gpsIfd
    ..[0x1] = img.IfdValueAscii('N')
    ..[0x2] = img.IfdValueRational.list([
      img.Rational(48, 1),
      img.Rational(51, 1),
      img.Rational(2412, 100),
    ])
    ..[0x3] = img.IfdValueAscii('E')
    ..[0x4] = img.IfdValueRational.list([
      img.Rational(2, 1),
      img.Rational(17, 1),
      img.Rational(4021, 100),
    ]);
  return exif;
}

/// Photo de [width] × [height] : moitié gauche rouge, moitié droite bleue,
/// avec du bruit pour qu'elle pèse lourd en qualité 100.
img.Image photo(int width, int height, {bool noise = true}) {
  final random = math.Random(42);
  final image = img.Image(width: width, height: height);
  for (final p in image) {
    final n = noise ? random.nextInt(60) : 0;
    if (p.x < width ~/ 2) {
      p.setRgb(195 + n, n, n);
    } else {
      p.setRgb(n, n, 195 + n);
    }
  }
  return image;
}

/// Fichier JPEG [image] avec, comme une photo de téléphone : EXIF, XMP,
/// profil ICC, commentaire, index MPF et segment Adobe.
Uint8List photoFile(
  img.Image image, {
  int quality = 100,
  int orientation = 6,
  bool withExtras = true,
}) {
  image.exif = photoExif(image.width, image.height, orientation: orientation);
  final encoded = img.encodeJpg(image, quality: quality);
  final header = headerOf(encoded);
  final extras = withExtras
      ? [
          segment(0xE1, 'http://ns.adobe.com/xap/1.0/\x00', [
            ...'<x:xmpmeta>photo</x:xmpmeta>'.codeUnits,
          ]),
          segment(0xE2, 'ICC_PROFILE\x00', [1, 1, ...List.filled(64, 7)]),
          segment(0xE2, 'MPF\x00', List.filled(16, 0)),
          segment(0xED, 'Photoshop 3.0\x00', List.filled(8, 3)),
          segment(0xEE, 'Adobe', [0, 100, 0, 0, 0, 0, 1]),
          segment(0xFE, '', 'Photo de vacances'.codeUnits),
        ]
      : <Uint8List>[];
  final apps = header.where(isApp).toList();
  final rest = header.where((s) => !isApp(s));
  final scanStart = 2 + header.fold<int>(0, (n, s) => n + s.length);
  return Uint8List.fromList([
    0xFF,
    0xD8,
    for (final s in [...apps, ...extras, ...rest]) ...s,
    ...encoded.sublist(scanStart),
  ]);
}

/// [image] réduite comme le fait la compression.
img.Image resized(img.Image image) {
  final landscape = image.width >= image.height;
  return img.copyResize(
    image,
    width: landscape ? ImageCompression.maxSide : null,
    height: landscape ? null : ImageCompression.maxSide,
    interpolation: img.Interpolation.average,
  );
}

int crc32(List<int> data) {
  var c = 0xFFFFFFFF;
  for (final b in data) {
    c ^= b;
    for (var k = 0; k < 8; k++) {
      c = c & 1 != 0 ? 0xEDB88320 ^ (c >> 1) : c >> 1;
    }
  }
  return c ^ 0xFFFFFFFF;
}

/// Bloc PNG [type] de contenu [data].
Uint8List pngChunk(String type, List<int> data) {
  final body = [...type.codeUnits, ...data];
  final out = ByteData(12 + data.length)..setUint32(0, data.length);
  out.buffer.asUint8List().setRange(4, 8 + data.length, body);
  out.setUint32(8 + data.length, crc32(body));
  return out.buffer.asUint8List();
}

String chunkType(Uint8List chunk) => String.fromCharCodes(chunk.sublist(4, 8));

bool crcOk(Uint8List chunk) =>
    ByteData.sublistView(chunk).getUint32(chunk.length - 4) ==
    crc32(chunk.sublist(4, chunk.length - 4));

/// Blocs d'un PNG.
List<Uint8List> pngChunksOf(Uint8List png) {
  final chunks = <Uint8List>[];
  var pos = 8;
  while (pos < png.length) {
    final end = pos + 12 + ByteData.sublistView(png).getUint32(pos);
    chunks.add(Uint8List.sublistView(png, pos, end));
    pos = end;
  }
  return chunks;
}

/// [png] avec les blocs [extra] juste après IHDR.
Uint8List pngWithChunks(Uint8List png, List<Uint8List> extra) {
  final chunks = pngChunksOf(png);
  return Uint8List.fromList([
    ...png.sublist(0, 8),
    ...chunks.first,
    for (final c in extra) ...c,
    for (final c in chunks.skip(1)) ...c,
  ]);
}

/// EXIF de photo, en-tête TIFF compris, comme dans le bloc eXIf d'un PNG :
/// orientation, date de prise de vue, GPS et dimensions de [image].
Uint8List exifTiff(img.Image image) {
  final jpeg = photoFile(img.Image(width: 8, height: 8), withExtras: false);
  final app1 = headerOf(jpeg)
      .firstWhere((s) => s[1] == 0xE1 && startsWith(s, 'Exif'));
  final tiff = app1.sublist(10);
  return withSize(tiff, image.width, image.height);
}

/// [tiff] avec PixelXDimension et PixelYDimension à [width] et [height].
Uint8List withSize(Uint8List tiff, int width, int height) {
  final exif = img.decodeJpgExif(jpegWithExif(tiff))!;
  exif.exifIfd
    ..[0xA002] = img.IfdValueShort(width)
    ..[0xA003] = img.IfdValueShort(height);
  final jpeg = img.encodeJpg(img.Image(width: 8, height: 8)..exif = exif);
  return headerOf(jpeg)
      .firstWhere((s) => s[1] == 0xE1 && startsWith(s, 'Exif'))
      .sublist(10);
}

/// Petit JPEG portant l'EXIF [tiff], pour le relire avec la bibliothèque.
Uint8List jpegWithExif(List<int> tiff) {
  final jpeg = img.encodeJpg(img.Image(width: 8, height: 8));
  final app1 = segment(0xE1, 'Exif\x00\x00', tiff);
  return Uint8List.fromList([
    ...jpeg.sublist(0, 2),
    ...app1,
    ...jpeg.sublist(2),
  ]);
}

void main() {
  group('ImageCompression, JPEG (demande de Bertrand du 21/12/2026)', () {
    late Uint8List big;
    late Uint8List compressed;

    setUpAll(() {
      big = photoFile(photo(2600, 1300));
      compressed = ImageCompression.compress(big)!;
    });

    test('réglages : 2048 px, qualité 85, au-delà de 1 Mo', () {
      expect(ImageCompression.maxSide, 2048);
      expect(ImageCompression.quality, 85);
      expect(ImageCompression.maxBytes, 1000000);
    });

    test('CA-8.3-6 : une photo de plus de 2048 px est ramenée à 2048 px sur son plus '
        'grand côté, proportions gardées, et pèse moins lourd', () {
      expect(storedSize(compressed), (2048, 1024));
      expect(compressed.length, lessThan(big.length));
      expect(img.decodeJpg(compressed), isNotNull);
    });

    test('CA-8.3-6 : elle est encodée en qualité 85', () {
      final reference = img.encodeJpg(photo(16, 16), quality: 85);
      final tables = headerOf(reference).where((s) => s[1] == 0xDB);
      expect(
        bytesOf(headerOf(compressed).where((s) => s[1] == 0xDB)),
        bytesOf(tables),
      );
    });

    test('CA-8.3-8 : orientation gardée : les pixels ne sont pas tournés et '
        'l\'étiquette EXIF reste la même', () {
      // Stockée en paysage, comme l'original…
      expect(storedSize(compressed), (2048, 1024));
      final exif = img.decodeJpgExif(compressed)!;
      expect(exif.imageIfd.orientation, 6);
      // … et affichée en portrait, la moitié gauche (rouge) en haut.
      final shown = img.decodeJpg(compressed)!;
      expect((shown.width, shown.height), (1024, 2048));
      final top = shown.getPixel(512, 200);
      final bottom = shown.getPixel(512, 1848);
      expect(top.r, greaterThan(150));
      expect(top.b, lessThan(100));
      expect(bottom.b, greaterThan(150));
      expect(bottom.r, lessThan(100));
    });

    test(
      'CA-8.3-8 : date de prise de vue, position GPS et autres EXIF gardées ; '
      'dimensions EXIF mises à jour',
      () {
        final exif = img.decodeJpgExif(compressed)!;
        expect(exif.exifIfd[0x9003].toString(), '2026:12:20 09:41:27');
        expect(exif.imageIfd['DateTime'].toString(), '2026:12:21 10:15:00');
        expect(exif.imageIfd['Make'].toString(), 'Notium');
        expect(exif.gpsIfd[0x1].toString(), 'N');
        expect(exif.gpsIfd[0x2]!.toRational(2).toDouble(), 24.12);
        expect(exif.gpsIfd[0x3].toString(), 'E');
        expect(exif.gpsIfd[0x4]!.toRational(1).toInt(), 17);
        expect(exif.exifIfd[0xA002]!.toInt(), 2048);
        expect(exif.exifIfd[0xA003]!.toInt(), 1024);
      },
    );

    test('CA-8.3-8 : XMP, ICC, IPTC et commentaire recopiés octet pour octet, dans '
        'l\'ordre ; seuls Adobe APP14 et l\'index MPF sont retirés', () {
      bool isExif(Uint8List s) => s[1] == 0xE1 && startsWith(s, 'Exif');
      final before = headerOf(big).where(isApp).where((s) => !isExif(s));
      final after = headerOf(compressed).where(isApp).toList();
      expect(
        bytesOf(after.where((s) => !isExif(s))),
        bytesOf(
          before.where((s) => !startsWith(s, 'MPF') && !startsWith(s, 'Adobe')),
        ),
      );
      // Un seul EXIF, à la même place, et pas de second JFIF ajouté par
      // l'encodeur.
      expect(after.where(isExif), hasLength(1));
      expect(after.where((s) => s[1] == 0xE0), hasLength(1));
      final exifBefore = headerOf(big).firstWhere(isExif);
      final exifAfter = after.firstWhere(isExif);
      expect(after.indexWhere(isExif), headerOf(big).indexWhere(isExif));
      expect(exifAfter.length, exifBefore.length);
      var differences = 0;
      for (var i = 0; i < exifBefore.length; i++) {
        if (exifBefore[i] != exifAfter[i]) differences++;
      }
      // Les seuls octets changés sont ceux des deux dimensions.
      expect(differences, inInclusiveRange(1, 4));
    });

    test('CA-8.3-6 : une photo en portrait est ramenée à 2048 px de haut', () {
      final portrait = ImageCompression.compress(
        photoFile(photo(1200, 2500), orientation: 1),
      )!;
      expect(storedSize(portrait), (983, 2048));
    });

    test('CA-8.3-6 : une photo de plus de 2048 px mais de moins de 1 Mo est réduite', () {
      final light = photoFile(photo(3000, 1000, noise: false), quality: 60);
      expect(light.length, lessThan(ImageCompression.maxBytes));
      expect(storedSize(ImageCompression.compress(light)!), (2048, 683));
    });

    test('CA-8.3-7 : une photo de 2048 px au plus mais de plus de 1 Mo est réencodée '
        'en qualité 85 sans changer de taille', () {
      final heavy = photoFile(photo(2000, 1000));
      expect(heavy.length, greaterThan(ImageCompression.maxBytes));
      final result = ImageCompression.compress(heavy)!;
      expect(storedSize(result), (2000, 1000));
      expect(result.length, lessThan(heavy.length));
      expect(img.decodeJpgExif(result)!.gpsIfd[0x1].toString(), 'N');
    });

    test('CA-8.3-7 : une photo de 2048 px au plus et de 1 Mo au plus est laissée telle '
        'quelle', () {
      final small = photoFile(photo(2048, 1536, noise: false), quality: 90);
      expect(small.length, lessThanOrEqualTo(ImageCompression.maxBytes));
      expect(ImageCompression.compress(small), isNull);
    });

    test('CA-8.3-13 : les formats sans réencodage sûr ne sont pas touchés, '
        'même grands (GIF, TIFF, WebP)', () {
      final gif = img.encodeGif(photo(2600, 1300));
      final tiff = img.encodeTiff(photo(2600, 1300));
      // En-tête WebP suivi de données : la bibliothèque ne sait pas
      // l'écrire, donc il ne doit jamais être réencodé.
      final webp = Uint8List.fromList([
        ...'RIFF'.codeUnits, 0, 0, 0, 0, ...'WEBPVP8 '.codeUnits, //
        ...List.filled(1200000, 0x42),
      ]);
      for (final bytes in [gif, tiff, webp]) {
        expect(bytes.length, greaterThan(ImageCompression.maxBytes));
        expect(ImageCompression.isSupported(bytes), isFalse);
        expect(ImageCompression.compress(bytes), isNull);
      }
    });

    test('CA-8.3-9 : un JPEG illisible est laissé tel quel, sans erreur', () {
      final broken = Uint8List.fromList([
        0xFF, 0xD8, 0xFF, 0xE1, 0x00, 0x04, 1, 2, //
        ...List.filled(1200000, 0x42),
      ]);
      expect(ImageCompression.compress(broken), isNull);
      final truncated = Uint8List.sublistView(big, 0, big.length ~/ 2);
      expect(() => ImageCompression.compress(truncated), returnsNormally);
    });

    test('CA-8.3-9 : un résultat plus lourd que l\'original est abandonné', () {
      // Plus de 1 Mo, mais déjà très compressé : réencodée en qualité 85,
      // elle ne serait pas plus légère.
      final dense = photoFile(
        photo(2000, 2000),
        quality: 50,
        withExtras: false,
      );
      final padded = Uint8List.fromList([
        ...dense.sublist(0, 2),
        // Commentaire de 60 Ko répété pour dépasser 1 Mo sans toucher à
        // l'image : il sera recopié, si bien que le résultat ne peut pas
        // être plus léger.
        for (var i = 0; i < 20; i++)
          ...segment(0xFE, '', List.filled(60000, 0x20)),
        ...dense.sublist(2),
      ]);
      if (padded.length <= ImageCompression.maxBytes) {
        fail('image de test trop légère : ${padded.length} octets');
      }
      expect(ImageCompression.compress(padded), isNull);
    });
  });

  group('ImageCompression, PNG et BMP sans perte (D-50, demande de Bertrand '
      'du 21/12/2026)', () {
    late Uint8List bigPng;
    late Uint8List compressedPng;

    setUpAll(() {
      bigPng = pngWithChunks(img.encodePng(photo(2600, 1300), level: 0), [
        pngChunk('eXIf', exifTiff(photo(2600, 1300))),
        pngChunk('iCCP', [...'ICC\x00\x00'.codeUnits, 1, 2, 3, 4]),
        pngChunk('pHYs', [0, 0, 0x0B, 0x13, 0, 0, 0x0B, 0x13, 1]),
        pngChunk('iTXt', [
          ...'XML:com.adobe.xmp\x00\x00\x00\x00\x00'.codeUnits,
          ...'<x:xmpmeta>photo</x:xmpmeta>'.codeUnits,
        ]),
        pngChunk('tEXt', 'Comment\x00Capture d\'écran'.codeUnits),
        pngChunk('tIME', [0x07, 0xEA, 12, 20, 9, 41, 27]),
      ]);
      compressedPng = ImageCompression.compress(bigPng)!;
    });

    test('CA-8.3-10 : un PNG de plus de 2048 px reste un PNG, ramené à '
        '2048 px', () {
      expect(ImageCompression.isPng(compressedPng), isTrue);
      final decoded = img.decodePng(compressedPng)!;
      expect((decoded.width, decoded.height), (2048, 1024));
      expect(compressedPng.length, lessThan(bigPng.length));
    });

    test('CA-8.3-10 : sans autre perte que la réduction : pixels identiques '
        'à l\'original réduit', () {
      expect(
        img.decodePng(compressedPng)!.getBytes(),
        resized(img.decodePng(bigPng)!).getBytes(),
      );
    });

    test('CA-8.3-11 : un PNG de 2048 px au plus et de plus de 1 Mo est '
        'réencodé sans aucune perte', () {
      final original = photo(2000, 1000);
      final heavy = img.encodePng(original, level: 0);
      expect(heavy.length, greaterThan(ImageCompression.maxBytes));
      final result = ImageCompression.compress(heavy)!;
      expect(result.length, lessThan(heavy.length));
      expect(img.decodePng(result)!.getBytes(), original.getBytes());
    });

    test('CA-8.3-12 : EXIF, ICC, densité, XMP, texte et date du PNG gardés ; '
        'dimensions EXIF mises à jour', () {
      final before = pngChunksOf(bigPng);
      final after = pngChunksOf(compressedPng);
      for (final type in ['iCCP', 'pHYs', 'iTXt', 'tEXt', 'tIME']) {
        expect(
          after.where((c) => chunkType(c) == type).map((c) => c.toList()),
          before.where((c) => chunkType(c) == type).map((c) => c.toList()),
          reason: type,
        );
      }
      final exif = after.singleWhere((c) => chunkType(c) == 'eXIf');
      expect(crcOk(exif), isTrue);
      // L'EXIF du PNG, relu comme celui d'un JPEG.
      final read = img.decodeJpgExif(
        jpegWithExif(exif.sublist(8, exif.length - 4)),
      )!;
      expect(read.imageIfd.orientation, 6);
      expect(read.exifIfd[0x9003].toString(), '2026:12:20 09:41:27');
      expect(read.gpsIfd[0x2]!.toRational(2).toDouble(), 24.12);
      expect(read.exifIfd[0xA002]!.toInt(), 2048);
      expect(read.exifIfd[0xA003]!.toInt(), 1024);
      for (final chunk in after) {
        expect(crcOk(chunk), isTrue, reason: chunkType(chunk));
      }
    });

    test('CA-8.3-12 : transparence et 16 bits par canal gardés', () {
      final rgba = img.Image(width: 2100, height: 300, numChannels: 4);
      for (final p in rgba) {
        p.setRgba(p.x % 256, 0, 0, p.y % 256);
      }
      final withAlpha = ImageCompression.compress(
        img.encodePng(rgba, level: 0),
      )!;
      final decoded = img.decodePng(withAlpha)!;
      expect(decoded.numChannels, 4);
      expect(decoded.getPixel(10, 200).a, isNot(255));

      final deep = img.Image(
        width: 2100,
        height: 300,
        format: img.Format.uint16,
      );
      for (final p in deep) {
        p.setRgb(p.x * 31, p.y * 200, 40000);
      }
      final result = ImageCompression.compress(img.encodePng(deep, level: 0))!;
      expect(pngChunksOf(result).first[8 + 8], 16, reason: 'profondeur');
    });

    test('CA-8.3-12 : un PNG à palette est réduit par moyenne, pas au plus '
        'proche voisin', () {
      final palette = img.Image(
        width: 4096,
        height: 64,
        numChannels: 3,
        withPalette: true,
      );
      palette.palette!
        ..setRgb(0, 0, 0, 0)
        ..setRgb(1, 255, 255, 255);
      for (final p in palette) {
        p.index = p.x % 2;
      }
      final bytes = img.encodePng(palette, level: 0);
      final result = ImageCompression.compress(bytes)!;
      // Rayures noires et blanches d'un pixel, moyennées deux à deux : gris.
      final gray = img.decodePng(result)!.getPixel(100, 10);
      expect(gray.r, inInclusiveRange(100, 155));
    });

    test('CA-8.3-11 : un petit PNG est laissé tel quel', () {
      final small = img.encodePng(photo(800, 600, noise: false));
      expect(ImageCompression.compress(small), isNull);
    });

    test('CA-8.3-13 : un PNG animé est laissé tel quel', () {
      final animated = pngWithChunks(bigPng, [
        pngChunk('acTL', [0, 0, 0, 1, 0, 0, 0, 0]),
      ]);
      expect(ImageCompression.compress(animated), isNull);
    });

    test('CA-8.3-13 : un PNG illisible est laissé tel quel, sans erreur', () {
      final truncated = Uint8List.sublistView(bigPng, 0, bigPng.length ~/ 2);
      expect(ImageCompression.compress(truncated), isNull);
    });

    test('CA-8.3-10 : un BMP de plus de 2048 px reste un BMP, ramené à '
        '2048 px sans autre perte, densité gardée', () {
      final original = photo(2600, 1300);
      final bmp = img.encodeBmp(original);
      // 72 ppp, soit 2835 pixels par mètre.
      ByteData.sublistView(bmp)
        ..setUint32(38, 2835, Endian.little)
        ..setUint32(42, 2835, Endian.little);
      final result = ImageCompression.compress(bmp)!;
      expect(ImageCompression.isBmp(result), isTrue);
      final decoded = img.decodeBmp(result)!;
      expect((decoded.width, decoded.height), (2048, 1024));
      expect(decoded.getBytes(), resized(img.decodeBmp(bmp)!).getBytes());
      final header = ByteData.sublistView(result);
      expect(header.getUint32(38, Endian.little), 2835);
      expect(header.getUint32(42, Endian.little), 2835);
    });

    test('CA-8.3-11 : un BMP de 2048 px au plus est laissé tel quel (il ne '
        'serait pas plus léger)', () {
      final bmp = img.encodeBmp(photo(1200, 1000));
      expect(bmp.length, greaterThan(ImageCompression.maxBytes));
      expect(ImageCompression.compress(bmp), isNull);
    });
  });

  group('NoteStore.addImage (demande de Bertrand du 21/12/2026)', () {
    late Directory temp;
    late NoteStore store;

    setUp(() {
      temp = Directory.systemTemp.createTempSync('notium_jpeg');
      store = NoteStore(Directory('${temp.path}/notes')..createSync());
    });
    tearDown(() => temp.deleteSync(recursive: true));

    test('CA-8.3-6 : une grande photo JPEG est compressée à l\'import, sous son nom '
        'd\'origine ; l\'original n\'est pas touché', () async {
      final bytes = photoFile(photo(2600, 1300));
      final source = File('${temp.path}/IMG_20261220.jpg')
        ..writeAsBytesSync(bytes);
      final path = await store.addImage(source, now: DateTime(2026, 12, 21));
      expect(path, '.notium_img/2026/12/21/IMG_20261220.jpg');
      final copied = File('${temp.path}/notes/$path').readAsBytesSync();
      expect(storedSize(copied), (2048, 1024));
      expect(copied.length, lessThan(bytes.length));
      expect(img.decodeJpgExif(copied)!.imageIfd.orientation, 6);
      expect(source.readAsBytesSync(), bytes);
    });

    test('CA-8.3-7 : une petite photo JPEG est copiée telle quelle', () async {
      final bytes = photoFile(photo(800, 600, noise: false), quality: 90);
      final source = File('${temp.path}/petite.jpg')..writeAsBytesSync(bytes);
      final path = await store.addImage(source, now: DateTime(2026, 12, 21));
      expect(File('${temp.path}/notes/$path').readAsBytesSync(), bytes);
    });
  });
}
