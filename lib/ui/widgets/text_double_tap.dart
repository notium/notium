import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

/// Reconnaît un double tap sur un champ de texte, sans rien retirer à ses
/// gestes : le premier tap place toujours le curseur, le second sélectionne
/// toujours le mot (B-03, B-07).
///
/// Sur Android seulement : sur PC, le double clic sur le texte ne fait que
/// sélectionner un mot (D-13).
class TextDoubleTap extends StatefulWidget {
  const TextDoubleTap({
    super.key,
    required this.onDoubleTap,
    required this.builder,
  });

  final VoidCallback onDoubleTap;

  /// Construit le champ, qui doit appeler `onTap` à **chaque** tap
  /// ([TextField.onTapAlwaysCalled]). Un tap reçu par un bouton placé dans le
  /// texte (lecteur d'un vocal) ne compte donc pas.
  final Widget Function(BuildContext context, VoidCallback onTap) builder;

  @override
  State<TextDoubleTap> createState() => _TextDoubleTapState();
}

class _TextDoubleTapState extends State<TextDoubleTap> {
  Offset _position = Offset.zero;

  /// Position du premier tap, tant que le second est attendu.
  Offset? _first;
  Timer? _timeout;

  void _onTap() {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    final first = _first;
    _timeout?.cancel();
    if (first != null && (_position - first).distance <= kDoubleTapSlop) {
      _first = null;
      widget.onDoubleTap();
      return;
    }
    _first = _position;
    _timeout = Timer(kDoubleTapTimeout, () => _first = null);
  }

  @override
  void dispose() {
    _timeout?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Listener(
    onPointerDown: (event) => _position = event.position,
    child: widget.builder(context, _onTap),
  );
}
