// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../app.dart';
import '../i18n.dart';
import '../quiet.dart';
import '../sound.dart';
import '../tower.dart';
import '../widgets.dart';
import 'voyage.dart' show StarRow;

const _title = 'Control Tower';
const _liveries = [Color(0xFF1F5FA8), Color(0xFFB3382C), Color(0xFF1E7A4C), Color(0xFFD9962B), Color(0xFF243B55), Color(0xFF2B8C99)];

Map<String, dynamic> _done() => store.games['tower'] is Map ? Map<String, dynamic>.from(store.games['tower'] as Map) : {};
int _stars(int i) => _done()[airfields[i].airport] is int ? (_done()[airfields[i].airport] as int).clamp(0, 3) : 0;

/// Paints the ground of an airfield: land, sea, town, strips and terminal.
class FieldPainter {
  final Airfield f;
  final Rect view;
  FieldPainter(this.f, this.view);

  bool get _tall => view.height >= view.width;

  void paint(Canvas c) {
    final r = math.Random(f.airport.codeUnits.fold<int>(7, (a, b) => a * 31 + b));
    c.save();
    c.clipRect(view);
    final (base, light, dark) = switch (f.ground) {
      Ground.green => (const Color(0xFF7FA65A), const Color(0xFF93B86B), const Color(0xFF6B934C)),
      Ground.sea => (const Color(0xFF92AB66), const Color(0xFFA5BC78), const Color(0xFF7D9856)),
      Ground.desert => (const Color(0xFFD9BC86), const Color(0xFFE6CC9A), const Color(0xFFC9A970)),
      Ground.snow => (const Color(0xFFE3EAEE), const Color(0xFFF3F7F9), const Color(0xFFCBD7DF)),
    };
    c.drawRect(view, Paint()..color = base);
    _land(c, r, light, dark);
    if (f.ground == Ground.sea) _coast(c);
    _town(c, r);
    _airport(c, r, light);
    c.restore();
  }

  /// Fields, dunes or snow, and trees between them.
  void _land(Canvas c, math.Random r, Color light, Color dark) {
    if (f.ground == Ground.green || f.ground == Ground.sea) {
      const s = 88.0;
      for (var y = (view.top / s).floor(); y * s < view.bottom; y++) {
        for (var x = (view.left / s).floor(); x * s < view.right; x++) {
          final q = Rect.fromLTWH(x * s + r.nextDouble() * 10, y * s + r.nextDouble() * 10, s - 8 - r.nextDouble() * 24, s - 8 - r.nextDouble() * 24);
          final col = [light, dark, const Color(0xFFB9BE6E), const Color(0xFF86A860), const Color(0xFFC7BE7C)][r.nextInt(5)];
          c.drawRRect(RRect.fromRectAndRadius(q, const Radius.circular(5)), Paint()..color = col.withValues(alpha: .55));
          final up = r.nextBool();
          final line = Paint()..color = dark.withValues(alpha: .22)..strokeWidth = 1;
          for (var k = 5.0; k < (up ? q.width : q.height); k += 6) {
            up ? c.drawLine(q.topLeft + Offset(k, 0), q.bottomLeft + Offset(k, 0), line) : c.drawLine(q.topLeft + Offset(0, k), q.topRight + Offset(0, k), line);
          }
        }
      }
    } else {
      for (var i = 0; i < 130; i++) {
        final p = Offset(view.left + view.width * r.nextDouble(), view.top + view.height * r.nextDouble()), w = 40 + r.nextDouble() * 90;
        c.save();
        c.translate(p.dx, p.dy);
        c.rotate(-.35 + r.nextDouble() * .3);
        c.drawOval(Rect.fromCenter(center: Offset.zero, width: w, height: w * .28), Paint()..color = (i.isEven ? light : dark).withValues(alpha: .34));
        c.restore();
      }
    }
    final n = f.ground == Ground.desert ? 26 : 170;
    for (var i = 0; i < n; i++) {
      final p = Offset(view.left + view.width * r.nextDouble(), view.top + view.height * r.nextDouble());
      if (_near(p, 48)) continue;
      _tree(c, p, 3.2 + r.nextDouble() * 3.4);
    }
  }

  void _tree(Canvas c, Offset p, double s) {
    final (a, b) = switch (f.ground) {
      Ground.snow => (const Color(0xFF4F6F64), const Color(0xFFDCE8EA)),
      Ground.desert => (const Color(0xFF6F8A4A), const Color(0xFF8FA85F)),
      _ => (const Color(0xFF3F6B3A), const Color(0xFF5F8F4B)),
    };
    c.drawCircle(p + Offset(s * .5, s * .6), s, Paint()..color = const Color(0x33000000));
    c.drawCircle(p, s, Paint()..color = a);
    c.drawCircle(p - Offset(s * .25, s * .3), s * .55, Paint()..color = b);
  }

  /// Whether a place belongs to the airport itself.
  bool _near(Offset p, double d) {
    if (f.terminal.inflate(d).contains(p)) return true;
    for (final s in f.strips) {
      final u = s.b - s.a, v = p - s.a;
      final t = s.pad ? 0.0 : ((u.dx * v.dx + u.dy * v.dy) / u.distanceSquared).clamp(0.0, 1.0);
      if ((v - u * t).distance < d) return true;
    }
    return false;
  }

  void _coast(Canvas c) {
    // The sea lies on the left, or above on a wide screen.
    final edge = <Offset>[];
    final far = _tall ? view.height : view.width, from = _tall ? view.top : view.left;
    final inner = (_tall ? 62.0 : 62.0);
    for (var k = 0; k <= 40; k++) {
      final t = from + far * k / 40;
      final w = inner + 17 * math.sin(t / 61 + f.goal) + 8 * math.sin(t / 23) + 3 * math.sin(t / 9);
      edge.add(_tall ? Offset(w, t) : Offset(t, w));
    }
    final sea = Path()..addPolygon([
      ...edge,
      if (_tall) ...[view.bottomLeft - const Offset(40, 0), view.topLeft - const Offset(40, 0)] else ...[view.topRight - const Offset(0, 40), view.topLeft - const Offset(0, 40)],
    ], true);
    final line = Paint()..style = PaintingStyle.stroke..strokeJoin = StrokeJoin.round;
    c.drawPath(sea, line..strokeWidth = 17..color = const Color(0xFFEBD9A8));
    c.drawPath(sea, Paint()
      ..shader = ui.Gradient.linear(_tall ? Offset(view.left, 0) : Offset(0, view.top), _tall ? const Offset(80, 0) : const Offset(0, 80),
          const [Color(0xFF1F6F92), Color(0xFF3C9DB4)]));
    for (final (w, a) in const [(20.0, .16), (10.0, .24), (4.0, .5)]) {
      c.save();
      c.clipPath(sea);
      c.drawPath(sea, line..strokeWidth = w..color = const Color(0xFFD6F3EE).withValues(alpha: a));
      c.restore();
    }
  }

