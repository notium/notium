// Modèle de liste de tâches (S04) et en-tête YAML des notes (§8.4).
import 'package:flutter_test/flutter_test.dart';
import 'package:notium/core/notes/checklist.dart';
import 'package:notium/core/notes/front_matter.dart';
import 'package:yaml/yaml.dart';

/// Liste lue telle que l'existant l'écrit, avec des lignes hors tâches.
const _existing = '''---
created: 2024-03-02T10:00:00+01:00
type: Checklist
title: "Courses : samedi"
tags: [maison]
---
Avant de partir :
- [ ] Pain
- [x] Lait
  - [X] Beurre doux
- [ ]
Une ligne de texte
- [ ]  deux espaces
- [ ]collé, pas une tâche
''';

void main() {
  group('Checklist', () {
    test('lit les tâches, leur état et leur texte', () {
      final list = ChecklistNote.parse(_existing).checklist;
      expect(
        [for (final t in list.tasks) (t.checked, t.text)],
        [
          (false, 'Pain'),
          (true, 'Lait'),
          (true, 'Beurre doux'),
          (false, ''),
          (false, ' deux espaces'),
        ],
      );
    });

    test('CA-S04-1 : lire puis écrire sans modifier ne change aucun octet', () {
      for (final text in [
        _existing,
        _existing.replaceAll('\n', '\r\n'),
        _existing.trimRight(), // sans saut de ligne final
        '---\ntype: Checklist\n---\n- [ ] seule',
      ]) {
        expect(ChecklistNote.parse(text).toString(), text);
      }
      for (final text in ['- [ ] seule', '', 'Pas de tâche\n', 'a\r\n\r\n']) {
        expect(Checklist.parse(text).toString(), text);
      }
    });

    test('CA-S04-2 : cocher ne modifie que sa ligne ; X reste majuscule', () {
      final note = ChecklistNote.parse(_existing);
      final tasks = note.checklist.tasks;
      tasks[0].checked = true;
      expect(
        note.toString(),
        _existing.replaceFirst('- [ ] Pain', '- [x] Pain'),
      );

      tasks[0].checked = false;
      tasks[2]
        ..checked = false
        ..checked = true
        ..text = 'Beurre salé';
      expect(
        note.toString(),
        _existing.replaceFirst('[X] Beurre doux', '[X] Beurre salé'),
      );
    });

    test('CA-S04-3 : l\'ancien format est lu et réécrit au nouveau', () {
      final list = Checklist.parse('Titre\n[ ] ancien\n  [x] fait\n');
      expect([for (final t in list.tasks) t.text], ['ancien', 'fait']);
      expect(list.tasks[1].checked, isTrue);
      expect(list.toString(), 'Titre\n- [ ] ancien\n  - [x] fait\n');
    });

    test('CA-S04-4 : une tâche insérée se place juste après la courante', () {
      final list = Checklist.parse('- [ ] a\nTexte\n- [ ] b');
      list.insertAfter(0).text = 'nouvelle';
      expect(list.toString(), '- [ ] a\n- [ ] nouvelle\nTexte\n- [ ] b');
      expect([for (final t in list.tasks) t.text], ['a', 'nouvelle', 'b']);
    });

    test(
      'CA-S04-5 : seules les tâches vides de fin de liste sont retirées',
      () {
        final list = Checklist.parse(
          '- [ ] a\n- [ ]\n- [ ] b\n- [ ]\n- [ ]   \nfin\n',
        );
        list.removeTrailingEmpty();
        expect(list.toString(), '- [ ] a\n- [ ]\n- [ ] b\nfin\n');
      },
    );

    test('une tâche vide mais cochée, en fin de liste, est gardée', () {
      final list = Checklist.parse('- [ ] a\n- [x]');
      list.removeTrailingEmpty();
      expect(list.toString(), '- [ ] a\n- [x]');
    });

    test('CA-S04-6 : réordonner ne touche pas les autres lignes', () {
      final list = Checklist.parse('Haut\n- [ ] a\nmilieu\n- [ ] b\n- [ ] c\n');
      list.move(0, 2);
      expect(list.toString(), 'Haut\nmilieu\n- [ ] b\n- [ ] c\n- [ ] a\n');
      list.move(2, 0);
      expect(list.toString(), 'Haut\nmilieu\n- [ ] a\n- [ ] b\n- [ ] c\n');
      list.move(2, 1);
      expect(list.toString(), 'Haut\nmilieu\n- [ ] a\n- [ ] c\n- [ ] b\n');
    });

    test('ajouter en fin de liste suit la dernière tâche, sans ligne vide', () {
      expect(
        (Checklist.parse('Bonjour.')..add()).toString(),
        'Bonjour.\n- [ ]',
      );
      expect(
        (Checklist.parse('- [ ] a\nfin\n')..add()).toString(),
        '- [ ] a\n- [ ]\nfin\n',
      );
      expect((Checklist.parse('')..add()).toString(), '- [ ]');
    });

    test('retirer une tâche retire sa ligne seulement', () {
      final list = Checklist.parse('- [ ] a\nTexte\n- [ ] b\n')..removeAt(0);
      expect(list.toString(), 'Texte\n- [ ] b\n');
    });

    test('un saut de ligne collé dans une tâche ne casse pas la ligne', () {
      final list = Checklist.parse('- [ ] a');
      list.tasks.single.text = 'deux\nlignes';
      expect(list.toString(), '- [ ] deux lignes');
    });
  });

  group('ChecklistNote', () {
    test('une liste neuve écrit son type et son titre dans l\'en-tête', () {
      final note = ChecklistNote.parse('')..title = 'Courses';
      note.checklist.add().text = 'Pain';
      final text = note.toString();
      expect(text, '---\ntype: Checklist\ntitle: Courses\n---\n- [ ] Pain');
      expect(isChecklistNote(text), isTrue);
    });

    test('changer le titre garde les autres lignes de l\'en-tête', () {
      final note = ChecklistNote.parse(_existing);
      expect(note.title, 'Courses : samedi');
      note.title = 'Marché';
      expect(
        note.toString(),
        _existing.replaceFirst('title: "Courses : samedi"', 'title: Marché'),
      );
      note.title = '  ';
      expect(
        note.toString(),
        _existing.replaceFirst('title: "Courses : samedi"\n', ''),
      );
    });

    test('un titre avec des caractères spéciaux se relit à l\'identique', () {
      for (final title in [
        'a: b',
        '#tag',
        '- tiret',
        'yes',
        '12',
        'guillemets "ici"',
        'C:\\dossier',
        ' espace',
      ]) {
        final note = ChecklistNote.parse('')..title = title;
        expect(ChecklistNote.parse(note.toString()).title, title.trim());
      }
    });

    test('vide sans titre ni tâche remplie', () {
      final note = ChecklistNote.parse('')..checklist.add();
      expect(note.isBlank, isTrue);
      note.checklist.tasks.single.text = 'x';
      expect(note.isBlank, isFalse);
      expect((ChecklistNote.parse('')..title = 'T').isBlank, isFalse);
    });

    test('une note est une liste d\'après la clé type ou editorType', () {
      expect(isChecklistNote('---\ntype: Checklist\n---\n'), isTrue);
      expect(isChecklistNote('---\neditorType: Checklist\n---\n'), isTrue);
      expect(isChecklistNote('---\ntype: Journal\n---\n'), isFalse);
      expect(isChecklistNote('- [ ] sans en-tête'), isFalse);
      expect(isChecklistNote('---\ntype: [cassé\n---\n'), isFalse);
    });

    test('une liste de l\'existant marquée editorType n\'est pas réécrite', () {
      const text = '---\neditorType: Checklist\n---\n- [ ] a\n';
      expect(ChecklistNote.parse(text).toString(), text);
    });
  });

  group('FrontMatter', () {
    test('sépare l\'en-tête du corps', () {
      final front = FrontMatter.split('---\na: 1\n---\ncorps');
      expect(front.header, '---\na: 1\n---\n');
      expect(front.body, 'corps');
      expect(front.values, {'a': 1});
    });

    test('sans ligne de fermeture, il n\'y a pas d\'en-tête', () {
      final front = FrontMatter.split('---\npas fermé\n');
      expect(front.header, isEmpty);
      expect(front.body, '---\npas fermé\n');
    });

    test('un en-tête seul, sans saut de ligne final, est reconnu', () {
      final front = FrontMatter.split('---\ntitle: T\n---');
      expect(front.values, {'title': 'T'});
      expect(front.body, isEmpty);
    });

    test('retirer la dernière clé d\'un en-tête créé ne laisse rien', () {
      expect(FrontMatter.split('corps').apply({'title': null}), 'corps');
    });

    test('les valeurs écrites se relisent avec le paquet yaml', () {
      for (final value in ['simple', 'a: b', 'null', 'true', '"x"', '[a]']) {
        expect(loadYaml('k: ${yamlScalar(value)}'), {'k': value});
      }
    });
  });
}
