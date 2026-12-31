// Menu ⋮ › Partager (demande de Bertrand du 19/12/2026) : le rendu de la
// note en PDF, partagé sous Android, exporté dans ~/notium sur PC.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:notium/app/note_sharing.dart';
import 'package:notium/ui/screens/checklist_editor_screen.dart';
import 'package:notium/ui/screens/editor_screen.dart';
import 'package:notium/ui/widgets/share_note.dart';

import 'helpers.dart';

class _Shared {
  _Shared(this.pdf, this.fileName, this.texts);
  final Uint8List pdf;
  final String fileName;
  final ShareTexts texts;

  String get text => latin1.decode(pdf);
}

class _FakeSharing implements NoteSharing {
  _FakeSharing({this.outcome, this.error});

  final ShareOutcome? outcome;
  final Object? error;
  final shared = <_Shared>[];
  final revealed = <File>[];

  @override
  Future<ShareOutcome> share(
    Uint8List pdf,
    String fileName,
    ShareTexts texts,
  ) async {
    shared.add(_Shared(pdf, fileName, texts));
    if (error case final error?) throw error;
    return outcome ?? const SharedNatively();
  }

  @override
  Future<void> reveal(File file) async => revealed.add(file);
}

/// Laisse le rendu hors écran (qui attend le moteur) aller à son terme.
Future<void> _settleShare(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 100 && !done(); i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  expect(done(), isTrue, reason: 'partage jamais terminé');
  await tester.pump();
}

Future<void> _tapShare(WidgetTester tester, String menu, String item) async {
  await tester.tap(find.byKey(Key(menu)));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(Key(item)));
  await tester.pump();
}

void main() {
  testWidgets('demande du 19/12/2026 : Partager crée le PDF de la note et le '
      'confie au partage natif', (tester) async {
    final sharing = _FakeSharing();
    await pumpScreen(
      tester,
      EditorScreen(
        path: 'courses.md',
        initialText: '---\ntags: [maison]\n---\n# Courses\n\n- pain\n- lait\n',
        sharing: () => sharing,
      ),
    );
    await showEditorBars(tester);
    await _tapShare(tester, 'editor-menu', 'editor-share');
    await _settleShare(tester, () => sharing.shared.isNotEmpty);

    final shared = sharing.shared.single;
    expect(shared.text, startsWith('%PDF-'));
    expect(shared.fileName, 'Courses.pdf');
    expect(shared.texts.chooserTitle, fr.shareChooserTitle);
    expect(find.text(fr.comingSoon), findsNothing);
    expect(find.text(fr.shareFailed), findsNothing);
  });

  testWidgets('demande du 19/12/2026 : sur PC, un message donne le chemin du '
      'PDF et ouvre le dossier', (tester) async {
    final file = File('/home/moi/notium/Courses.pdf');
    final sharing = _FakeSharing(outcome: ExportedToFolder(file));
    await pumpScreen(
      tester,
      EditorScreen(
        path: 'courses.md',
        initialText: 'Courses',
        sharing: () => sharing,
      ),
    );
    await showEditorBars(tester);
    await _tapShare(tester, 'editor-menu', 'editor-share');
    await _settleShare(tester, () => sharing.shared.isNotEmpty);
    await tester.pumpAndSettle();

    expect(find.text(fr.shareExported(file.path)), findsOneWidget);
    expect(sharing.shared.single.texts.openFolder, fr.shareOpenFolder);
    await tester.tap(find.text(fr.shareOpenFolder));
    await tester.pumpAndSettle();
    expect(sharing.revealed, [file]);
  });

  testWidgets('bug du 19/12/2026 : sur PC, le message d\'export disparaît '
      'après 5 secondes', (tester) async {
    final file = File('/home/moi/notium/Courses.pdf');
    final sharing = _FakeSharing(outcome: ExportedToFolder(file));
    await pumpScreen(
      tester,
      EditorScreen(
        path: 'courses.md',
        initialText: 'Courses',
        sharing: () => sharing,
      ),
    );
    await showEditorBars(tester);
    await _tapShare(tester, 'editor-menu', 'editor-share');
    await _settleShare(tester, () => sharing.shared.isNotEmpty);
    await tester.pumpAndSettle();
    expect(find.text(fr.shareExported(file.path)), findsOneWidget);
    await tester.pump(shareMessageDuration);
    await tester.pumpAndSettle();
    expect(find.text(fr.shareExported(file.path)), findsNothing);
  });

  testWidgets('un échec du partage est signalé', (tester) async {
    final sharing = _FakeSharing(error: Exception('refusé'));
    await pumpScreen(
      tester,
      EditorScreen(
        path: 'courses.md',
        initialText: 'Courses',
        sharing: () => sharing,
      ),
    );
    await showEditorBars(tester);
    await _tapShare(tester, 'editor-menu', 'editor-share');
    await _settleShare(tester, () => sharing.shared.isNotEmpty);
    await tester.pumpAndSettle();
    expect(find.text(fr.shareFailed), findsOneWidget);
  });

  testWidgets('demande du 19/12/2026 : une liste de tâches se partage aussi', (
    tester,
  ) async {
    final sharing = _FakeSharing();
    await pumpScreen(
      tester,
      ChecklistEditorScreen(
        path: 'liste.md',
        initialText:
            '---\ntitle: Valise\n---\n- [ ] chaussettes\n- [x] livre\n',
        sharing: () => sharing,
      ),
    );
    // Un double tap affiche les barres, masquées à l'ouverture.
    await doubleTapAt(
      tester,
      tester.getCenter(find.byKey(const Key('checklist-title'))),
    );
    await _tapShare(tester, 'checklist-menu', 'checklist-share');
    await _settleShare(tester, () => sharing.shared.isNotEmpty);
    expect(sharing.shared.single.text, startsWith('%PDF-'));
    expect(sharing.shared.single.fileName, 'Valise.pdf');
  });

  test('bug du 31/12/2026 : source d\'une image dont le nom a des espaces ou '
      'des parenthèses', () {
    expect(
      markdownImageSources(
        '![Image]({{notium_img}}/a b.png)\n![Image]({{notium_img}}/c (1).png)',
      ),
      ['{{notium_img}}/a b.png', '{{notium_img}}/c (1).png'],
    );
  });

  test('sources des images d\'une note', () {
    expect(
      markdownImageSources(
        'a ![Image]({{notium_img}}/a.png) b\n![x](<c d.jpg> "t")',
      ),
      ['{{notium_img}}/a.png', 'c d.jpg'],
    );
  });
}
