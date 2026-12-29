// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;

/// Words hidden in a square of letters, in eight directions.
class WordGrid {
  final int n;
  final List<String> cells;

  /// Each word as it is written, and where its first and last letter stand.
  final List<(String, int, int)> words;
  const WordGrid(this.n, this.cells, this.words);

  /// Capital letters without accents; a letter of its own such as Ñ stays.
  static List<String> letters(String s) {
    const from = 'ÀÁÂÃÄÅĀĂĄÇĆČĎĐÈÉÊËĒĖĘĚÌÍÎÏĪĮİŁĹĽŃŇÒÓÔÕÖØŌŐŔŘŚŠŞȘŤȚŢÙÚÛÜŪŮŰŲÝŸŹŻŽΆΈΉΊΌΎΏΪΫأإآٱ', to = 'AAAAAAAAACCCDDEEEEEEEEIIIIIIILLLNNOOOOOOOORRSSSSTTTUUUUUUUUYYZZZΑΕΗΙΟΥΩΙΥاااا';
    final out = <String>[];
    for (final ch in s.toUpperCase().replaceAll('ß', 'SS').replaceAll('Æ', 'AE').replaceAll('Œ', 'OE').split('')) {
      final i = from.indexOf(ch);
      final c = i < 0 ? ch : to[i];
      if (RegExp(r'[A-ZÑΑ-Ωء-ي]').hasMatch(c)) out.add(c);
    }
    return out;
  }

  /// Whether a word can be hidden: one word of a good length.
  static bool good(String s, int n) => !RegExp(r'[\s\-–/().,]').hasMatch(s.trim()) && letters(s).length >= 4 && letters(s).length <= n;

  static const ways = [(1, 0), (0, 1), (1, 1), (1, -1), (-1, 0), (0, -1), (-1, -1), (-1, 1)];

  /// Easy ones run forward and down only.
  static WordGrid make(List<String> from, int level, int seed) {
    final n = const [8, 10, 12][level], many = const [6, 9, 12][level], dirs = const [2, 4, 8][level];
    final r = math.Random(seed), pool = [for (final w in {...from}) if (good(w, n)) w]..shuffle(r);
    final g = List.filled(n * n, ''), out = <(String, int, int)>[];
    for (final w in pool) {
      if (out.length >= many) break;
      final l = letters(w), text = l.join();
      // No word inside another.
      if (out.any((o) => letters(o.$1).join().contains(text) || text.contains(letters(o.$1).join()))) continue;
      for (var go = 0; go < 120; go++) {
        final (dx, dy) = ways[r.nextInt(dirs)];
        final x = r.nextInt(n), y = r.nextInt(n);
        final ex = x + dx * (l.length - 1), ey = y + dy * (l.length - 1);
        if (ex < 0 || ey < 0 || ex >= n || ey >= n) continue;
        if ([for (var i = 0; i < l.length; i++) g[(y + dy * i) * n + x + dx * i]].indexed.any((e) => e.$2 != '' && e.$2 != l[e.$1])) continue;
        for (final (i, c) in l.indexed) {
          g[(y + dy * i) * n + x + dx * i] = c;
        }
        out.add((w, y * n + x, ey * n + ex));
        break;
      }
    }
    // The rest is filled with letters that such words are made of.
    final some = [for (final w in pool.take(40)) ...letters(w)];
    for (var i = 0; i < g.length; i++) {
      if (g[i] == '') g[i] = some[r.nextInt(some.length)];
    }
    return WordGrid(n, g, out);
  }

  /// The places on the line from [a] to [b], the straight one that is closest.
  List<int> line(int a, int b) {
    final x = a % n, y = a ~/ n, u = b % n - x, v = b ~/ n - y;
    if (u == 0 && v == 0) return [a];
    final k = (math.atan2(v, u) / (math.pi / 4)).round(), dx = const [1, 1, 0, -1, -1, -1, 0, 1][k % 8], dy = const [0, 1, 1, 1, 0, -1, -1, -1][k % 8];
    final len = math.max(u.abs(), v.abs()), out = <int>[];
    for (var i = 0; i <= len; i++) {
      final p = x + dx * i, q = y + dy * i;
      if (p < 0 || q < 0 || p >= n || q >= n) break;
      out.add(q * n + p);
    }
    return out;
  }

  /// The word between two places, from either end, or -1.
  int found(int a, int b) => words.indexWhere((w) => w.$2 == a && w.$3 == b || w.$2 == b && w.$3 == a);
}