  void _town(Canvas c, math.Random r) {
    const roofs = [Color(0xFFC98B6B), Color(0xFFB9735A), Color(0xFFD9C2A0), Color(0xFFA9A49C), Color(0xFFE2D8C6)];
    const s = 25.0;
    // Two quarters of a town, away from the strips.
    final spots = [
      Offset(view.left + view.width * .82, view.top + view.height * .1), Offset(view.left + view.width * .86, view.top + view.height * .9),
      if (f.ground != Ground.sea) Offset(view.left + view.width * .14, view.top + view.height * .9),
    ];
    final road = f.ground == Ground.snow ? const Color(0xFFC3CDD4) : f.ground == Ground.desert ? const Color(0xFFCDB58A) : const Color(0xFFD9D3C5);
    for (final o in spots) {
      final turn = -.45 + r.nextDouble() * .9, co = math.cos(turn), si = math.sin(turn);
      Offset out(Offset p) => o + Offset(p.dx * co - p.dy * si, p.dx * si + p.dy * co);
      final cells = <(Offset, double)>[];
      for (var y = -4; y <= 4; y++) {
        for (var x = -4; x <= 4; x++) {
          final p = Offset(x * s, y * s), d = p.distance / s;
          // A town thins out towards its edge.
          if (d > 2.3 + r.nextDouble() * 2 || _near(out(p), 66)) continue;
          cells.add((p, d));
        }
      }
      c.save();
      c.translate(o.dx, o.dy);
      c.rotate(turn);
      for (final (p, _) in cells) {
        c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: p, width: s + 3, height: s + 3), const Radius.circular(4)), Paint()..color = road);
      }
      for (final (p, d) in cells) {
        final yard = Rect.fromCenter(center: p, width: s - 4, height: s - 4), park = r.nextInt(9) == 0;
        c.drawRRect(RRect.fromRectAndRadius(yard, const Radius.circular(3)),
            Paint()..color = f.ground == Ground.snow ? const Color(0xFFEDF2F5) : f.ground == Ground.desert ? const Color(0xFFDDC596) : Color.lerp(const Color(0xFFA9BF86), const Color(0xFFCFC9B6), park ? 0 : .55)!);
        if (park) {
          for (var i = 0; i < 4; i++) {
            _tree(c, yard.center + Offset(-5.0 + 10 * (i % 2), -5.0 + 10 * (i ~/ 2)), 3.4);
          }
          continue;
        }
        // One large house in the middle of town, smaller ones around it.
        final big = d < 1.6 && r.nextBool(), n = big ? 1 : 2;
        for (var i = 0; i < n * n; i++) {
          if (!big && r.nextInt(5) == 0) continue;
          final w = big ? 13 + r.nextDouble() * 5 : 6 + r.nextDouble() * 2.4, h = big ? 11 + r.nextDouble() * 6 : 6 + r.nextDouble() * 2.4;
          final m = yard.center + (big ? Offset.zero : Offset(-5.0 + 10 * (i % 2), -5.0 + 10 * (i ~/ 2)));
          final q = Rect.fromCenter(center: m, width: w, height: h);
          final col = f.ground == Ground.snow ? Color.lerp(roofs[r.nextInt(5)], Colors.white, .72)! : roofs[r.nextInt(5)];
          c.drawRect(q.shift(big ? const Offset(3, 3.4) : const Offset(1.5, 1.8)), Paint()..color = const Color(0x40000000));
          c.drawRect(q, Paint()..color = col);
          c.drawRect(Rect.fromLTWH(q.left, q.top, w, h / 2), Paint()..color = Colors.white.withValues(alpha: .15));
          if (f.night && r.nextInt(3) > 0) _late.add((out(m), big ? 9 : 5, const Color(0xFFFFD58A)));
        }
      }
      c.restore();
    }
  }

  /// Lights, drawn over the darkness.
  final List<(Offset, double, Color)> _late = [];

  void _airport(Canvas c, math.Random r, Color light) {
    final t = Tower(f, view, 1);
    // Mown grass, or cleared snow, around everything.
    final grass = Paint()..color = light.withValues(alpha: .9)..strokeWidth = 74..strokeCap = StrokeCap.round;
    for (final s in f.strips) {
      s.pad ? c.drawCircle(s.a, 34, grass) : c.drawLine(s.a, s.b, grass);
    }
    c.drawRRect(RRect.fromRectAndRadius(f.terminal.inflate(48), const Radius.circular(34)), grass);
    final concrete = f.ground == Ground.snow ? const Color(0xFFAEB8BE) : const Color(0xFFB9B6AC);
    final taxi = Paint()..color = concrete..strokeWidth = 13..strokeCap = StrokeCap.round;
    final yellow = Paint()..color = const Color(0xFFE5B93C)..strokeWidth = 1.1;
    final ways = <(Offset, Offset)>[
      for (final s in f.strips)
        if (!s.pad)
          for (final k in const [.2, .8])
            (s.a + (s.b - s.a) * k, t.apron(s.a + (s.b - s.a) * k)),
    ];
    if (f.out > 0) {
      // Where planes wait for their take-off.
      for (final s in f.strips) {
        if (s.pad) continue;
        for (final b in const [false, true]) {
          final hold = t.holdAt(s, b), turn = t.turnAt(s, b);
          ways
            ..add((Tower.ends(s, b).$1, hold))
            ..add((hold, turn))
            ..add((turn, t.apron(turn)));
        }
      }
    }
    for (final (a, b) in ways) {
      c.drawLine(a, b, taxi);
    }
    c.drawRRect(RRect.fromRectAndRadius(f.terminal.inflate(27), const Radius.circular(9)), Paint()..color = concrete);
    for (final (a, b) in ways) {
      c.drawLine(a, b, yellow);
    }
    c.drawRRect(RRect.fromRectAndRadius(f.terminal.inflate(23), const Radius.circular(7)), Paint()..style = PaintingStyle.stroke..color = yellow.color..strokeWidth = 1.1);
    for (final s in f.strips) {
      s.pad ? _pad(c, s) : _strip(c, s);
    }
    _terminal(c);
    if (f.night) {
      c.drawRect(view, Paint()..color = const Color(0xA80A1430));
      for (final (p, s, col) in _late) {
        c.drawCircle(p, s, Paint()..shader = ui.Gradient.radial(p, s, [col.withValues(alpha: .75), col.withValues(alpha: 0)]));
      }
    }
  }

  void _strip(Canvas c, Strip s) {
    final w = s.small ? 17.0 : 25.0, l = s.length;
    c.save();
    c.translate(s.a.dx, s.a.dy);
    c.rotate((s.b - s.a).direction);
    c.drawRRect(RRect.fromLTRBR(-10, -w / 2 - 2, l + 10, w / 2 + 2, const Radius.circular(2)), Paint()..color = const Color(0xFF8D8B85));
    c.drawRect(Rect.fromLTRB(-9, -w / 2, l + 9, w / 2), Paint()..color = f.ground == Ground.snow ? const Color(0xFF626A70) : const Color(0xFF4B4E52));
    // Where tyres have touched it is darker.
    for (final x in [l * .15, l * .85]) {
      c.drawOval(Rect.fromCenter(center: Offset(x, 0), width: l * .2, height: w * .5), Paint()..color = const Color(0x3A000000));
    }
    final white = Paint()..color = const Color(0xF2FFFFFF);
    for (final flip in const [false, true]) {
      c.save();
      if (flip) {
        c.translate(l, 0);
        c.rotate(math.pi);
      }
      final n = s.small ? 4 : 6;
      for (var i = 0; i < n; i++) {
        final y = -w / 2 + 2.4 + (w - 4.8) * (i + .5) / n;
        c.drawRect(Rect.fromCenter(center: Offset(3, y), width: 14, height: (w - 4.8) / n * .55), white);
      }
      if (!s.small) {
        for (final y in const [-5.0, 5.0]) {
          c.drawRect(Rect.fromCenter(center: Offset(l * .17, y), width: 12, height: 3), white);
        }
      }
      c.restore();
    }
    for (var x = 24.0; x < l - 26; x += 17) {
      c.drawRect(Rect.fromLTWH(x, -.8, 9, 1.6), white);
    }
    c.restore();
    if (!f.night) return;
    final u = (s.b - s.a) / l, side = Offset(-u.dy, u.dx) * (w / 2 + 1.5);
    for (var x = -6.0; x <= l + 6; x += 13) {
      for (final k in [side, -side]) {
        _late.add((s.a + u * x + k, 6, const Color(0xFFFFF0C2)));
      }
    }
    for (final (p, col) in [(s.a - u * 9, const Color(0xFF6CF08F)), (s.b + u * 9, const Color(0xFF6CF08F))]) {
      for (var k = -1; k <= 1; k++) {
        _late.add((p + side * (k * .7), 8, col));
      }
    }
  }

  void _pad(Canvas c, Strip s) {
    c.drawCircle(s.a, 23, Paint()..color = const Color(0xFF8D8B85));
    c.drawCircle(s.a, 21, Paint()..color = const Color(0xFF55595E));
    final white = Paint()..color = const Color(0xF2FFFFFF)..style = PaintingStyle.stroke..strokeWidth = 2.2;
    c.drawCircle(s.a, 17, white);
    for (final (a, b) in const [(Offset(-5, -8), Offset(-5, 8)), (Offset(5, -8), Offset(5, 8)), (Offset(-5, 0), Offset(5, 0))]) {
      c.drawLine(s.a + a, s.a + b, white);
    }
    if (f.night) {
      for (var i = 0; i < 12; i++) {
        _late.add((s.a + Offset.fromDirection(i * math.pi / 6, 22), 6, const Color(0xFF9BE8FF)));
      }
    }
  }

  void _terminal(Canvas c) {
    final q = f.terminal, wide = q.width > q.height, snow = f.ground == Ground.snow;
    c.drawRRect(RRect.fromRectAndRadius(q.shift(const Offset(5, 6)), const Radius.circular(8)), Paint()..color = const Color(0x4D000000));
    c.drawRRect(RRect.fromRectAndRadius(q, const Radius.circular(8)),
        Paint()
          ..shader = ui.Gradient.linear(q.topLeft, wide ? q.bottomLeft : q.topRight,
              snow ? const [Color(0xFFFFFFFF), Color(0xFFC9D6DE)] : const [Color(0xFFF2EFE7), Color(0xFFBFC6C9)]));
    final rib = Paint()..color = const Color(0x33405060)..strokeWidth = 1.2;
    for (var k = 9.0; k < (wide ? q.width : q.height) - 4; k += 9) {
      wide ? c.drawLine(q.topLeft + Offset(k, 1), q.bottomLeft + Offset(k, -1), rib) : c.drawLine(q.topLeft + Offset(1, k), q.topRight + Offset(-1, k), rib);
    }
    // A band of glass along the middle.
    final glass = wide ? Rect.fromLTRB(q.left + 8, q.center.dy - 3.4, q.right - 8, q.center.dy + 3.4) : Rect.fromLTRB(q.center.dx - 3.4, q.top + 8, q.center.dx + 3.4, q.bottom - 8);
    c.drawRRect(RRect.fromRectAndRadius(glass, const Radius.circular(3)), Paint()..color = const Color(0xFF6FB3CC));
    // The tower itself.
    final t = wide ? Offset(q.right - 15, q.top + 11) : Offset(q.right - 11, q.top + 15);
    c.drawCircle(t + const Offset(6, 8), 9.5, Paint()..color = const Color(0x55000000));
    c.drawCircle(t, 9.5, Paint()..color = const Color(0xFFE9ECEC));
    c.drawCircle(t, 7.4, Paint()..color = const Color(0xFF2E6F8C));
    c.drawCircle(t, 4.6, Paint()..color = const Color(0xFFF7F7F2));
    if (f.night) {
      for (var k = 10.0; k < (wide ? q.width : q.height); k += 14) {
        _late.add((wide ? Offset(q.left + k, q.center.dy) : Offset(q.center.dx, q.top + k), 14, const Color(0xFFFFDFA0)));
      }
      _late.add((t, 16, const Color(0xFF9BE8FF)));
    }
  }
}

