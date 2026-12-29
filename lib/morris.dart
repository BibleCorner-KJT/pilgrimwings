// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;

/// Nine Men's Morris: three squares, one in the other, with 24 points. Each
/// side has nine stones. Three in a line are a mill and take one stone away.
class Morris {
  /// Where the points lie on a board of 7 by 7.
  static const spots = [
    (0, 0), (3, 0), (6, 0), (1, 1), (3, 1), (5, 1), (2, 2), (3, 2), (4, 2), (0, 3), (1, 3), (2, 3), //
    (4, 3), (5, 3), (6, 3), (2, 4), (3, 4), (4, 4), (1, 5), (3, 5), (5, 5), (0, 6), (3, 6), (6, 6),
  ];
  static const mills = [
    [0, 1, 2], [3, 4, 5], [6, 7, 8], [9, 10, 11], [12, 13, 14], [15, 16, 17], [18, 19, 20], [21, 22, 23], //
    [0, 9, 21], [3, 10, 18], [6, 11, 15], [1, 4, 7], [16, 19, 22], [8, 12, 17], [5, 13, 20], [2, 14, 23],
  ];

  /// The neighbours of each point: those beside it in a mill.
  static final List<List<int>> next = [
    for (var i = 0; i < 24; i++)
      [
        for (final m in mills)
          for (final (k, p) in m.indexed)
            if (p == i) ...[if (k > 0) m[k - 1], if (k < 2) m[k + 1]]
      ]
  ];
  static final List<List<List<int>>> _through = [for (var i = 0; i < 24; i++) [for (final m in mills) if (m.contains(i)) m]];

  /// 1 is light, -1 is dark, 0 is empty.
  final List<int> b;

  /// Stones still in the hand of light and of dark.
  int light, dark;
  int turn;

  /// Whether the side at move just closed a mill and takes a stone now.
  bool takes;

  /// Moves since a stone was put down or taken.
  int quiet;
  final List<String> moves;
  final Map<String, int> _seen;

  Morris() : b = List.filled(24, 0), light = 9, dark = 9, turn = 1, takes = false, quiet = 0, moves = [], _seen = {};

  factory Morris.replay(Iterable<String> l) {
    final g = Morris();
    for (final m in l) {
      if (!g.play(m)) break;
    }
    return g;
  }

  int hand(int s) => s > 0 ? light : dark;
  int onBoard(int s) => b.where((x) => x == s).length;
  int all(int s) => hand(s) + onBoard(s);
  bool flies(int s) => hand(s) == 0 && onBoard(s) == 3;
  bool mill(int p) => b[p] != 0 && _through[p].any((m) => m.every((x) => b[x] == b[p]));

  /// The stones that may be taken: not from a mill, unless all are in one.
  List<int> takeable(int s) {
    final l = [for (var i = 0; i < 24; i++) if (b[i] == s) i], free = [for (final i in l) if (!mill(i)) i];
    return free.isEmpty ? l : free;
  }

  /// Everything the side at move can do: "x5" takes, "7" puts down, "3-4" moves.
  List<String> legal() {
    if (takes) return [for (final i in takeable(-turn)) 'x$i'];
    if (hand(turn) > 0) return [for (var i = 0; i < 24; i++) if (b[i] == 0) '$i'];
    final fly = flies(turn);
    return [
      for (var i = 0; i < 24; i++)
        if (b[i] == turn)
          for (final j in fly ? [for (var k = 0; k < 24; k++) k] : next[i])
            if (b[j] == 0) '$i-$j'
    ];
  }

  bool play(String m, {bool check = true}) {
    if (check && (winner != 0 || draw || !legal().contains(m))) return false;
    if (m.startsWith('x')) {
      b[int.parse(m.substring(1))] = 0;
      takes = false;
      quiet = 0;
      turn = -turn;
    } else {
      int to;
      if (m.contains('-')) {
        final p = m.split('-');
        final from = int.parse(p[0]);
        to = int.parse(p[1]);
        b[from] = 0;
        quiet++;
      } else {
        to = int.parse(m);
        turn > 0 ? light-- : dark--;
        quiet = 0;
      }
      b[to] = turn;
      if (mill(to) && onBoard(-turn) > 0) {
        takes = true;
      } else {
        turn = -turn;
      }
    }
    moves.add(m);
    if (!takes && hand(1) + hand(-1) == 0) _seen[_key] = (_seen[_key] ?? 0) + 1;
    return true;
  }

