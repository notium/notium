// Bug signalé le 18/12/2026 : l'éditeur et le mode lecture affichaient
// l'en-tête YAML des notes de notium-v1, et ses tags n'étaient pas lus.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as sdk show SelectableText;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/ui/screens/editor_screen.dart';
import 'package:notium/ui/screens/tags_screen.dart';

import 'helpers.dart';

const _header =
    '---\ncreated: 2020-10-12T08:15:00+02:00\n'
    'modified: 2020-10-13T09:00:00+02:00\ntags: [Courses, urgent]\n---\n';
const _body = '# Liste\n\nDu pain et du lait.';
const _note = _header + _body;

final _field = find.byKey(const Key('editor-text'));

String _fieldText(WidgetTester tester) =>
    tester.widget<TextField>(_field).controller!.text;

void main() {
  testWidgets('l\'éditeur n\'affiche pas l\'en-tête', (tester) async {
    await pumpScreen(
      tester,
      const EditorScreen(path: 'v1.md', initialText: _note),
      notes: [('v1.md', _note)],
    );
    expect(_fieldText(tester), _body);
    expect(
      find.byKey(const Key('editor-close')),
      findsOneWidget,
      reason: 'la note ouverte n\'est pas modifiée',
    );
  });

  testWidgets('le mode lecture n\'affiche pas l\'en-tête', (tester) async {
    await pumpScreen(tester, const EditorScreen(initialText: _note));
    await tapBelowEditorText(tester);
    await tester.tap(find.byKey(const Key('editor-toggle-mode')));
    await tester.pumpAndSettle();
    final shown = tester
        .widgetList<sdk.SelectableText>(find.byType(sdk.SelectableText))
        .map((t) => t.textSpan?.toPlainText() ?? t.data ?? '')
        .join('\n');
    expect(shown, contains('Du pain et du lait.'));
    expect(shown, isNot(contains('created')));
    expect(shown, isNot(contains('---')));
  });

  testWidgets('l\'enregistrement garde l\'en-tête octet pour octet', (
    tester,
  ) async {
    final notes = await pumpScreen(
      tester,
      const EditorScreen(path: 'v1.md', initialText: _note),
      notes: [('v1.md', _note)],
    );
    await tester.enterText(_field, '$_body\nEt des œufs.');
    await tester.pump();
    // Retour : enregistre la note (les barres sont masquées pendant la saisie).
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    final saved = notes.notes.firstWhere((n) => n.path == 'v1.md').text;
    expect(saved, '$_header$_body\nEt des œufs.');
  });

  testWidgets('les tags de l\'en-tête apparaissent dans la liste des tags', (
    tester,
  ) async {
    await pumpScreen(tester, const TagsScreen(), notes: [('v1.md', _note)]);
    expect(find.text('#courses'), findsOneWidget);
    expect(find.text('#urgent'), findsOneWidget);
  });
}