/// One of the aircraft from above, with its shadow.
void paintMover(Canvas c, Mover m, {bool night = false}) {
  final s = offline.shapes[m.craft.shapes[m.look]] ?? offline.shapes['airliner']!;
  final k = m.craft.size / s.path.getBounds().longestSide * (.86 + .14 * m.height);
  final a = m.shown;
  void at(Offset p, void Function() f) {
    c.save();
    c.translate(p.dx, p.dy);
    c.rotate(m.nose + math.pi / 2);
    c.scale(k);
    f();
    c.restore();
  }

  at(m.pos + Offset(13, 18) * m.height + const Offset(1.5, 2), () => c.drawPath(s.path, Paint()..color = Color.fromRGBO(0, 0, 0, (.32 - .1 * m.height) * a)));
  at(m.pos, () {
    final b = s.path.getBounds(), col = _liveries[m.colour];
    c.drawPath(s.path, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.6 / k..strokeJoin = StrokeJoin.round..color = const Color(0xFF26323C).withValues(alpha: .8 * a));
    c.drawPath(s.path, Paint()
      ..shader = ui.Gradient.linear(b.centerLeft, b.centerRight, [
        Colors.white.withValues(alpha: a), const Color(0xFFF3F5F6).withValues(alpha: a), const Color(0xFFC3CCD3).withValues(alpha: a)
      ], const [0, .5, 1]));
    c.save();
    c.clipPath(s.path);
    final tail = Paint()..color = col.withValues(alpha: a);
    if (m.craft == Craft.small || m.craft == Craft.heli) {
      c.drawRect(Rect.fromLTRB(b.center.dx - b.width * .06, b.top, b.center.dx + b.width * .06, b.bottom), tail);
    } else {
      c.drawRect(Rect.fromLTRB(b.left, b.bottom - b.height * .2, b.right, b.bottom), tail);
      c.drawRect(Rect.fromLTRB(b.left, b.top, b.left + b.width * .05, b.bottom), tail);
      c.drawRect(Rect.fromLTRB(b.right - b.width * .05, b.top, b.right, b.bottom), tail);
    }
    c.restore();
    if (m.craft == Craft.heli) {
      final hub = Offset(b.center.dx, b.top + b.height * .36), l = b.height * .52;
      c.drawCircle(hub, l, Paint()..color = Colors.white.withValues(alpha: .16 * a));
      for (var i = 0; i < 4; i++) {
        final u = Offset.fromDirection(m.spin * 19 + i * math.pi / 2, l);
        c.drawLine(hub, hub + u, Paint()..color = const Color(0xFF1D262D).withValues(alpha: .75 * a)..strokeWidth = 1.9 / k);
      }
    }
  });
  final blink = (m.spin * 1.4) % 1 < .16;
  final u = Offset.fromDirection(m.nose), side = Offset(-u.dy, u.dx) * m.craft.size * .44;
  void lamp(Offset p, Color col, double r) => c.drawCircle(p, r, Paint()..shader = ui.Gradient.radial(p, r, [col.withValues(alpha: a), col.withValues(alpha: 0)]));
  if (night) {
    lamp(m.pos + side - u * m.craft.size * .08, const Color(0xFF55FF88), 5);
    lamp(m.pos - side - u * m.craft.size * .08, const Color(0xFFFF5A4A), 5);
    lamp(m.pos + u * m.craft.size * .6, const Color(0xFFFFF3C9), 13);
  }
  if (blink && m.height > 0) lamp(m.pos - u * m.craft.size * .42, Colors.white, night ? 9 : 6);
}

