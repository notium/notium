// Aperçu des images sur les cartes de la liste des notes (S05), demandé par
// Bertrand le 18/12/2026 : proportionné, sans fichier de vignette.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/ui/screens/notes_list_screen.dart';

import 'helpers.dart';

/// Image PNG de 1 × 1 pixel.
final _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNk+M9QDwADhgGAWjR9awAAAABJRU5ErkJggg==',
);

void main() {
  late Directory root;

  setUp(() {
    root = Directory.systemTemp.createTempSync('notium_card_img');
    File('${root.path}/.notium_img/2026/12/photo.png')
      ..createSync(recursive: true)
      ..writeAsBytesSync(_png);
  });
  tearDown(() => root.deleteSync(recursive: true));

  testWidgets('une note avec image montre un aperçu proportionné', (
    tester,
  ) async {
    final notes = await pumpScreen(
      tester,
      const NotesListScreen(),
      notes: [
        ('i.md', 'Photo du jour\n![Image]({{notium_img}}/2026/12/photo.png)\n'),
        ('t.md', 'Sans image'),
        ('m.md', 'Image absente\n![Image]({{notium_img}}/2026/12/absente.png)'),
      ],
    );
    notes.imageRoot = root;
    notes.notifyListeners();
    await tester.pumpAndSettle();

    final image = tester.widget<Image>(
      find.byKey(const ValueKey('note-card-image-i.md')),
    );
    expect(image.fit, BoxFit.cover);
    // Décodée à la taille de la carte, en mémoire.
    final provider = image.image as ResizeImage;
    final cardWidth = tester
        .getSize(find.byKey(const ValueKey('note-card-i.md')))
        .width;
    expect(provider.width, lessThanOrEqualTo((cardWidth * 3).round()));
    expect(find.text('Photo du jour'), findsOneWidget);

    expect(find.byKey(const ValueKey('note-card-image-t.md')), findsNothing);
    // Une image introuvable n'affiche rien sur la carte.
    expect(find.byKey(const ValueKey('note-card-image-m.md')), findsNothing);
    expect(
      Directory('${root.path}/.notium_img/2026/12').listSync(),
      hasLength(1),
    );
  });
}
