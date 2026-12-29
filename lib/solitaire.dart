// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;

/// Solitaire, as most people know it: seven columns, four places for the
/// suits from ace to king, and the stock. A card is a number from 0 to 51:
/// suit times 13 plus rank. Suits: spades, hearts, clubs, diamonds.
class Solitaire {
  static int suit(int c) => c ~/ 13;
  static int rank(int c) => c % 13;
  static bool red(int c) => suit(c).isOdd;

  /// Piles 0 to 6 are the columns, 7 to 10 the suits, 11 the open cards and
  /// 12 the stock. The last card of a list lies on top.
  final List<List<int>> piles;

  /// How many cards of each column lie face down.
  final List<int> hidden;

  /// How many cards are turned at once.
  final int draw;
  int moves;
  final List<String> _back = [];

  Solitaire._(this.piles, this.hidden, this.draw, this.moves);

  factory Solitaire.deal(int draw, int seed) {
    final d = [for (var i = 0; i < 52; i++) i]..shuffle(math.Random(seed));
    var at = 0;
    return Solitaire._([
      for (var i = 0; i < 7; i++) d.sublist(at, at += i + 1),
      for (var i = 0; i < 5; i++) <int>[],
      d.sublist(at),
    ], [for (var i = 0; i < 7; i++) i], draw, 0);
  }

  String get state => '${piles.map((p) => p.join(',')).join('/')}|${hidden.join(',')}|$draw|$moves';
  static Solitaire? read(Object? s) {
    try {
      final p = '$s'.split('|');
      List<int> l(String t) => t.isEmpty ? [] : [for (final x in t.split(',')) int.parse(x)];
      final piles = [for (final x in p[0].split('/')) l(x)], all = [for (final x in piles) ...x]..sort();
      if (piles.length != 13 || all.length != 52 || all.indexed.any((e) => e.$1 != e.$2)) return null;
      final h = l(p[1]);
      if (h.length != 7 || h.indexed.any((e) => e.$2 < 0 || e.$2 > piles[e.$1].length)) return null;
      return Solitaire._(piles, h, int.parse(p[2]) == 3 ? 3 : 1, int.parse(p[3]));
    } catch (_) {
      return null;
    }
  }

  void _keep() {
    _back.add(state);
    if (_back.length > 300) _back.removeAt(0);
  }

  bool get canUndo => _back.isNotEmpty;
  void undo() {
    if (_back.isEmpty) return;
    final s = read(_back.removeLast())!;
    for (var i = 0; i < 13; i++) {
      piles[i] = s.piles[i];
    }
    hidden.setAll(0, s.hidden);
    moves++;
  }

  /// Turns the next cards of the stock, or the whole stock again.
  bool turn() {
    if (piles[12].isEmpty && piles[11].isEmpty) return false;
    _keep();
    if (piles[12].isEmpty) {
      piles[12] = piles[11].reversed.toList();
      piles[11] = [];
    } else {
      for (var i = 0; i < draw && piles[12].isNotEmpty; i++) {
        piles[11].add(piles[12].removeLast());
      }
    }
    moves++;
    return true;
  }

  /// The cards from [at] to the top of a pile, if they may be lifted.
  List<int> lift(int pile, int at) {
    final p = piles[pile];
    if (at < 0 || at >= p.length || pile == 12) return const [];
    if (pile > 6) return at == p.length - 1 ? [p.last] : const [];
    if (at < hidden[pile]) return const [];
    return p.sublist(at);
  }

  bool fits(List<int> cards, int to) {
    if (cards.isEmpty) return false;
    final c = cards.first, p = piles[to];
    if (to < 7) return p.isEmpty ? rank(c) == 12 : hidden[to] < p.length && red(p.last) != red(c) && rank(p.last) == rank(c) + 1;
    if (to < 11) return cards.length == 1 && (p.isEmpty ? rank(c) == 0 : suit(p.last) == suit(c) && rank(c) == rank(p.last) + 1);
    return false;
  }

  bool move(int from, int at, int to) {
    final l = lift(from, at);
    if (from == to || !fits(l, to)) return false;
    _keep();
    piles[from].removeRange(at, piles[from].length);
    piles[to].addAll(l);
    if (from < 7 && hidden[from] > 0 && hidden[from] == piles[from].length) hidden[from]--;
    moves++;
    return true;
  }

  /// Where a tapped card would go: to its suit first, then to a column, one
  /// that has cards before an empty one. -1 when it fits nowhere.
  int goal(int from, int at) {
    final l = lift(from, at);
    if (l.isEmpty) return -1;
    for (var t = 7; t < 11; t++) {
      if (from < 7 || from == 11) if (fits(l, t)) return t;
    }
    for (var t = 0; t < 7; t++) {
      if (t != from && piles[t].isNotEmpty && fits(l, t)) return t;
    }
    // A king that lies at the bottom already gains nothing.
    if (from < 7 && at == 0) return -1;
    for (var t = 0; t < 7; t++) {
      if (t != from && fits(l, t)) return t;
    }
    return -1;
  }

  /// Something useful to do: from, card, to; or null.
  (int, int, int)? hint() {
    for (var f = 0; f < 12; f++) {
      if (f > 6 && f < 11 || piles[f].isEmpty) continue;
      final top = piles[f].length - 1;
      for (var t = 7; t < 11; t++) {
        if (fits(lift(f, top), t)) return (f, top, t);
      }
    }
    for (var f = 0; f < 7; f++) {
      final at = hidden[f];
      if (piles[f].isEmpty || at == 0 && rank(piles[f].first) == 12) continue;
      for (var t = 0; t < 7; t++) {
        if (t != f && (at > 0 || piles[t].isNotEmpty) && fits(lift(f, at), t)) return (f, at, t);
      }
    }
    if (piles[11].isNotEmpty) {
      for (var t = 0; t < 7; t++) {
        if (fits(lift(11, piles[11].length - 1), t)) return (11, piles[11].length - 1, t);
      }
    }
    return null;
  }

  bool get won => [for (var i = 7; i < 11; i++) piles[i].length].every((n) => n == 13);

  /// Everything is open: the rest can go to its place by itself.
  bool get open => !won && hidden.every((h) => h == 0) && piles[11].isEmpty && piles[12].isEmpty;
}
