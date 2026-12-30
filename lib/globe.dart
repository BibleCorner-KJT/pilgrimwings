// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'geo.dart';

/// How the round Earth lies under the eye: seen from far away, with the place
/// one looks at in the middle. Close up it turns into the flat map, bit by bit,
/// so nothing jumps.
class Round {
  final Offset mid;
  final double world, zoom, radius;
  final Size size;
  late final double _sin, _cos;

  /// 0 is a ball, 1 is the flat map.
  final double flat;
  static const turns = 5.0, done = 6.0;

  Round(this.mid, this.world, this.zoom, this.size)
      : flat = _soft((zoom - turns) / (done - turns)),
        radius = radiusOf(mid, world, zoom) {
    final (s, c) = _sinCos(mid.dy);
    _sin = s;
    _cos = c;
  }

  static double _soft(double t) {
    final x = t.clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  /// The flat map draws the north larger than it is. Near the change both have
  /// the same scale; far away the ball keeps its size, wherever one looks.
  static double radiusOf(Offset mid, double world, double zoom) {
    final (_, c) = _sinCos(mid.dy);
    return world / (2 * math.pi) * (1 + (1 / math.max(c, .1) - 1) * _soft((zoom - 2.8) / 2.2));
  }

  /// The sine and cosine of the latitude of a place on the map.
  static (double, double) _sinCos(double y) {
    final e = math.exp(2 * math.pi * (1 - 2 * y));
    final s = (e - 1) / (e + 1);
    return (s, math.sqrt(math.max(0, 1 - s * s)));
  }

  Offset get _c => size.center(Offset.zero);
  static const _nowhere = Offset(-1e5, -1e5);

  double _near(double dx) => dx - dx.roundToDouble();

  /// How much a place faces the eye: 1 in the middle, 0 at the rim, less behind.
  double facing(Offset p) {
    final (s, c) = _sinCos(p.dy);
    return _sin * s + _cos * c * math.cos(_near(p.dx - mid.dx) * 2 * math.pi);
  }

  Offset _ball(double s, double c, double lam) => Offset(radius * c * math.sin(lam), -radius * (_cos * s - _sin * c * math.cos(lam)));

  /// Where a place is on the screen; far outside when it is on the other side.
  Offset toScreen(Offset p) {
    final (s, c) = _sinCos(p.dy);
    final dx = _near(p.dx - mid.dx), lam = dx * 2 * math.pi;
    if (_sin * s + _cos * c * math.cos(lam) < .012) return _nowhere;
    final b = _ball(s, c, lam);
    return _c + (flat == 0 ? b : Offset.lerp(b, Offset(dx, p.dy - mid.dy) * world, flat)!);
  }

  static bool hidden(Offset o) => o.dx < -9e4;

  /// The place under a point of the screen; beside the ball, the closest rim.
  Offset fromScreen(Offset at) {
    var x = (at.dx - _c.dx) / radius, y = -(at.dy - _c.dy) / radius;
    final r = math.sqrt(x * x + y * y);
    if (r > .995) {
      x *= .995 / r;
      y *= .995 / r;
    }
    final z = math.sqrt(math.max(0, 1 - x * x - y * y));
    final s = (y * _cos + z * _sin).clamp(-.99999, .99999), lam = math.atan2(x, z * _cos - y * _sin);
    var q = Offset(mid.dx + lam / (2 * math.pi), project(math.asin(s) * 180 / math.pi, 0).dy);
    if (flat > 0) {
      for (var i = 0; i < 5; i++) {
        final o = toScreen(q);
        if (hidden(o)) break;
        q += (at - o) / world;
      }
    }
    return q;
  }

  /// How far north leans on the screen there, in degrees to the right.
  double lean(Offset p) {
    final a = toScreen(p), b = toScreen(p.translate(0, -2e-4));
    if (hidden(a) || hidden(b)) return 0;
    final d = b - a;
    return math.atan2(d.dx, -d.dy) * 180 / math.pi;
  }

  /// A line of places as a path that ends where it goes round the back.
  Path trace(Iterable<Offset> l) {
    final p = Path();
    var on = false;
    for (final q in l) {
      final s = toScreen(q);
      if (hidden(s)) {
        on = false;
      } else if (on) {
        p.lineTo(s.dx, s.dy);
      } else {
        p.moveTo(s.dx, s.dy);
        on = true;
      }
    }
    return p;
  }

  /// The furthest angle from the middle that is on the screen.
  double get reach {
    final r = math.sqrt(size.width * size.width + size.height * size.height) / 2 / radius;
    return r >= 1 ? math.pi / 2 : math.min(math.pi / 2, math.asin(r) * 1.06 + .01);
  }

  // --- The skin -----------------------------------------------------------

  /// The part of the ball that is seen, as small tiles: their corners on the
  /// screen and on the flat map.
  late final RoundMesh mesh = RoundMesh(this);
}

class RoundMesh {
  final List<Offset> at = [], map = [];
  final List<int> _corners = [];

