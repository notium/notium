import 'package:material_ui/material_ui.dart';

/// Durée du fondu des barres (B-05).
const editorBarsFadeDuration = Duration(milliseconds: 500);

/// Barre qui apparaît et disparaît en fondu ; masquée, elle ne reçoit aucun
/// toucher (B-05).
class FadingBar extends StatelessWidget {
  const FadingBar({super.key, required this.visible, required this.child});

  final bool visible;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      ignoring: !visible,
      child: ExcludeFocus(
        excluding: !visible,
        child: AnimatedOpacity(
          opacity: visible ? 1 : 0,
          duration: editorBarsFadeDuration,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: child,
          ),
        ),
      ),
    );
  }
}
