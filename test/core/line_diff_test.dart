// Lignes surlignées de l'écran de conflit (S14, demandé par Bertrand le
// 18/12/2026).
import 'package:flutter_test/flutter_test.dart';
import 'package:notium/core/notes/line_diff.dart';

void main() {
  test('marque les lignes changées ou ajoutées, pas les lignes communes', () {
    const a = 'titre\nun\ndeux\ntrois\nfin';
    const b = 'titre\nun\n2\ntrois\nquatre\nfin';
    expect(changedLines(a, b), {2});
    expect(changedLines(b, a), {2, 4});
  });

  test('textes identiques ou vides', () {
    expect(changedLines('a\nb', 'a\nb'), isEmpty);
    expect(changedLines('', ''), isEmpty);
    expect(changedLines('a\nb', ''), {0, 1});
  });

  test('ligne déplacée : une seule des deux est marquée', () {
    expect(changedLines('a\nb\nc', 'b\nc\na'), {0});
  });

  test('très longue note : tout le milieu est marqué, sans calcul', () {
    final a = ['début', for (var i = 0; i < 3000; i++) 'a$i', 'fin'].join('\n');
    final b = ['début', for (var i = 0; i < 3000; i++) 'b$i', 'fin'].join('\n');
    final changed = changedLines(a, b, budget: 1000);
    expect(changed, hasLength(3000));
    expect(changed, isNot(contains(0)));
  });
}