  /// What of the flat map is needed; x runs on past the date line.
  Rect box = Rect.zero;

  RoundMesh(Round g) {
    final lat0 = math.asin(g._sin), reach = g.reach;
    // Smaller tiles on a larger ball, so that a flat tile is never seen.
    final step = math.sqrt(2.6 / g.radius).clamp(.02, .105);
    final south = math.max(-math.pi / 2, lat0 - reach), north = math.min(math.pi / 2, lat0 + reach);
    final rows = math.max(2, ((north - south) / step).ceil());
    // Near a pole one sees all the way round it.
    final top = math.max(north.abs(), south.abs());
    final side = top + .02 >= math.pi / 2 || math.sin(reach) >= math.cos(lat0) ? math.pi : math.min(math.pi, math.asin(math.sin(reach) / math.cos(lat0)) + .02);
    final cols = math.max(2, (side * 2 / step).ceil());
    final face = <double>[];
    for (var r = 0; r <= rows; r++) {
      final la = south + (north - south) * r / rows, s = math.sin(la), c = math.max(0.0, math.cos(la));
      final y = project(la * 180 / math.pi, 0).dy;
      for (var k = 0; k <= cols; k++) {
        final lam = -side + 2 * side * k / cols, d = g._sin * s + g._cos * c * math.cos(lam);
        var o = g._ball(s, c, lam);
        // Just behind the rim: drawn out to the rim itself.
        if (d < 0 && o.distance > 0) o = o * (g.radius / o.distance);
        final m = Offset(g.mid.dx + lam / (2 * math.pi), y);
        if (g.flat > 0) o = Offset.lerp(o, (m - g.mid) * g.world, g.flat)!;
        at.add(o + g._c);
        map.add(m);
        face.add(d);
      }
    }
    final w = cols + 1;
    var x0 = double.infinity, x1 = -double.infinity, y0 = double.infinity, y1 = -double.infinity;
    for (var r = 0; r < rows; r++) {
      for (var k = 0; k < cols; k++) {
        final a = r * w + k, l = [a, a + 1, a + w, a + w + 1];
        if (l.every((i) => face[i] <= 0)) continue;
        _corners.addAll([l[0], l[1], l[2], l[1], l[3], l[2]]);
        for (final i in l) {
          x0 = math.min(x0, map[i].dx);
          x1 = math.max(x1, map[i].dx);
          y0 = math.min(y0, map[i].dy);
          y1 = math.max(y1, map[i].dy);
        }
      }
    }
    if (x0 < x1) box = Rect.fromLTRB(x0, y0, x1, y1);
  }

  /// The same tiles over a picture of [box] of the flat map.
  ui.Vertices over(Rect of, Size px) {
    final t = Float32List(at.length * 2), p = Float32List(at.length * 2);
    for (var i = 0; i < at.length; i++) {
      p[i * 2] = at[i].dx;
      p[i * 2 + 1] = at[i].dy;
      t[i * 2] = (map[i].dx - of.left) / of.width * px.width;
      t[i * 2 + 1] = ((map[i].dy - of.top) / of.height * px.height).clamp(.5, px.height - .5);
    }
    return ui.Vertices.raw(VertexMode.triangles, p, textureCoordinates: t, indices: Uint16List.fromList(_corners));
  }

  /// A colour for each corner, for the night.
  ui.Vertices shaded(Color Function(Offset place) of) {
    final p = Float32List(at.length * 2), c = Int32List(at.length);
    for (var i = 0; i < at.length; i++) {
      p[i * 2] = at[i].dx;
      p[i * 2 + 1] = at[i].dy;
      c[i] = of(map[i]).toARGB32();
    }
    return ui.Vertices.raw(VertexMode.triangles, p, colors: c, indices: Uint16List.fromList(_corners));
  }
}

/// A picture of a part of the flat map, to be laid around the ball.
class Skin {
  final ui.Image image;
  final Rect box;
  final String key;
  final double zoom;
  const Skin(this.image, this.box, this.key, this.zoom);

  void lay(Canvas canvas, RoundMesh m, {required bool all}) {
    final v = m.over(box, Size(image.width.toDouble(), image.height.toDouble()));
    final id = Float64List(16)
      ..[0] = 1
      ..[5] = 1
      ..[10] = 1
      ..[15] = 1;
    canvas.drawVertices(
        v,
        BlendMode.src,
        Paint()
          ..shader = ui.ImageShader(image, all ? TileMode.repeated : TileMode.decal, all ? TileMode.clamp : TileMode.decal, id,
              filterQuality: FilterQuality.medium));
    v.dispose();
  }
}
