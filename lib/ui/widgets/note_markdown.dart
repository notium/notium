// flutter_markdown_plus s'appuie encore sur le Material du SDK
// (package:flutter/material.dart), distinct de package:material_ui : il lit
// son propre Theme. On lui en fournit un, sombre, aux couleurs de Notium.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as sdk;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// Rendu Markdown d'une note, en mode lecture (S03). Les formules
/// mathématiques sont hors périmètre (D-41) ; les images sont affichées par
/// [imageBuilder] (§8.3).
///
/// Avec [paper], le rendu est celui du PDF partagé : texte sombre sur fond
/// blanc, non sélectionnable (demande de Bertrand du 19/12/2026).
class NoteMarkdown extends StatelessWidget {
  const NoteMarkdown({
    super.key,
    required this.text,
    this.imageBuilder,
    this.paper = false,
  });

  final String text;
  final bool paper;

  /// Couleur du texte sur papier.
  static const paperText = Color(0xFF1A1A1A);

  /// Texte courant sur papier.
  static TextStyle get paperBody => _paperTheme.textTheme.bodyLarge!;

  /// Affiche une image de la note ; sans lui, les images ne sont pas
  /// chargées (pas d'accès réseau ni au disque par défaut).
  final Widget Function(Uri uri, String? alt)? imageBuilder;

  /// Thème du Material du SDK, équivalent du thème de l'application, avec
  /// les tailles de texte déjà appliquées (MarkdownStyleSheet les exige).
  static final sdk.ThemeData _theme = sdk.ThemeData.localize(
    _baseTheme,
    _baseTheme.typography.englishLike,
  );

  static final sdk.ThemeData _baseTheme = sdk.ThemeData(
    useMaterial3: true,
    brightness: Brightness.dark,
    fontFamily: NotiumFonts.text,
    colorScheme: const sdk.ColorScheme.dark(
      primary: NotiumColors.accent,
      surface: NotiumColors.surface,
      onSurface: Colors.white,
    ),
    textSelectionTheme: const sdk.TextSelectionThemeData(
      cursorColor: NotiumColors.cursor,
      selectionHandleColor: NotiumColors.cursor,
      selectionColor: NotiumColors.accent80,
    ),
  );

  /// Thème du papier : clair, mêmes polices et mêmes tailles qu'à l'écran.
  static final sdk.ThemeData _paperTheme = () {
    final theme = sdk.ThemeData.localize(
      _paperBaseTheme,
      _paperBaseTheme.typography.englishLike,
    );
    return theme.copyWith(
      textTheme: theme.textTheme.apply(
        bodyColor: paperText,
        displayColor: paperText,
      ),
    );
  }();

  static final sdk.ThemeData _paperBaseTheme = sdk.ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: NotiumFonts.text,
    colorScheme: const sdk.ColorScheme.light(
      primary: NotiumColors.accent,
      surface: Colors.white,
      onSurface: paperText,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = paper ? _paperTheme : _theme;
    final ink = paper ? paperText : Colors.white;
    final shade = paper ? const Color(0xFFEEEEEE) : NotiumColors.selection;
    final body = paper ? paperBody : Theme.of(context).textTheme.bodyLarge;
    final code = theme.textTheme.bodyMedium?.copyWith(
      fontFamily: NotiumFonts.code,
      backgroundColor: shade,
    );
    return sdk.Theme(
      data: theme,
      child: MarkdownBody(
        data: text,
        selectable: !paper,
        imageBuilder: (uri, title, alt) =>
            imageBuilder?.call(uri, alt) ?? Text(alt ?? ''),
        styleSheet: MarkdownStyleSheet.fromTheme(theme).copyWith(
          p: body,
          code: code,
          codeblockDecoration: BoxDecoration(
            color: shade,
            borderRadius: BorderRadius.circular(4),
          ),
          blockquoteDecoration: const BoxDecoration(
            border: Border(
              left: BorderSide(color: NotiumColors.accent, width: 3),
            ),
          ),
          a: TextStyle(color: ink, decoration: TextDecoration.underline),
        ),
      ),
    );
  }
}
