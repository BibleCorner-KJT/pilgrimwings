// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;
import 'dart:typed_data';

import 'chess.dart';

/// What the app thinks about: the board, whose turn it is, how well it plays
/// (0 easy, 1 medium, 2 hard) and a number for its small moods.
typedef ChessTask = (List<int> board, bool white, List<(int, int)> moves, int level, int seed);

/// The other player at the board. It looks some moves ahead and counts the
/// pieces and where they stand. Everything happens on the device.
class ChessMind {
  final Int8List b = Int8List(64);
  final Stopwatch _watch = Stopwatch();
  int _limit = 0;
  bool _late = false;

  static const _worth = [0, 100, 320, 330, 500, 900, 20000];

  // How good a square is for a white piece, from a8 to h1.
  static const _pawn = [
    0, 0, 0, 0, 0, 0, 0, 0, 50, 50, 50, 50, 50, 50, 50, 50, 10, 10, 20, 30, 30, 20, 10, 10, 5, 5, 10, 27, 27, 10, 5, 5, //
    0, 0, 0, 25, 25, 0, 0, 0, 5, -5, -10, 0, 0, -10, -5, 5, 5, 10, 10, -25, -25, 10, 10, 5, 0, 0, 0, 0, 0, 0, 0, 0,
  ];
  static const _knight = [
    -50, -40, -30, -30, -30, -30, -40, -50, -40, -20, 0, 0, 0, 0, -20, -40, -30, 0, 10, 15, 15, 10, 0, -30, -30, 5, 15, 20, 20, 15, 5, -30, //
    -30, 0, 15, 20, 20, 15, 0, -30, -30, 5, 10, 15, 15, 10, 5, -30, -40, -20, 0, 5, 5, 0, -20, -40, -50, -40, -20, -30, -30, -20, -40, -50,
  ];
  static const _king = [
    -30, -40, -40, -50, -50, -40, -40, -30, -30, -40, -40, -50, -50, -40, -40, -30, -30, -40, -40, -50, -50, -40, -40, -30, -30, -40, -40, -50, -50, -40, -40, -30, //
    -20, -30, -30, -40, -40, -30, -30, -20, -10, -20, -20, -20, -20, -20, -20, -10, 20, 20, 0, 0, 0, 0, 20, 20, 20, 30, 10, 0, 0, 10, 30, 20,
  ];
  static const _late2 = [
    -50, -40, -30, -20, -20, -30, -40, -50, -30, -20, -10, 0, 0, -10, -20, -30, -30, -10, 20, 30, 30, 20, -10, -30, -30, -10, 30, 40, 40, 30, -10, -30, //
    -30, -10, 30, 40, 40, 30, -10, -30, -30, -10, 20, 30, 30, 20, -10, -30, -30, -30, 0, 0, 0, 0, -30, -30, -50, -30, -30, -30, -30, -30, -30, -50,
  ];

  /// The position for white, in hundredths of a pawn.
  int count() {
    var s = 0, heavy = 0;
    for (var i = 0; i < 64; i++) {
      final p = b[i];
      if (p != 0 && p.abs() != 1 && p.abs() != 6) heavy += _worth[p.abs()];
    }
    final ending = heavy < 2600;
    for (var i = 0; i < 64; i++) {
      final p = b[i];
      if (p == 0) continue;
      final k = p.abs(), w = p > 0, at = w ? i : i ^ 56;
      final x = at % 8, y = at ~/ 8;
      final middle = 14 - ((x * 2 - 7).abs() + (y * 2 - 7).abs());
      final v = _worth[k] +
          switch (k) {
            1 => ending ? _pawn[at] + (6 - y) * 6 : _pawn[at],
            2 => _knight[at],
            3 => middle * 2,
            4 => y == 1 ? 18 : x == 3 || x == 4 ? 6 : 0,
            5 => middle,
            _ => ending ? _late2[at] : _king[at],
          };
      s += w ? v : -v;
    }
    return s;
  }

  static const _dirs = [(1, 0), (-1, 0), (0, 1), (0, -1), (1, 1), (1, -1), (-1, 1), (-1, -1)];
  static const _jumps = [(1, 2), (2, 1), (-1, 2), (-2, 1), (1, -2), (2, -1), (-1, -2), (-2, -1)];

