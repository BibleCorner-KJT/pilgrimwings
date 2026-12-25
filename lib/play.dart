// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';

/// The pictures of the games, read once when somebody plays.
class Art {
  final ui.Image pieces, bingo, harbours, pieces2;
  final List<Mosaic> mosaics;
  Art(this.pieces, this.bingo, this.harbours, this.pieces2, this.mosaics);

  static Future<Art>? _all;
  static Future<Art> load() => _all ??= _load();
  static Art? now;

  static Future<Art> _load() async {
    Future<ui.Image> pic(String f) async {
      final b = await rootBundle.load('assets/play/$f');
      final c = await ui.instantiateImageCodec(b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes));
      return (await c.getNextFrame()).image;
    }

    final l = jsonDecode(await rootBundle.loadString('assets/play/mosaics.json')) as List;
    return now = Art(await pic('pieces.png'), await pic('bingo.png'), await pic('harbours.webp'), await pic('sea-pieces.png'), [for (final m in l) Mosaic(m as Map)]);
  }
}

/// One picture made of stones, 600 by 750 units.
class Mosaic {
  static const wide = 600.0, high = 750.0;
  final String name;
  final List<ui.Color> colours;
  late final int n;
  late final Float32List x, y;
  late final Uint8List colour;

  /// Two triangles for every stone, and a shade for each of their corners.
  late final Float32List corners;
  late final Int32List shades;

  Mosaic(Map j)
      : name = '${j['name']}',
        colours = [for (final c in j['pal'] as List) ui.Color(0xFF000000 | int.parse('$c'.substring(1), radix: 16))] {
    final t = [for (final v in j['t'] as List) v as int];
    n = t.length ~/ 5;
    x = Float32List(n);
    y = Float32List(n);
    colour = Uint8List(n);
    corners = Float32List(n * 12);
    shades = Int32List(n * 6);
    final r = math.Random(3);
    for (var i = 0; i < n; i++) {
      x[i] = t[i * 5].toDouble();
      y[i] = t[i * 5 + 1].toDouble();
      colour[i] = t[i * 5 + 3];
      final a = t[i * 5 + 2] * math.pi / 180, h = t[i * 5 + 4] / 10 * .97;
      final c = colours[colour[i]], v = 1 + (r.nextDouble() - .5) * .18;
      final q = <(double, double, int)>[];
      for (final (u, w) in const [(-1, -1), (1, -1), (1, 1), (-1, 1)]) {
        final p = u * h * (.89 + r.nextDouble() * .15), s = w * h * (.89 + r.nextDouble() * .15);
        final dx = p * math.cos(a) - s * math.sin(a), dy = p * math.sin(a) + s * math.cos(a);
        // Every stone catches a little light from the upper left.
        final l = v * (1 - .075 * (dx + dy) / (h + .01));
        int k(double z) => (z * 255 * l).round().clamp(0, 255);
        q.add((x[i] + dx, y[i] + dy, 0xFF000000 | k(c.r) << 16 | k(c.g) << 8 | k(c.b)));
      }
      for (final (e, k) in const [0, 1, 2, 0, 2, 3].indexed) {
        corners[i * 12 + e * 2] = q[k].$1;
        corners[i * 12 + e * 2 + 1] = q[k].$2;
        shades[i * 6 + e] = q[k].$3;
      }
    }
  }

  /// Which stones are laid, one bit each, as text and back.
  static String pack(List<bool> l) {
    final b = Uint8List((l.length + 7) ~/ 8);
    for (var i = 0; i < l.length; i++) {
      if (l[i]) b[i >> 3] |= 1 << (i & 7);
    }
    return base64Encode(b);
  }

  static List<bool> unpack(Object? s, int n) {
    try {
      final b = base64Decode('$s');
      if (b.length == (n + 7) ~/ 8) return [for (var i = 0; i < n; i++) b[i >> 3] >> (i & 7) & 1 == 1];
    } catch (_) {}
    return List.filled(n, false);
  }
}

/// What can be seen from the window, in the order of the pictures. The second
/// part says where: a from a plane, r from a car or train.
const sights = [
  ('River', 'ar'), ('Ship', 'a'), ('Snowy mountain', 'ar'), ('Another plane', 'ar'), ('Big white cloud', 'ar'),
  ('Island', 'a'), ('Bridge', 'ar'), ('City lights', 'a'), ('Fields', 'ar'), ('Wind turbines', 'ar'),
  ('Lightning', 'ar'), ('Rainbow', 'ar'), ('Moon', 'ar'), ('Sunrise or sunset', 'ar'), ('Wing of your plane', 'a'),
  ('Coast', 'a'), ('Lake', 'ar'), ('Desert', 'a'), ('Train', 'ar'), ('Church', 'r'), ('Castle', 'r'), ('Tractor', 'r'),
  ('Sheep', 'r'), ('Cow', 'r'), ('Tunnel', 'r'), ('Birds', 'ar'), ('Sailing boat', 'a'), ('Stadium', 'ar'),
  ('Road with cars', 'a'), ('Hot-air balloon', 'ar'),
];

/// The four rows, four columns and two slants of a card.
final bingoLines = [
  for (var i = 0; i < 4; i++) [for (var k = 0; k < 4; k++) i * 4 + k],
  for (var i = 0; i < 4; i++) [for (var k = 0; k < 4; k++) k * 4 + i],
  const [0, 5, 10, 15],
  const [3, 6, 9, 12],
];

int linesOf(int hits) => bingoLines.where((l) => l.every((i) => hits >> i & 1 == 1)).length;

/// A card of sixteen different sights; everybody gets another one.
List<int> bingoCard(String where, math.Random r) =>
    ([for (final (i, s) in sights.indexed) if (s.$2.contains(where)) i]..shuffle(r)).take(16).toList();
