import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

/// Prévient quand la fenêtre d'Android devient active, à l'ouverture et à
/// chaque retour dans l'application (bug du 31/12/2026).
///
/// Après un démarrage à froid, l'éditeur demande le clavier dès sa première
/// image, avant que la fenêtre soit active, et Android ignore cette demande.
/// Flutter n'annonce pas ce moment : l'état « resumed » arrive avant.
/// MainActivity le signale donc par ce canal. Les autres plateformes
/// n'envoient rien.
class WindowFocus extends ChangeNotifier {
  WindowFocus._() {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'focused') notifyListeners();
    });
  }

  static final instance = WindowFocus._();

  static const _channel = MethodChannel('org.notium.notium/window');
}