  /// Moves as from * 64 + to; those that take the king count as well, which
  /// is how the look ahead sees that a king was left in check.
  List<int> moves(bool white, {bool takes = false}) {
    final out = <int>[], s = white ? 1 : -1;
    for (var f = 0; f < 64; f++) {
      final p = b[f] * s;
      if (p <= 0) continue;
      final x = f % 8, y = f ~/ 8;
      if (p == 1) {
        final t = f - 8 * s;
        if (t >= 0 && t < 64) {
          if (b[t] == 0 && (!takes || t < 8 || t > 55)) {
            out.add(f * 64 + t);
            final u = t - 8 * s;
            if (!takes && y == (white ? 6 : 1) && b[u] == 0) out.add(f * 64 + u);
          }
          if (x > 0 && b[t - 1] * s < 0) out.add(f * 64 + t - 1);
          if (x < 7 && b[t + 1] * s < 0) out.add(f * 64 + t + 1);
        }
        continue;
      }
      final far = p == 3 || p == 4 || p == 5;
      final l = p == 2 ? _jumps : _dirs;
      for (var d = p == 3 ? 4 : 0; d < (p == 4 ? 4 : 8); d++) {
        final (u, v) = l[d];
        var a = x + u, c = y + v;
        while (a >= 0 && c >= 0 && a < 8 && c < 8) {
          final t = c * 8 + a, q = b[t] * s;
          if (q > 0) break;
          if (q < 0 || !takes) out.add(f * 64 + t);
          if (q < 0 || !far) break;
          a += u;
          c += v;
        }
      }
    }
    return out;
  }

  int _rank(int m) {
    final hit = b[m & 63].abs();
    return hit == 0 ? 0 : _worth[hit] * 10 - _worth[b[m >> 6].abs()];
  }

  int _search(int depth, int alpha, int beta, bool white, int deep) {
    if ((_watch.elapsedMilliseconds > _limit)) {
      _late = true;
      return 0;
    }
    final calm = depth <= 0;
    if (calm) {
      final now = white ? count() : -count();
      if (now >= beta || deep <= 0) return now;
      if (now > alpha) alpha = now;
    }
    final l = moves(white, takes: calm)..sort((m, n) => _rank(n) - _rank(m));
    var any = false;
    for (final m in l) {
      final f = m >> 6, t = m & 63, p = b[f], q = b[t];
      if (q.abs() == 6) return 15000 + depth;
      b[t] = p.abs() == 1 && (t < 8 || t > 55) ? p * 5 : p;
      b[f] = 0;
      final v = -_search(depth - 1, -beta, -alpha, !white, calm ? deep - 1 : deep);
      b[f] = p;
      b[t] = q;
      if (_late) return 0;
      if (v > -14000) any = true;
      if (v > alpha) alpha = v;
      if (alpha >= beta) return alpha;
    }
    // No move keeps the king: checkmate, or nobody can move.
    if (!calm && !any && !_inCheck(white)) return 0;
    return alpha;
  }

  bool _inCheck(bool white) {
    final k = white ? 6 : -6;
    return moves(!white, takes: true).any((m) => b[m & 63] == k);
  }

  /// The move it chooses: from and to.
  static (int, int) choose(ChessTask t) {
    final (board, white, legal, level, seed) = t;
    final m = ChessMind(), r = math.Random(seed);
    m.b.setAll(0, board);
    // An easy player overlooks things now and then.
    if (level == 0 && r.nextInt(5) == 0) return legal[r.nextInt(legal.length)];
    m._limit = const [500, 1200, 2600][level];
    m._watch.start();
    var best = legal.first;
    final order = [...legal]..shuffle(r);
    order.sort((x, y) => m._rank(y.$1 * 64 + y.$2) - m._rank(x.$1 * 64 + x.$2));
    for (var depth = 1; depth <= const [1, 2, 5][level]; depth++) {
      var top = -1 << 30;
      (int, int)? now;
      for (final (f, to) in order) {
        final p = m.b[f], q = m.b[to];
        final castle = p.abs() == 6 && (f - to).abs() == 2;
        m.b[to] = p.abs() == 1 && (to < 8 || to > 55) ? p * 5 : p;
        m.b[f] = 0;
        // The rook of a castling king.
        final from = to > f ? to + 1 : to - 2, beside = to > f ? to - 1 : to + 1;
        if (castle) {
          m.b[beside] = m.b[from];
          m.b[from] = 0;
        }
        final noise = level == 2 ? r.nextInt(6) : r.nextInt(level == 1 ? 24 : 90);
        final v = -m._search(depth - 1, -(1 << 29), 1 << 29, !white, level == 0 ? 0 : 4) + noise + (castle ? 35 : 0);
        if (castle) {
          m.b[from] = m.b[beside];
          m.b[beside] = 0;
        }
        m.b[f] = p;
        m.b[to] = q;
        if (m._late) break;
        if (v > top) (top, now) = (v, (f, to));
      }
      if (m._late) break;
      best = now!;
      // The best so far is looked at first the next time.
      order
        ..remove(best)
        ..insert(0, best);
    }
    return best;
  }

  static ChessTask task(Chess g, int level, int seed) => ([...g.b], g.white, g.legal(), level, seed);
}