class _Scene extends CustomPainter {
  final Airfield f;
  const _Scene(this.f);
  @override
  void paint(Canvas c, Size z) {
    final k = math.max(z.width / 400, z.height / 330), mid = Offset(f.strips.first.a.dx * .3 + f.terminal.center.dx * .7, f.terminal.center.dy);
    c.save();
    c.clipRect(Offset.zero & z);
    c.translate(z.width / 2, z.height / 2);
    c.scale(k);
    c.translate(-mid.dx, -mid.dy);
    FieldPainter(f, Rect.fromCenter(center: mid, width: z.width / k + 2, height: z.height / k + 2)).paint(c);
    final s = f.strips.first, u = (s.b - s.a).direction;
    paintMover(c, Mover(Craft.jet, 0, f.goal % 6, s.a + (s.b - s.a) * .62, u)..height = .3, night: f.night);
    c.restore();
  }

  @override
  bool shouldRepaint(_Scene o) => o.f != f;
}

/// The picture on the card in the list of games.
class TowerArt extends CustomPainter {
  const TowerArt();
  @override
  void paint(Canvas c, Size z) => _Scene(airfields.first).paint(c, z);
  @override
  bool shouldRepaint(TowerArt o) => false;
}

class TowerScreen extends StatefulWidget {
  const TowerScreen({super.key});
  @override
  State<TowerScreen> createState() => _TowerScreenState();
}

class _TowerScreenState extends State<TowerScreen> {
  @override
  Widget build(BuildContext context) => Page2(_title, [
        Text(tr('Draw the way to the runway for every plane, and keep them apart.'), style: txt(16, c: pal.muted)),
        if ([for (var i = 0; i < airfields.length; i++) _stars(i)].every((s) => s > 0))
          Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(tr('Every sky is safe with you.'), style: txt(18, w: 700, c: pal.accent))),
        const SizedBox(height: 14),
        LayoutBuilder(builder: (_, b) {
          final n = b.maxWidth > 560 ? 3 : 2, w = (b.maxWidth - 12 * (n - 1)) / n;
          return Wrap(spacing: 12, runSpacing: 12, children: [
            for (final (i, f) in airfields.indexed) SizedBox(width: w, child: MergeSemantics(child: Semantics(container: true, enabled: i == 0 || _stars(i - 1) > 0, child: _card(i, f)))),
          ]);
        }),
      ], action: const SoundButton());

  Widget _card(int i, Airfield f) {
    final free = i == 0 || _stars(i - 1) > 0, a = offline.airport(f.airport);
    return Opacity(
        opacity: free ? 1 : .5,
        child: Material(
            color: pal.raised,
            borderRadius: BorderRadius.circular(20),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
                onTap: !free
                    ? null
                    : () async {
                        await play(TowerPlay(i));
                        if (mounted) setState(() {});
                      },
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  SizedBox(height: 118, child: RepaintBoundary(child: CustomPaint(painter: _Scene(f)))),
                  Padding(
                      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(a?.place ?? f.airport, maxLines: 1, overflow: TextOverflow.ellipsis, style: txt(17, w: 700)),
                        const SizedBox(height: 4),
                        if (free) StarRow(_stars(i)) else Icon(Icons.lock_outline_rounded, size: 20, color: pal.muted),
                      ])),
                ]))));
  }
}

class TowerPlay extends StatefulWidget {
  final int at;

  /// For the test pictures: so many seconds played by the helper.
  final double? still;
  const TowerPlay(this.at, {super.key, this.still});
  @override
  State<TowerPlay> createState() => _TowerPlayState();
}

class _TowerPlayState extends State<TowerPlay> with SingleTickerProviderStateMixin, WidgetsBindingObserver, QuietGame {
  late final Ticker ticker = createTicker(_tick);
  final frame = ValueNotifier(0);
  Tower? t;
  late Airfield f;
  Size size = Size.zero;
  double scale = 1;
  Rect view = Rect.zero;
  ui.Image? ground;
  Duration _before = Duration.zero;
  bool fast = false, paused = false;
  final Map<int, Mover> fingers = {};
  int _touches = 0, _calls = 0, _scares = 0, _opened = 0, _alarms = 0;
  double _loud = -1;

