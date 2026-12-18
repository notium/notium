/// Lignes de [text] absentes de [other], pour les surligner dans l'écran de
/// conflit (S14) : indices des lignes de [text] hors de la plus longue
/// sous-suite commune des deux textes.
///
/// Le début et la fin communs sont écartés d'abord ; au-delà de [budget]
/// cases de comparaison, toute la partie du milieu est marquée, pour rester
/// rapide sur une très longue note.
Set<int> changedLines(String text, String other, {int budget = 4000000}) {
  final a = text.split('\n'), b = other.split('\n');
  var start = 0;
  while (start < a.length && start < b.length && a[start] == b[start]) {
    start++;
  }
  var endA = a.length, endB = b.length;
  while (endA > start && endB > start && a[endA - 1] == b[endB - 1]) {
    endA--;
    endB--;
  }
  final n = endA - start, m = endB - start;
  if (n == 0) return {};
  final middle = {for (var i = start; i < endA; i++) i};
  if (m == 0 || n * m > budget) return middle;

  // lengths[i][j] : plus longue sous-suite commune de a[i..] et b[j..].
  final lengths = List.generate(n + 1, (_) => List.filled(m + 1, 0));
  for (var i = n - 1; i >= 0; i--) {
    for (var j = m - 1; j >= 0; j--) {
      lengths[i][j] = a[start + i] == b[start + j]
          ? lengths[i + 1][j + 1] + 1
          : (lengths[i + 1][j] >= lengths[i][j + 1]
                ? lengths[i + 1][j]
                : lengths[i][j + 1]);
    }
  }
  var i = 0, j = 0;
  while (i < n && j < m) {
    if (a[start + i] == b[start + j]) {
      middle.remove(start + i);
      i++;
      j++;
    } else if (lengths[i + 1][j] >= lengths[i][j + 1]) {
      i++;
    } else {
      j++;
    }
  }
  return middle;
}
