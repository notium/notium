// Texte des boutons en gras, bouton flottant inchangé (demande de Bertrand du
// 21/12/2026).
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/app/theme.dart';

/// Style réellement appliqué au texte [label] à l'écran.
TextStyle renderedStyle(WidgetTester tester, String label) =>
    tester.renderObject<RenderParagraph>(find.text(label)).text.style!;

/// Un exemplaire de chaque bouton à libellé utilisé dans l'application.
Widget buttons({ThemeData? theme}) => MaterialApp(
  theme: theme,
  home: Scaffold(
    body: Column(
      children: [
        TextButton(onPressed: () {}, child: const Text('texte')),
        TextButton.icon(
          onPressed: () {},
          icon: const Icon(Icons.add),
          label: const Text('texte et icône'),
        ),
        FilledButton(onPressed: () {}, child: const Text('plein')),
        const FilledButton(onPressed: null, child: Text('désactivé')),
        OutlinedButton(onPressed: () {}, child: const Text('contour')),
        SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: true, label: Text('segment choisi')),
            ButtonSegment(value: false, label: Text('segment')),
          ],
          selected: const {true},
          onSelectionChanged: (_) {},
        ),
      ],
    ),
    floatingActionButton: FloatingActionButton.extended(
      onPressed: () {},
      label: const Text('flottant'),
    ),
  ),
);

void main() {
  group('demande du 21/12/2026 : texte des boutons en gras', () {
    const labels = [
      'texte',
      'texte et icône',
      'plein',
      'désactivé',
      'contour',
      'segment choisi',
      'segment',
    ];

    testWidgets('tous les boutons à libellé sont en gras', (tester) async {
      await tester.pumpWidget(buttons(theme: buildNotiumTheme()));
      for (final label in labels) {
        final style = renderedStyle(tester, label);
        expect(style.fontWeight, FontWeight.bold, reason: label);
        expect(style.fontFamily, NotiumFonts.text, reason: label);
      }
    });

    testWidgets('seule la graisse change : taille, interligne, couleur', (
      tester,
    ) async {
      final theme = buildNotiumTheme();
      await tester.pumpWidget(buttons(theme: theme));
      final context = tester.element(find.text('texte'));
      final base = Theme.of(context).textTheme.labelLarge!;
      for (final label in labels) {
        final style = renderedStyle(tester, label);
        expect(style.fontSize, base.fontSize, reason: label);
        expect(style.height, base.height, reason: label);
        expect(style.letterSpacing, base.letterSpacing, reason: label);
      }
      expect(renderedStyle(tester, 'texte').color, Colors.white);
      expect(renderedStyle(tester, 'contour').color, Colors.white);
      expect(renderedStyle(tester, 'plein').color, NotiumColors.onAccent);
    });

    testWidgets('le bouton flottant garde sa graisse', (tester) async {
      await tester.pumpWidget(buttons(theme: buildNotiumTheme()));
      expect(
        renderedStyle(tester, 'flottant').fontWeight,
        isNot(FontWeight.bold),
      );
      expect(
        buildNotiumTheme().floatingActionButtonTheme.extendedTextStyle,
        null,
      );
    });
  });
}
