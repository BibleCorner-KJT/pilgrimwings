// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

/// The rules of chess, for two people on one device. Squares run from 0 (a8)
/// to 63 (h1); white is positive, black negative: pawn 1, knight 2, bishop 3,
/// rook 4, queen 5, king 6.
class Chess {
  final List<int> b = [
    -4, -2, -3, -5, -6, -3, -2, -4,
    for (var i = 0; i < 8; i++) -1,
    for (var i = 0; i < 32; i++) 0,
    for (var i = 0; i < 8; i++) 1,
    4, 2, 3, 5, 6, 3, 2, 4,
  ];
  bool white = true;

  /// Castling still possible: 1 white short, 2 white long, 4 and 8 black.
  int rights = 15;

  /// The square behind a pawn that just moved two, or -1.
  int passed = -1;

  /// Half moves since a pawn moved or something was taken.
  int quiet = 0;
  final List<String> moves = [];
  final Map<String, int> _seen = {};
  final List<int> taken = [];

  Chess() {
    _seen[_key] = 1;
  }

  /// Plays [l] again from the start; stops at the first that is not allowed.
  factory Chess.replay(Iterable<String> l) {
    final c = Chess();
    for (final m in l) {
      if (!c.play(m)) break;
    }
    return c;
  }

  String get _key {
    // Two positions are the same only if the same moves are possible.
    final ep = passed >= 0 && legal().any((m) => m.$2 == passed && b[m.$1].abs() == 1) ? passed : -1;
    return '${b.join(',')} $white $rights $ep';
  }

  static const _knight = [(1, 2), (2, 1), (-1, 2), (-2, 1), (1, -2), (2, -1), (-1, -2), (-2, -1)];
  static const _straight = [(1, 0), (-1, 0), (0, 1), (0, -1)];
  static const _slant = [(1, 1), (1, -1), (-1, 1), (-1, -1)];

  bool attacked(int sq, bool byWhite) {
    final x = sq % 8, y = sq ~/ 8, s = byWhite ? 1 : -1;
    int at(int u, int v) => u < 0 || v < 0 || u > 7 || v > 7 ? 0 : b[v * 8 + u] * s;
    // White pawns move up the board, so they attack from below.
    if (at(x - 1, y + s) == 1 || at(x + 1, y + s) == 1) return true;
    for (final (u, v) in _knight) {
      if (at(x + u, y + v) == 2) return true;
    }
    for (final (dirs, long) in [(_straight, 4), (_slant, 3)]) {
      for (final (u, v) in dirs) {
        for (var k = 1; k < 8; k++) {
          final p = at(x + u * k, y + v * k);
          if (p == 0) continue;
          if (p == long || p == 5 || p == 6 && k == 1) return true;
          break;
        }
      }
    }
    return false;
  }

  bool get check => attacked(b.indexOf(white ? 6 : -6), !white);

  /// Every allowed move: from and to. A pawn that arrives becomes a queen
  /// unless the player says otherwise.
  List<(int, int)> legal() {
    final out = <(int, int)>[], s = white ? 1 : -1;
    for (var f = 0; f < 64; f++) {
      final p = b[f] * s;
      if (p <= 0) continue;
      final x = f % 8, y = f ~/ 8;
      void slide(List<(int, int)> dirs, [int far = 7]) {
        for (final (u, v) in dirs) {
          for (var k = 1; k <= far; k++) {
            final a = x + u * k, c = y + v * k;
            if (a < 0 || c < 0 || a > 7 || c > 7) break;
            final q = b[c * 8 + a] * s;
            if (q <= 0) out.add((f, c * 8 + a));
            if (q != 0) break;
          }
        }
      }

      switch (p) {
        case 1:
          final n = y - s;
          if (n < 0 || n > 7) break;
          if (b[n * 8 + x] == 0) {
            out.add((f, n * 8 + x));
            if (y == (white ? 6 : 1) && b[(n - s) * 8 + x] == 0) out.add((f, (n - s) * 8 + x));
          }
          for (final a in [x - 1, x + 1]) {
            if (a >= 0 && a < 8 && (b[n * 8 + a] * s < 0 || n * 8 + a == passed)) out.add((f, n * 8 + a));
          }
        case 2:
          slide(_knight, 1);
        case 3:
          slide(_slant);
        case 4:
          slide(_straight);
        case 5:
          slide([..._straight, ..._slant]);
        case 6:
          slide([..._straight, ..._slant], 1);
          if (attacked(f, !white)) break;
          if (rights & (white ? 1 : 4) != 0 && b[f + 1] == 0 && b[f + 2] == 0 && !attacked(f + 1, !white)) out.add((f, f + 2));
          if (rights & (white ? 2 : 8) != 0 && b[f - 1] == 0 && b[f - 2] == 0 && b[f - 3] == 0 && !attacked(f - 1, !white)) {
            out.add((f, f - 2));
          }
      }
    }
    return [
      for (final m in out)
        if (_safe(m)) m
    ];
  }

