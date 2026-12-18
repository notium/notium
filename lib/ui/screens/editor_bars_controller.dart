import 'package:material_ui/material_ui.dart';

/// État des barres d'action de l'éditeur (S03, comportements B-01 à B-06).
///
/// Logique pure, sans widget, pour être testée isolément.
class EditorBarsController extends ChangeNotifier {
  EditorBarsController({bool zenMode = true})
    : _zenMode = zenMode,
      _barsVisible = !zenMode;

  bool _zenMode;
  bool _barsVisible;

  /// Mode zen : activé par défaut (B-01).
  bool get zenMode => _zenMode;

  /// Barres haute et basse visibles. Masquées à l'ouverture en mode zen.
  bool get barsVisible => _barsVisible;

  /// Tap simple sur la zone de saisie : affiche les barres (B-02).
  void onTap() => _setVisible(true);

  /// Double tap hors du texte, ou raccourci clavier : alterne (B-03).
  /// Sans mode zen, les barres restent visibles (B-06).
  void toggle() {
    if (_zenMode) _setVisible(!_barsVisible);
  }

  /// Saisie de texte : en mode zen, masque les barres (B-04).
  void onTextInput() {
    if (_zenMode) _setVisible(false);
  }

  /// Active ou désactive le mode zen (menu ⋮, B-06).
  void setZenMode(bool value) {
    if (_zenMode == value) return;
    _zenMode = value;
    if (!value) _barsVisible = true;
    notifyListeners();
  }

  void _setVisible(bool value) {
    if (_barsVisible == value) return;
    _barsVisible = value;
    notifyListeners();
  }
}