  Airfield get _of => airfields[widget.at];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.still == null) ticker.start();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s != AppLifecycleState.resumed && t?.state == Shift.going && widget.still == null) setState(() => paused = true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Sound.endLoops();
    ticker.dispose();
    frame.dispose();
    ground?.dispose();
    super.dispose();
  }

  void _tick(Duration now) {
    var dt = (now - _before).inMicroseconds / 1e6;
    _before = now;
    final x = t;
    if (x == null || paused || x.state != Shift.going) return;
    dt = math.min(dt, .1) * (fast ? 2 : .88);
    for (var k = (dt / .03).ceil(), n = k; k > 0; k--) {
      x.step(dt / n);
    }
    fingers.removeWhere((_, m) => m.state != Flying.air);
    _hear(x);
    if (x.state != Shift.going) {
      fingers.clear();
      if (x.state == Shift.won) {
        final d = _done();
        if (x.stars > _stars(widget.at)) d[_of.airport] = x.stars;
        store.games['tower'] = d;
        unawaited(store.save());
      }
      setState(() {});
    }
    frame.value++;
  }

  void _hear(Tower x) {
    if (x.touches > _touches) Sound.play('tyre', volume: .7, vary: .12, gap: 200);
    if (x.calls > _calls) Sound.play('call', volume: .7, vary: .04, gap: 400);
    if (x.scares > _scares || x.alarms > _alarms) Sound.play('alarm', gap: 900);
    if (x.opened > _opened) Sound.play('bell', volume: .7);
    _opened = x.opened;
    _alarms = x.alarms;
    _touches = x.touches;
    _calls = x.calls;
    _scares = x.scares;
    if (x.state == Shift.won) {
      Sound.endLoops();
      Sound.play('finish');
      return;
    }
    if (x.state == Shift.close) {
      Sound.endLoops();
      Sound.play('alarm', gap: 0);
      return;
    }
    if ((x.time - _loud).abs() < .2) return;
    _loud = x.time;
    int up(bool heli) => x.movers.where((m) => m.state == Flying.air && (m.craft == Craft.heli) == heli).length;
    Sound.loop('jet', up(false) == 0 ? .08 : math.min(.7, .22 + .1 * up(false)));
    Sound.loop('rotor', up(true) == 0 ? 0 : .5);
    Sound.loop('rain', f.rain ? .4 : 0);
    Sound.loop('wind', f.storms > 0 || f.ground == Ground.snow ? .3 : 0);
  }

  void _again() => setState(() {
        t = Tower(f, view);
        paused = false;
        _touches = _calls = _scares = _opened = _alarms = 0;
        _loud = -1;
      });

  /// Fits the field into the screen and draws the ground once.
  void _lay(Size z, double dpr) {
    if (z == size) return;
    size = z;
    final wide = z.width > z.height;
    f = wide ? _of.wide : _of;
    final w = wide ? 780.0 : 420.0, h = wide ? 420.0 : 780.0;
    scale = math.min(z.width / w, z.height / h);
    view = Rect.fromCenter(center: Offset(w / 2, h / 2), width: z.width / scale, height: z.height / scale);
    final k = math.min(scale * dpr, 4000 / math.max(view.width, view.height));
    final rec = ui.PictureRecorder(), c = Canvas(rec);
    c.scale(k);
    c.translate(-view.left, -view.top);
    FieldPainter(f, view).paint(c);
    final pic = rec.endRecording();
    ground?.dispose();
    ground = pic.toImageSync((view.width * k).ceil(), (view.height * k).ceil());
    pic.dispose();
    t = Tower(f, view, widget.still == null ? null : 5);
    if (widget.still case final s?) {
      for (var i = 0; i < s * 30 && t!.state == Shift.going; i++) {
        if (i % 45 == 0) t!.helper();
        t!.step(1 / 30);
      }
    }
  }

  Offset _in(Offset p) => (p - size.center(Offset.zero)) / scale + view.center;

  void _down(PointerDownEvent e) {
    if (paused || t == null || t!.state != Shift.going) return;
    final m = t!.at(_in(e.localPosition), math.max(34, 34 / scale));
    if (m == null) return;
    if (m.state == Flying.ready) {
      t!.depart(m);
      Sound.play('tick', pitch: 1.4);
      return;
    }
    t!.begin(m);
    fingers[e.pointer] = m;
    Sound.play('tick', volume: .5);
  }

  void _move(PointerMoveEvent e) {
    final m = fingers[e.pointer];
    if (m == null || t!.state != Shift.going) return;
    // Quick fingers leave gaps; they are filled, so that no strip is missed.
    final p = _in(e.localPosition), from = m.way.isEmpty ? m.pos : m.way.last, n = ((p - from).distance / 14).ceil();
    for (var i = 1; i <= n; i++) {
      if (t!.draw(m, from + (p - from) * (i / n))) {
        fingers.remove(e.pointer);
        if (m.to != null) Sound.play('tick', pitch: 1.4);
        break;
      }
    }
  }

  Widget _chip(Widget child) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: pal.surface.withValues(alpha: .9), borderRadius: BorderRadius.circular(16)),
      child: child);

  String get _hint => switch (widget.at) {
        0 => tr('Touch a plane and draw its way to one end of the runway.'),
        1 => tr('Tap a waiting plane. It takes off by itself as soon as its runway is free. Small planes may use the short runway.'),
        2 => tr('A red runway is not free. Touch a landing plane to send it around again.'),
        3 => tr('Ice! On a white runway planes need the whole length to stop.'),
        4 => tr('Two runways cross here. Use one at a time. Helicopters land on the round H.'),
        5 => tr('Birds and trucks can get onto a runway. Use another one until they are gone.'),
        7 => tr('Planes lose their way in the storm clouds. Lead them around.'),
        _ => tr('Two planes must never come too close.'),
      };

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: const Color(0xFF55704A),
      body: LayoutBuilder(builder: (context, b) {
        _lay(b.biggest, MediaQuery.devicePixelRatioOf(context));
        final x = t!;
        return Stack(fit: StackFit.expand, children: [
          Semantics(
              label: tr(_title),
              child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: _down,
                  onPointerMove: _move,
                  onPointerUp: (e) => fingers.remove(e.pointer),
                  onPointerCancel: (e) => fingers.remove(e.pointer),
                  child: CustomPaint(size: Size.infinite, painter: _SkyPainter(this)))),
          if (!paused && x.state == Shift.going)
            quietTop(context,
                frame: frame,
                title: offline.airport(_of.airport)?.place ?? '',
                start: () => x.time < 5,
                score: () => Semantics(
                    label: [tr('{0} of {1} have landed', [math.min(x.landed, f.goal), f.goal]), if (f.out > 0) tr('{0} of {1} have taken off', [x.departed, f.out])].join(', '),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.flight_land_rounded, size: 18, color: pal.accent),
                      const SizedBox(width: 6),
                      Text('${math.min(x.landed, f.goal)}/${f.goal}', textDirection: TextDirection.ltr, style: figure(16)),
                      if (f.out > 0) ...[
                        const SizedBox(width: 10),
                        Icon(Icons.flight_takeoff_rounded, size: 18, color: pal.accent),
                        const SizedBox(width: 6),
                        Text('${x.departed}/${f.out}', textDirection: TextDirection.ltr, style: figure(16)),
                      ],
                    ])),
                buttons: [
                  SquareButton(Icons.arrow_back_rounded, tr('Back'), () => Navigator.of(context).pop()),
                  SquareButton(Icons.pause_rounded, tr('Pause'), () {
                    Sound.endLoops();
                    setState(() {
                      paused = true;
                      hideMenu();
                    });
                  }),
                  SquareButton(fast ? Icons.fast_forward_rounded : Icons.play_arrow_rounded, fast ? tr('Normal speed') : tr('Faster'), () => setState(() => fast = !fast), on: fast),
                  const SoundButton(),
                ]),
          Positioned(
              left: 16,
              right: 16,
              bottom: 22 + MediaQuery.paddingOf(context).bottom,
              child: IgnorePointer(
                  child: ValueListenableBuilder(
                      valueListenable: frame,
                      builder: (_, __, ___) => x.state != Shift.going || x.time > 9 && (widget.at > 0 || x.landed > 0)
                          ? const SizedBox.shrink()
                          : Center(child: _chip(Text(_hint, textAlign: TextAlign.center, style: txt(16, w: 600))))))),
          if (paused && x.state == Shift.going)
            _over([
              Text(tr('Pause'), style: txt(26, w: 700)),
              const SizedBox(height: 16),
              BigButton('Go on', () => setState(() => paused = false), icon: Icons.play_arrow_rounded),
              const SizedBox(height: 10),
              BigButton('Start again', _again, quiet: true, icon: Icons.replay_rounded),
              const SizedBox(height: 10),
              BigButton('All airports', () => Navigator.of(context).pop(), quiet: true, icon: Icons.apps_rounded),
            ]),
          if (x.state != Shift.going) _end(x),
        ]);
      }));

  Widget _over(List<Widget> l) => ColoredBox(
      color: Colors.black.withValues(alpha: .45),
      child: SafeArea(
          child: Center(
              child: SingleChildScrollView(
                  padding: const EdgeInsets.all(18),
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 460),
                      child: Material(
                          color: pal.surface,
                          borderRadius: BorderRadius.circular(26),
                          child: Padding(
                              padding: const EdgeInsets.all(22),
                              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: l))))))));

  Widget _end(Tower x) {
    final won = x.state == Shift.won, next = widget.at + 1;
    return _over([
      if (won) ...[
        Center(child: StarRow(x.stars, size: 42)),
        const SizedBox(height: 12),
        Text(tr(f.out > 0 ? 'Every flight is safe.' : 'Everybody is safely on the ground.'), textAlign: TextAlign.center, style: txt(23, w: 700, h: 1.2)),
        const SizedBox(height: 8),
        Text(
            x.scares == 0
                ? tr('Nobody ever came too close. A perfect shift!')
                : tr('Planes came too close {0} times. Keep them farther apart for three stars.', [x.scares]),
            textAlign: TextAlign.center,
            style: txt(16, c: pal.muted)),
        const SizedBox(height: 18),
        if (next < airfields.length)
          BigButton(tr('Next: {0}', [offline.airport(airfields[next].airport)?.place ?? '']),
              () => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => TowerPlay(next))), icon: Icons.arrow_forward_rounded),
      ] else ...[
        Text(tr(x.onRunway ? 'The runway was not free!' : 'Too close!'), textAlign: TextAlign.center, style: txt(26, w: 700)),
        const SizedBox(height: 8),
        Text(tr(x.onRunway ? 'Everybody braked in time, and nobody is hurt. {0} of {1} had landed.' : 'Both pilots turned away in time, and nobody is hurt. {0} of {1} had landed.', [math.min(x.landed, f.goal), f.goal]),
            textAlign: TextAlign.center, style: txt(16, c: pal.muted)),
        const SizedBox(height: 18),
        BigButton('Try again', _again, icon: Icons.replay_rounded),
      ],
      const SizedBox(height: 10),
      if (won) ...[BigButton('Start again', _again, quiet: true, icon: Icons.replay_rounded), const SizedBox(height: 10)],
      BigButton('All airports', () => Navigator.of(context).pop(), quiet: true, icon: Icons.apps_rounded),
    ]);
  }
}

