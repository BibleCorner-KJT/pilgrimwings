// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;

/// Sudoku: every row, every column and every box holds 1 to 9 once.
class Sudoku {
  /// What was given, and the whole answer.
  final List<int> given, answer;
  const Sudoku(this.given, this.answer);

  /// How many numbers stand at the beginning: easy, medium, hard.
  static const clues = [42, 34, 28];

  static bool fits(List<int> g, int at, int n) {
    final x = at % 9, y = at ~/ 9, bx = x ~/ 3 * 3, by = y ~/ 3 * 3;
    for (var i = 0; i < 9; i++) {
      if (g[y * 9 + i] == n || g[i * 9 + x] == n || g[(by + i ~/ 3) * 9 + bx + i % 3] == n) return false;
    }
    return true;
  }

  /// Fills the board; the fewest choices come first. Counts up to [most]
  /// answers and leaves the first one in [first].
  static int solve(List<int> g, {int most = 1, List<int>? first, math.Random? r}) {
    var at = -1;
    List<int>? best;
    for (var i = 0; i < 81; i++) {
      if (g[i] != 0) continue;
      final l = [for (var n = 1; n < 10; n++) if (fits(g, i, n)) n];
      if (l.isEmpty) return 0;
      if (best == null || l.length < best.length) (at, best) = (i, l);
      if (l.length == 1) break;
    }
    if (best == null) {
      first?.setAll(0, g);
      return 1;
    }
    if (r != null) best.shuffle(r);
    var found = 0;
    for (final n in best) {
      g[at] = n;
      found += solve(g, most: most - found, first: found == 0 ? first : null, r: r);
      if (found >= most) break;
    }
    g[at] = 0;
    return found;
  }

  /// A new one that has exactly one answer.
  static Sudoku make((int level, int seed) t) {
    final r = math.Random(t.$2), full = List.filled(81, 0);
    solve(List.filled(81, 0), first: full, r: r);
    final g = [...full], order = [for (var i = 0; i < 41; i++) i]..shuffle(r);
    var left = 81;
    // Two places opposite each other go together, as in the newspaper.
    for (final i in order) {
      if (left <= clues[t.$1]) break;
      final j = 80 - i, a = g[i], b = g[j];
      g[i] = g[j] = 0;
      if (solve([...g], most: 2) != 1) {
        g[i] = a;
        g[j] = b;
      } else {
        left -= i == j ? 1 : 2;
      }
    }
    return Sudoku(g, full);
  }
}
