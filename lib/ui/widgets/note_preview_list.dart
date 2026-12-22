import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../core/notes/note_preview.dart';
import 'live_markdown_controller.dart';

/// Liste à puces, numérotée ou de tâches dans l'aperçu d'une carte (S05),
/// demandée par Bertrand le 22/12/2026. En lecture seule : un tap ouvre la
/// note, il ne coche rien.
class NotePreviewList extends StatelessWidget {
  const NotePreviewList(this.items, {super.key});

  final List<PreviewItem> items;

  /// Une carte de 200 px montre une dizaine de lignes : la suite d'une longue
  /// liste n'est pas construite.
  static const maxItems = 20;

  /// Au-delà, le retrait n'augmente plus : la carte est étroite.
  static const _maxLevel = 3;

  @override
  Widget build(BuildContext context) {
    final style = DefaultTextStyle.of(context).style;
    final em = MediaQuery.textScalerOf(context).scale(style.fontSize ?? 14);
    final shown = items.take(maxItems).toList();
    // Place du plus long numéro, pour que les textes soient alignés.
    final digits = shown.fold(
      0,
      (most, item) => math.max(most, (item.number?.length ?? 0) - 1),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        // Une grande police ou un numéro démesuré laisse au moins la moitié
        // de la carte au texte.
        final step = math.min(1.2 * em, constraints.maxWidth / 12);
        final maxMarker = constraints.maxWidth / 4;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final item in shown)
              Padding(
                padding: EdgeInsets.only(
                  top: 1,
                  bottom: 1,
                  left: math.min(item.level, _maxLevel) * step,
                ),
                child: _item(item, style, em, digits, maxMarker),
              ),
          ],
        );
      },
    );
  }

  Widget _item(
    PreviewItem item,
    TextStyle style,
    double em,
    int digits,
    double maxMarker,
  ) {
    final done = item.done;
    final number = item.number;
    final Widget marker;
    final double width;
    if (done != null) {
      // Dans un texte, la case est centrée sur la première ligne et suit la
      // taille de police du système.
      marker = Text.rich(
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: TaskCheckbox(done: done, style: style),
        ),
      );
      width = 1.2 * em;
    } else if (number != null) {
      marker = Text(
        number,
        maxLines: 1,
        softWrap: false,
        overflow: TextOverflow.ellipsis,
      );
      width = (digits * 0.6 + 0.3) * em;
    } else {
      marker = const Text('•');
      width = 0.6 * em;
    }
    final row = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ConstrainedBox(
          constraints: BoxConstraints(
            minWidth: math.min(width, maxMarker),
            maxWidth: maxMarker,
          ),
          child: marker,
        ),
        SizedBox(width: math.min(0.4 * em, maxMarker / 4)),
        Expanded(
          child: Text(
            item.text,
            // Une tâche faite est barrée et grisée, comme en S04.
            style: done ?? false
                ? const TextStyle(
                    color: Colors.grey,
                    decoration: TextDecoration.lineThrough,
                  )
                : null,
          ),
        ),
      ],
    );
    return done == null ? row : Semantics(checked: done, child: row);
  }
}