class _SkyPainter extends CustomPainter {
  final _TowerPlayState s;
  _SkyPainter(this.s) : super(repaint: s.frame);

  @override
  void paint(Canvas c, Size z) {
    final t = s.t!, f = s.f, g = s.ground!, v = s.view;
    c.drawImageRect(g, Rect.fromLTWH(0, 0, g.width.toDouble(), g.height.toDouble()), Offset.zero & z, Paint()..filterQuality = FilterQuality.medium);
    c.save();
    c.scale(s.scale);
    c.translate(-v.left, -v.top);
    if (f.airport == 'KEF') _aurora(c, v, t.time);
    _strips(c, t);
    // The strips that fit the plane under the finger.
    for (final m in s.fingers.values) {
      final a = .45 + .3 * math.sin(t.time * 6);
      for (final q in f.strips) {
        if (!t.fits(q, m.craft)) continue;
        final p = Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = const Color(0xFF7CF0A6).withValues(alpha: a);
        if (q.pad) {
          c.drawCircle(q.a, 27, p);
        } else {
          for (final e in [q.a, q.b]) {
            c.drawCircle(e, 22, p);
          }
        }
      }
    }
    for (final m in t.movers) {
      if (m.way.isEmpty || m.state != Flying.air) continue;
      final p = Path()..moveTo(m.pos.dx, m.pos.dy);
      for (final q in m.way) {
        p.lineTo(q.dx, q.dy);
      }
      final held = s.fingers.containsValue(m), col = m.to != null ? const Color(0xFF8CF5B0) : held ? Colors.white : const Color(0xFFFFE9A8);
      c.drawPath(p, Paint()..style = PaintingStyle.stroke..strokeWidth = 4.6..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round..color = const Color(0x50101820));
      for (final e in p.computeMetrics()) {
        for (var k = (t.time * 14) % 11; k < e.length; k += 11) {
          c.drawPath(e.extractPath(k, math.min(e.length, k + 6)), Paint()..style = PaintingStyle.stroke..strokeWidth = 2.5..strokeCap = StrokeCap.round..color = col);
        }
      }
    }
    for (final (p, a) in t.puffs) {
      final r = 3 + 12 * a, al = .6 * (1 - a / 1.1);
      c.drawCircle(p, r, Paint()..shader = ui.Gradient.radial(p, r, [Colors.white.withValues(alpha: al), Colors.white.withValues(alpha: 0)]));
    }
    final l = [...t.movers]..sort((a, b) => a.height.compareTo(b.height));
    for (final m in l) {
      if (m.warned) {
        final a = .5 + .4 * math.sin(t.time * 11);
        c.drawCircle(m.pos, m.craft.size * .72, Paint()..color = const Color(0xFFFF6A3D).withValues(alpha: a * .28));
        c.drawCircle(m.pos, m.craft.size * .72, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.6..color = const Color(0xFFFF6A3D).withValues(alpha: a));
      }
      if (m.state == Flying.ready) _wait(c, t, m);
      paintMover(c, m, night: f.night);
    }
    for (final b in t.blocks) {
      if (b.what != Danger.ice) _blockade(c, t, b);
    }
    if (t.met case (final a, final b)?) {
      c.drawCircle((a + b) / 2, 48, Paint()..style = PaintingStyle.stroke..strokeWidth = 4..color = const Color(0xFFFF6A3D));
    }
    for (final (i, p) in t.storms.indexed) {
      _cloud(c, p, Tower.stormSize, i, const Color(0xFF3A4453), .92);
      if ((t.time + i * 2.3) % 5 < .13) _cloud(c, p, Tower.stormSize * .7, i + 3, const Color(0xFFF4F0C8), .8);
    }
    // A few light clouds, high above everything, with their shadows.
    if (!f.night) {
      for (var i = 0; i < 3; i++) {
        final w = v.width + 260, x = v.left - 130 + (t.time * (5 + i * 1.6) + i * w / 3) % w, y = v.top + v.height * (.16 + .34 * i);
        _cloud(c, Offset(x, y), 44 + i * 8, i, Colors.white, f.rain ? .3 : .2);
      }
    }
    if (f.rain) _rain(c, v, t.time);
    if (f.ground == Ground.snow) _snow(c, v, t.time);
    // Who comes in next, and where.
    for (final (m, left) in t.coming) {
      final a = .55 + .45 * math.sin(left * 9), u = Offset.fromDirection(m.course), side = Offset(-u.dy, u.dx);
      final p = m.pos + u * 20;
      c.drawPath(
          Path()..addPolygon([p + u * 13, p - u * 8 + side * 11, p - u * 3, p - u * 8 - side * 11], true),
          Paint()..color = const Color(0xFFFFD24D).withValues(alpha: a));
    }
    c.restore();
  }