  bool _safe((int, int) m) {
    final (f, t) = m;
    final p = b[f], q = b[t];
    final ep = p.abs() == 1 && t == passed ? t + (white ? 8 : -8) : -1;
    final e = ep < 0 ? 0 : b[ep];
    b[t] = p;
    b[f] = 0;
    if (ep >= 0) b[ep] = 0;
    final ok = !attacked(b.indexOf(white ? 6 : -6), !white);
    b[f] = p;
    b[t] = q;
    if (ep >= 0) b[ep] = e;
    return ok;
  }

  static String name(int s) => '${'abcdefgh'[s % 8]}${8 - s ~/ 8}';
  static int square(String s) => 'abcdefgh'.indexOf(s[0]) + (8 - int.parse(s[1])) * 8;

  /// Whether a pawn arrives at the last row with this move.
  bool arrives(int f, int t) => b[f].abs() == 1 && (t < 8 || t > 55);

  /// Plays a move such as "e2e4" or "e7e8n". False if it is not allowed.
  bool play(String m) {
    if (!RegExp(r'^[a-h][1-8][a-h][1-8][nbrq]?$').hasMatch(m)) return false;
    final f = square(m), t = square(m.substring(2));
    if (!legal().contains((f, t))) return false;
    final s = white ? 1 : -1, p = b[f];
    var hit = b[t];
    if (p.abs() == 1 && t == passed) {
      hit = b[t + 8 * s];
      b[t + 8 * s] = 0;
    }
    if (hit != 0) taken.add(hit);
    b[t] = arrives(f, t) ? s * ('nbrq'.indexOf(m.length > 4 ? m[4] : 'q') + 2) : p;
    b[f] = 0;
    if (p.abs() == 6 && (t - f).abs() == 2) {
      final r = t > f ? t + 1 : t - 2;
      b[t > f ? t - 1 : t + 1] = b[r];
      b[r] = 0;
    }
    for (final (sq, k) in const [(60, 3), (63, 1), (56, 2), (4, 12), (7, 4), (0, 8)]) {
      if (f == sq || t == sq) rights &= ~k;
    }
    passed = p.abs() == 1 && (t - f).abs() == 16 ? (t + f) ~/ 2 : -1;
    quiet = p.abs() == 1 || hit != 0 ? 0 : quiet + 1;
    white = !white;
    moves.add(m);
    _seen[_key] = (_seen[_key] ?? 0) + 1;
    return true;
  }

  /// Neither side has enough left to give mate.
  bool get _bare {
    final l = [for (var i = 0; i < 64; i++) if (b[i] != 0 && b[i].abs() != 6) (b[i].abs(), (i % 8 + i ~/ 8) % 2)];
    return l.isEmpty || l.length == 1 && l[0].$1 < 4 && l[0].$1 > 1 ||
        l.every((x) => x.$1 == 3) && l.every((x) => x.$2 == l[0].$2);
  }

  /// '' while it goes on, or: mate, stale, repeat, fifty, bare.
  String get end {
    if (legal().isEmpty) return check ? 'mate' : 'stale';
    if (_bare) return 'bare';
    if ((_seen[_key] ?? 0) >= 3) return 'repeat';
    return quiet >= 100 ? 'fifty' : '';
  }
}
