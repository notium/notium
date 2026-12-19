import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

// Raccourcis clavier demandés par Bertrand le 18/12/2026.

/// Liste des notes : ouvre la recherche.
const searchShortcut = SingleActivator(LogicalKeyboardKey.keyF, control: true);

/// Recherche ouverte : vide le terme et ferme la recherche.
const closeSearchShortcut = SingleActivator(LogicalKeyboardKey.escape);

/// Liste des notes : lance la synchronisation.
const syncShortcut = SingleActivator(LogicalKeyboardKey.f5);

/// Liste des notes : nouvelle note (Ctrl+N, à la place de Ctrl+Entrée
/// d'abord demandé, le 18/12/2026).
const newNoteShortcut = SingleActivator(LogicalKeyboardKey.keyN, control: true);

/// Liste des notes : nouvelle liste.
const newChecklistShortcut = SingleActivator(
  LogicalKeyboardKey.keyL,
  control: true,
);

/// Édition d'une note : ferme la note (en l'enregistrant). Ctrl+Échap est
/// pris par le système sous Windows (menu Démarrer) : Échap seul marche
/// partout.
const closeNoteShortcuts = [
  SingleActivator(LogicalKeyboardKey.escape, control: true),
  SingleActivator(LogicalKeyboardKey.escape),
];

/// Édition d'une note : indente les éléments de liste sélectionnés
/// (demande de Bertrand du 19/12/2026).
const indentListShortcut = SingleActivator(LogicalKeyboardKey.tab);

/// Édition d'une note : désindente les éléments de liste sélectionnés.
const outdentListShortcut = SingleActivator(
  LogicalKeyboardKey.tab,
  shift: true,
);

/// Ouvre ou ferme le menu latéral de l'écran quand on appuie puis relâche
/// Alt gauche seul (Alt Gr ne compte pas).
///
/// L'action a lieu au relâchement, et seulement si aucune autre touche n'a
/// été enfoncée entre-temps : Alt+Tab, Alt+F4 ou un raccourci Alt+lettre
/// n'ouvrent pas le menu. Un passage par une autre fenêtre annule aussi
/// l'appui.
///
/// À placer sous le [Scaffold] dont on veut ouvrir le menu ; rien ne se passe
/// si l'écran n'a pas de menu ou s'il est recouvert (autre écran, dialogue).
class AltOpensMenu extends StatefulWidget {
  const AltOpensMenu({super.key, required this.child});

  final Widget child;

  @override
  State<AltOpensMenu> createState() => _AltOpensMenuState();
}

class _AltOpensMenuState extends State<AltOpensMenu> {
  /// Alt gauche est enfoncé seul depuis son appui.
  bool _armed = false;
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_onKey);
    _lifecycle = AppLifecycleListener(onStateChange: (_) => _armed = false);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    _lifecycle.dispose();
    super.dispose();
  }

  bool _onKey(KeyEvent event) {
    final altLeft = event.physicalKey == PhysicalKeyboardKey.altLeft;
    if (event is KeyDownEvent) {
      _armed = altLeft;
    } else if (event is KeyUpEvent && altLeft) {
      if (_armed) _toggleMenu();
      _armed = false;
    } else if (event is KeyRepeatEvent && !altLeft) {
      _armed = false;
    }
    // L'événement continue son chemin : Alt sert aussi aux autres
    // raccourcis.
    return false;
  }

  void _toggleMenu() {
    if (!mounted) return;
    if (!(ModalRoute.of(context)?.isCurrent ?? true)) return;
    final scaffold = Scaffold.maybeOf(context);
    if (scaffold == null || !scaffold.hasDrawer) return;
    if (scaffold.isDrawerOpen) {
      scaffold.closeDrawer();
    } else {
      scaffold.openDrawer();
    }
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