  String get _key => '${b.join()} $turn';

  /// Who won: a side with two stones, or one that cannot move, has lost.
  int get winner {
    if (takes) return 0;
    if (all(turn) < 3) return -turn;
    if (all(-turn) < 3) return turn;
    return hand(turn) == 0 && legal().isEmpty ? -turn : 0;
  }

  bool get draw => quiet >= 60 || (_seen[_key] ?? 0) >= 3;

  // ------------------------------------------------------------ the app

  Morris _copy() => Morris._of([...b], light, dark, turn, takes, quiet);
  Morris._of(this.b, this.light, this.dark, this.turn, this.takes, this.quiet) : moves = [], _seen = {};

  /// How good it is for the side [s].
  int _count(int s) {
    if (all(s) < 3 && !takes) return -9000;
    if (all(-s) < 3) return 9000;
    var v = (all(s) - all(-s)) * 100;
    // A mill just closed: the stone it takes is as good as gone.
    if (takes) v += turn == s ? 100 : -100;
    for (final m in mills) {
      final t = b[m[0]] + b[m[1]] + b[m[2]], n = m.where((x) => b[x] != 0).length;
      if (t.abs() == 3) v += t ~/ 3 * s * 26;
      if (t.abs() == 2 && n == 2) v += t ~/ 2 * s * 18;
    }
    if (hand(1) + hand(-1) == 0) {
      int free(int x) => [for (var i = 0; i < 24; i++) if (b[i] == x) ...next[i].where((j) => b[j] == 0)].length;
      v += (free(s) - free(-s)) * 5;
      if (!flies(-s) && free(-s) == 0) v += 8000;
    } else {
      for (var i = 0; i < 24; i++) {
        if (b[i] != 0) v += b[i] * s * next[i].length * 3;
      }
    }
    return v;
  }

  int _search(int depth, int alpha, int beta, int s, Stopwatch w, int limit) {
    if (depth == 0 || w.elapsedMilliseconds > limit) return _count(s) * (turn == s ? 1 : -1);
    if (winner != 0) return (winner == turn ? 9500 : -9500) + (winner == turn ? depth : -depth);
    final me = turn;
    for (final m in legal()) {
      final g = _copy()..play(m, check: false);
      // After a mill the same side goes on.
      final v = g.turn == me ? g._search(depth - 1, alpha, beta, s, w, limit) : -g._search(depth - 1, -beta, -alpha, s, w, limit);
      if (v > alpha) alpha = v;
      if (alpha >= beta) break;
    }
    return alpha;
  }

  /// The move the app chooses; level 0 is easy, 2 is hard.
  static String choose((List<String> moves, int level, int seed) t) {
    final (moves, level, seed) = t;
    final g = Morris.replay(moves), r = math.Random(seed), l = g.legal()..shuffle(r);
    if (l.length == 1) return l.first;
    if (level == 0 && r.nextInt(4) == 0) return l.first;
    final w = Stopwatch()..start(), limit = const [300, 900, 2200][level], me = g.turn;
    var best = l.first;
    for (var depth = 1; depth <= const [1, 3, 7][level]; depth++) {
      var top = -1 << 30;
      var now = l.first;
      for (final m in l) {
        final x = g._copy()..play(m, check: false);
        final v = (x.turn == me ? x._search(depth - 1, -1 << 29, 1 << 29, me, w, limit) : -x._search(depth - 1, -1 << 29, 1 << 29, me, w, limit)) + r.nextInt(level == 0 ? 40 : 6);
        if (v > top) (top, now) = (v, m);
      }
      if (depth > 1 && w.elapsedMilliseconds > limit) break;
      best = now;
      l
        ..remove(best)
        ..insert(0, best);
    }
    return best;
  }
}
