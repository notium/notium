import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../shortcuts.dart';

/// Recherche dans la barre du haut d'une liste : notes (S06), dossiers (S07)
/// et tags (S09). Même champ, même loupe, mêmes raccourcis et même bouton
/// retour partout (demande de Bertrand du 22/12/2026).
///
/// L'écran place son contenu dans [searchScope], [searchField] dans le titre
/// de sa barre et [searchButton] dans ses actions, et donne
/// [onSearchDrawerChanged] à son [Scaffold] s'il a un menu.
mixin ListSearch<T extends StatefulWidget> on State<T> {
  bool _searching = false;
  bool _drawerOpen = false;
  final _query = TextEditingController();
  final _searchFocus = FocusNode();

  /// Reçoit les raccourcis clavier quand aucun champ n'a le focus.
  final _shortcutsFocus = FocusNode(debugLabel: 'list-shortcuts');

  /// La recherche est ouverte, même si aucun terme n'est encore saisi.
  bool get searching => _searching;

  /// Terme cherché, sans espaces autour ; vide si la recherche est fermée.
  String get searchQuery => _query.text.trim();

  @override
  void dispose() {
    _query.dispose();
    _searchFocus.dispose();
    _shortcutsFocus.dispose();
    super.dispose();
  }

  /// Ctrl+F : ouvre la recherche, ou y remet le curseur.
  void openSearch() {
    if (!_searching) setState(() => _searching = true);
    // Le champ prend le curseur même si l'écran avait déjà le focus (son
    // autofocus ne joue alors pas).
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _searching) _searchFocus.requestFocus();
    });
  }

  /// Échap ou retour : vide le terme et ferme la recherche ; les raccourcis
  /// restent actifs.
  void closeSearch() {
    setState(() {
      _searching = false;
      _query.clear();
    });
    _shortcutsFocus.requestFocus();
  }

  /// Menu ouvert par-dessus la recherche : le bouton retour ferme le menu.
  void onSearchDrawerChanged(bool isOpen) =>
      setState(() => _drawerOpen = isOpen);

  /// Raccourcis et bouton retour de l'écran.
  ///
  /// Le retour annule la sélection, puis ferme la recherche, puis quitte
  /// l'écran.
  Widget searchScope({
    required bool selecting,
    required VoidCallback onCancelSelection,
    Map<ShortcutActivator, VoidCallback> shortcuts = const {},
    required Widget child,
  }) => CallbackShortcuts(
    bindings: {
      if (!selecting) searchShortcut: openSearch,
      if (_searching) closeSearchShortcut: closeSearch,
      ...shortcuts,
    },
    child: Focus(
      focusNode: _shortcutsFocus,
      autofocus: true,
      child: PopScope(
        canPop: !selecting && (!_searching || _drawerOpen),
        onPopInvokedWithResult: (didPop, _) {
          if (didPop) return;
          selecting ? onCancelSelection() : closeSearch();
        },
        child: child,
      ),
    ),
  );

  /// Champ de recherche, à la place du titre.
  Widget searchField({required Key key, required String hint}) => TextField(
    key: key,
    controller: _query,
    focusNode: _searchFocus,
    autofocus: true,
    onChanged: (_) => setState(() {}),
    decoration: InputDecoration.collapsed(hintText: hint),
  );

  /// Loupe qui ouvre la recherche, croix qui la ferme.
  Widget searchButton(BuildContext context) => IconButton(
    tooltip: AppLocalizations.of(context).search,
    icon: Icon(_searching ? Icons.close : Icons.search),
    onPressed: _searching ? closeSearch : openSearch,
  );
}