  /// Closed runways, ice, and the red light on a runway that is not free.
  void _strips(Canvas c, Tower t) {
    for (final s in _field.strips) {
      if (s.pad) continue;
      final l = s.length, w = s.small ? 17.0 : 25.0;
      c.save();
      c.translate(s.a.dx, s.a.dy);
      c.rotate((s.b - s.a).direction);
      final all = Rect.fromLTRB(-9, -w / 2, l + 9, w / 2);
      if (!t.isOpen(s)) {
        c.drawRect(all, Paint()..color = const Color(0x66101820));
        final x = Paint()..color = const Color(0xFFF2C14E)..strokeWidth = 4..strokeCap = StrokeCap.round;
        for (final k in const [.14, .5, .86]) {
          c.drawLine(Offset(l * k - 7, -7), Offset(l * k + 7, 7), x);
          c.drawLine(Offset(l * k - 7, 7), Offset(l * k + 7, -7), x);
        }
      }
      if (t.openedAt[s] case final at? when t.time - at < 3.5) {
        final a = .5 + .5 * math.sin((t.time - at) * 9);
        c.drawRRect(RRect.fromRectAndRadius(all.inflate(5), const Radius.circular(6)), Paint()..style = PaintingStyle.stroke..strokeWidth = 4..color = const Color(0xFF7CF0A6).withValues(alpha: a));
      }
      for (final b in t.blocks) {
        if (b.strip != s || b.what != Danger.ice) continue;
        final a = b.part;
        c.drawRRect(RRect.fromRectAndRadius(all.deflate(1), const Radius.circular(5)),
            Paint()..shader = ui.Gradient.linear(Offset(0, -w / 2), Offset(0, w / 2), [const Color(0xFFF4FBFF).withValues(alpha: .86 * a), const Color(0xFFA9DBF2).withValues(alpha: .8 * a), const Color(0xFFE9F7FF).withValues(alpha: .86 * a)], const [0, .5, 1]));
        for (var i = 0; i < 9; i++) {
          final p = Offset(l * (i + .5) / 9, (i % 3 - 1) * w * .27), r = 3.4 * (.5 + .5 * math.sin(t.time * 3 + i * 1.9).abs());
          final q = Paint()..color = Colors.white.withValues(alpha: a)..strokeWidth = 1.3;
          c.drawLine(p - Offset(r, 0), p + Offset(r, 0), q);
          c.drawLine(p - Offset(0, r), p + Offset(0, r), q);
        }
      }
      if (t.danger.contains(s)) {
        final a = .35 + .3 * math.sin(t.time * 12);
        c.drawRect(all, Paint()..color = const Color(0xFFE8321F).withValues(alpha: a));
        c.drawRRect(RRect.fromRectAndRadius(all.inflate(4), const Radius.circular(5)), Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = const Color(0xFFFF5A3D).withValues(alpha: a + .3));
      }
      c.restore();
    }
  }

  Airfield get _field => s.f;

  /// A plane that waits: a ring, and an arrow that shows where it wants to go.
  void _wait(Canvas c, Tower t, Mover m) {
    final a = .55 + .4 * math.sin(m.waits * 5), late = m.waits > 25;
    final col = m.cleared ? const Color(0xFF6CC8FF) : late ? const Color(0xFFFFB03A) : const Color(0xFF7CF0A6);
    c.drawCircle(m.pos, m.craft.size * .66, Paint()..color = col.withValues(alpha: .2 * a));
    c.drawCircle(m.pos, m.craft.size * .66, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.8..color = col.withValues(alpha: a));
    final (from, to) = Tower.ends(m.to!, m.fromB);
    final u = (to - from) / (to - from).distance, side = Offset(-u.dy, u.dx);
    for (var i = 0; i < 3; i++) {
      final p = from + u * (26.0 + 15 * i + (m.waits * 14) % 15);
      c.drawPath(Path()..moveTo((p - u * 5 + side * 6).dx, (p - u * 5 + side * 6).dy)..lineTo(p.dx, p.dy)..lineTo((p - u * 5 - side * 6).dx, (p - u * 5 - side * 6).dy),
          Paint()..style = PaintingStyle.stroke..strokeWidth = 3..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round..color = col.withValues(alpha: a));
    }
  }

