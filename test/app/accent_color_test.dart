// Couleur d'accent #D9A33A (demande de Bertrand du 21/12/2026), à la place de
// #007791. Le fond du logo de Notium dev passe à la même couleur : voir
// test/repo/android_dev_variant_test.dart.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/app/theme.dart';

/// Rapport de contraste WCAG entre [a] et [b].
double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  return (la > lb ? la + 0.05 : lb + 0.05) / (la > lb ? lb + 0.05 : la + 0.05);
}

void main() {
  group('demande du 21/12/2026 : couleur d\'accent #D9A33A', () {
    test('l\'accent et sa variante à 80 % d\'opacité', () {
      expect(NotiumColors.accent, const Color(0xFFD9A33A));
      expect(NotiumColors.accent80, const Color(0xCCD9A33A));
    });

    test('le thème porte l\'accent', () {
      final theme = buildNotiumTheme();
      expect(theme.colorScheme.primary, NotiumColors.accent);
      expect(theme.colorScheme.secondary, NotiumColors.accent);
      expect(theme.colorScheme.primaryContainer, NotiumColors.accent80);
      expect(
        theme.floatingActionButtonTheme.backgroundColor,
        NotiumColors.accent,
      );
      expect(theme.textSelectionTheme.selectionColor, NotiumColors.accent80);
    });

    test('ce qui est posé sur l\'accent reste lisible (4,5:1 au moins)', () {
      final theme = buildNotiumTheme();
      for (final color in [
        theme.colorScheme.onPrimary,
        theme.colorScheme.onSecondary,
        theme.floatingActionButtonTheme.foregroundColor!,
      ]) {
        expect(contrast(color, NotiumColors.accent), greaterThanOrEqualTo(4.5));
      }
      // Le blanc ne le serait pas.
      expect(contrast(Colors.white, NotiumColors.accent), lessThan(3));
    });

    test('l\'export PDF reprend le même accent', () {
      final pdf = File('lib/core/pdf/note_pdf.dart').readAsStringSync();
      final argb = NotiumColors.accent
          .toARGB32()
          .toRadixString(16)
          .toUpperCase();
      expect(pdf, contains('const _accent = PdfColor.fromInt(0x$argb);'));
    });

    test('plus aucune trace de l\'ancien accent #007791', () {
      for (final file in Directory('lib').listSync(recursive: true)) {
        if (file is! File || !file.path.endsWith('.dart')) continue;
        expect(
          file.readAsStringSync().toUpperCase(),
          isNot(matches(RegExp('0X[0-9A-F]{2}007791'))),
          reason: file.path,
        );
      }
    });
  });
}
