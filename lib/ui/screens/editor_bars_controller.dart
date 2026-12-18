import 'package:material_ui/material_ui.dart';

/// État des barres d'action de l'éditeur (S03, comportements B-01 à B-05).
///
/// Les barres sont masquées à l'ouverture et pendant la saisie. Il n'y a plus
/// d'option pour les garder visibles (option « mode zen » retirée à la
/// demande de Bertrand le 17/12/2026).
///
/// Logique pure, sans widget, pour être testée isolément.
class EditorBarsController extends ChangeNotifier {
  bool _barsVisible = false;

  /// Barres haute et basse visibles. Masquées à l'ouverture (B-01).
  bool get barsVisible => _barsVisible;

  /// Tap simple sur la zone de saisie : affiche les barres (B-02).
  void onTap() => _setVisible(true);

  /// Double tap hors du texte, ou raccourci clavier : alterne (B-03).
  void toggle() => _setVisible(!_barsVisible);

  /// Saisie de texte : masque les barres (B-04).
  void onTextInput() => _setVisible(false);

  void _setVisible(bool value) {
    if (_barsVisible == value) return;
    _barsVisible = value;
    notifyListeners();
  }
}