  /// A truck or a flock of birds.
  void _blockade(Canvas c, Tower t, Block b) {
    final u = (b.strip.b - b.strip.a) / b.strip.length;
    var n = Offset(-u.dy, u.dx);
    final mid = _field.terminal.center - b.on;
    if (n.dx * mid.dx + n.dy * mid.dy < 0) n = -n;
    if (b.what == Danger.truck) {
      final out = b.t > Block.comes, p = b.on + n * (46 * (1 - b.part)) + (out ? Offset.zero : -u * (12 * (1 - b.part)));
      c.save();
      c.translate(p.dx, p.dy);
      c.rotate(b.part < 1 ? (out ? n.direction : (-n).direction) : u.direction);
      final alpha = (b.part * 4).clamp(0.0, 1.0);
      Paint fill(Color k) => Paint()..color = k.withValues(alpha: k.a * alpha);
      c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(-10, -4, 14, 9), const Radius.circular(3)), fill(const Color(0x55000000)));
      c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(-12, -6.5, 12, 6.5), const Radius.circular(3)), fill(const Color(0xFFF2B21E)));
      c.drawRRect(RRect.fromRectAndRadius(const Rect.fromLTRB(4, -5.5, 11, 5.5), const Radius.circular(2)), fill(const Color(0xFF35505E)));
      c.drawRect(const Rect.fromLTRB(-10, -4.5, 1, 4.5), fill(const Color(0xFFE09A12)));
      c.restore();
      if ((t.time * 2.4) % 1 < .5) {
        c.drawCircle(p, 15, Paint()..shader = ui.Gradient.radial(p, 15, [const Color(0xFFFF8A1E).withValues(alpha: .75 * alpha), const Color(0x00FF8A1E)]));
      }
      return;
    }
    // Birds sit on the runway, and fly up when somebody comes.
    final gone = b.t > Block.comes + b.stays, up = 1 - b.part;
    for (var i = 0; i < 9; i++) {
      final home = b.on + Offset(math.cos(i * 2.4) * (4 + i * 1.9), math.sin(i * 2.4) * (4 + i * 1.5));
      final p = home + (gone ? Offset(60, -80) : const Offset(-70, -60)) * up + Offset(math.sin(t.time * 2 + i) * 1.6, 0);
      final flap = up > .02 ? math.sin(t.time * 16 + i) * 3.4 : math.sin(t.time * 2.5 + i * 2) * .5 + 1.6, a = (1.25 - up).clamp(0.0, 1.0);
      c.drawCircle(p + Offset(1.5 + up * 9, 2 + up * 12), 2, Paint()..color = Color.fromRGBO(0, 0, 0, .25 * a));
      c.drawPath(
          Path()..moveTo(p.dx - 5.5, p.dy - flap)..quadraticBezierTo(p.dx - 2, p.dy - 1, p.dx, p.dy + 1)..quadraticBezierTo(p.dx + 2, p.dy - 1, p.dx + 5.5, p.dy - flap),
          Paint()..style = PaintingStyle.stroke..strokeWidth = 2.6..strokeCap = StrokeCap.round..color = const Color(0xFFFFFFFF).withValues(alpha: a));
      c.drawCircle(p + const Offset(0, .5), 1.7, Paint()..color = const Color(0xFF3B4650).withValues(alpha: a));
    }
  }

  void _cloud(Canvas c, Offset p, double r, int seed, Color col, double alpha) {
    for (var i = 0; i < 7; i++) {
      final a = i * 2.4 + seed, q = p + Offset(math.cos(a) * r * .62, math.sin(a) * r * .34), s = r * (.62 + .2 * math.sin(i * 1.7 + seed));
      c.drawCircle(q, s, Paint()..shader = ui.Gradient.radial(q, s, [col.withValues(alpha: alpha * .6), col.withValues(alpha: alpha * .42), col.withValues(alpha: 0)], const [0, .55, 1]));
    }
  }

  void _rain(Canvas c, Rect v, double t) {
    final p = Paint()..color = const Color(0x66DDE8F0)..strokeWidth = 1.1;
    for (var i = 0; i < 90; i++) {
      final x = v.left + (i * 73.7 + t * 60) % v.width, y = v.top + (i * 131.3 + t * (520 + i % 5 * 40)) % v.height;
      c.drawLine(Offset(x, y), Offset(x - 2.5, y + 13), p);
    }
    c.drawRect(v, Paint()..color = const Color(0x24304050));
  }

  void _snow(Canvas c, Rect v, double t) {
    final p = Paint()..color = const Color(0xD9FFFFFF);
    for (var i = 0; i < 80; i++) {
      final x = v.left + (i * 91.7 + 14 * math.sin(t * .8 + i) + t * 9) % v.width, y = v.top + (i * 57.3 + t * (24 + i % 4 * 9)) % v.height;
      c.drawCircle(Offset(x, y), 1.1 + i % 3 * .55, p);
    }
  }

  /// Northern lights over Iceland.
  void _aurora(Canvas c, Rect v, double t) {
    for (var k = 0; k < 3; k++) {
      final p = Path(), y0 = v.top + v.height * (.12 + .3 * k);
      double wave(double x) => y0 + 34 * math.sin(x / 95 + t * .22 + k * 2) + 16 * math.sin(x / 41 - t * .3);
      p.moveTo(v.left, wave(v.left));
      for (var x = v.left; x <= v.right + 10; x += 14) {
        p.lineTo(x, wave(x));
      }
      for (var x = v.right + 10; x >= v.left - 4; x -= 14) {
        p.lineTo(x, wave(x) + 95);
      }
      c.drawPath(p, Paint()
        ..shader = ui.Gradient.linear(Offset(0, y0 - 40), Offset(0, y0 + 130),
            [const Color(0x005CF0B0), (k.isEven ? const Color(0xFF5CF0B0) : const Color(0xFF63C7F2)).withValues(alpha: .26), const Color(0x005CF0B0)], const [0, .4, 1]));
    }
  }

  @override
  bool shouldRepaint(_SkyPainter o) => true;
}
