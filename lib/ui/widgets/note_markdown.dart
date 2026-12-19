// flutter_markdown_plus s'appuie encore sur le Material du SDK
// (package:flutter/material.dart), distinct de package:material_ui : il lit
// son propre Theme. On lui en fournit un, sombre, aux couleurs de Notium.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as sdk;
import 'package:flutter_markdown_plus/flutter_markdown_plus.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme.dart';

/// Rendu Markdown d'une note de la corbeille (S16), en lecture seule. Les
/// formules mathématiques sont hors périmètre (D-41) ; les images sont
/// affichées par [imageBuilder] (§8.3).
class NoteMarkdown extends StatelessWidget {
  const NoteMarkdown({super.key, required this.text, this.imageBuilder});

  final String text;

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

  @override
  Widget build(BuildContext context) {
    final body = Theme.of(context).textTheme.bodyLarge;
    final code = _theme.textTheme.bodyMedium?.copyWith(
      fontFamily: NotiumFonts.code,
      backgroundColor: NotiumColors.selection,
    );
    return sdk.Theme(
      data: _theme,
      child: MarkdownBody(
        data: text,
        selectable: true,
        imageBuilder: (uri, title, alt) =>
            imageBuilder?.call(uri, alt) ?? Text(alt ?? ''),
        styleSheet: MarkdownStyleSheet.fromTheme(_theme).copyWith(
          p: body,
          code: code,
          codeblockDecoration: BoxDecoration(
            color: NotiumColors.selection,
            borderRadius: BorderRadius.circular(4),
          ),
          blockquoteDecoration: const BoxDecoration(
            border: Border(
              left: BorderSide(color: NotiumColors.accent, width: 3),
            ),
          ),
          a: const TextStyle(
            color: Colors.white,
            decoration: TextDecoration.underline,
          ),
        ),
      ),
    );
  }
}
