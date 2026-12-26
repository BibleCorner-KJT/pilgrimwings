// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;
import 'dart:ui';

/// What flies in the Control Tower game: its size, speed and drawings.
enum Craft {
  small(33, 25, ['c172', 'pc12', 'pa34', 'be20']),
  jet(46, 35, ['a320', 'b738', 'e190', 'a321']),
  heavy(62, 31, ['a359', 'b77w', 'b789', 'a380']),
  heli(34, 23, ['ec35', 'h225']);

  final double size, speed;
  final List<String> shapes;
  const Craft(this.size, this.speed, this.shapes);
}

/// A strip, or a round place for helicopters when both ends are the same.
class Strip {
  final Offset a, b;
  final bool small;
  const Strip(this.a, this.b, {this.small = false});
  const Strip.pad(this.a)
      : b = a,
        small = false;
  bool get pad => a == b;
  double get length => (b - a).distance;
  bool takes(Craft c) => pad ? c == Craft.heli : c != Craft.heli && (!small || c == Craft.small);
}

enum Ground { green, sea, desert, snow }

class Airfield {
  final String airport;
  final Ground ground;
  final List<Strip> strips;

  /// The terminal, and where planes roll to in front of it.
  final Rect terminal;
  final int goal;

  /// Seconds between two planes, at the start and at the end.
  final double slow, fast;

  /// How often each kind comes: small, jet, heavy, helicopter.
  final List<int> mix;
  final bool night, rain;
  final int storms;
  const Airfield(this.airport, this.ground, this.strips, this.terminal, this.goal, this.slow, this.fast, this.mix,
      {this.night = false, this.rain = false, this.storms = 0});

  /// The same place for a wide screen.
  Airfield get wide {
    Offset t(Offset p) => Offset(p.dy, p.dx);
    return Airfield(airport, ground, [for (final s in strips) s.pad ? Strip.pad(t(s.a)) : Strip(t(s.a), t(s.b), small: s.small)],
        Rect.fromLTRB(terminal.top, terminal.left, terminal.bottom, terminal.right), goal, slow, fast, mix,
        night: night, rain: rain, storms: storms);
  }
}

/// Every place, drawn on a field of 420 by 780. They are inspired by the real
/// ones and are no maps of them.
const airfields = [
  Airfield('BEY', Ground.sea, [Strip(Offset(150, 520), Offset(250, 260))], Rect.fromLTWH(282, 360, 40, 130), 6, 11, 7, [0, 1, 0, 0]),
  Airfield('ATH', Ground.green, [Strip(Offset(125, 540), Offset(125, 250)), Strip(Offset(305, 520), Offset(305, 360), small: true)],
      Rect.fromLTWH(192, 330, 46, 150), 9, 9, 5.5, [2, 3, 0, 0]),
  Airfield('CAI', Ground.desert, [Strip(Offset(90, 330), Offset(330, 270)), Strip(Offset(90, 470), Offset(330, 530))],
      Rect.fromLTWH(140, 378, 140, 42), 11, 8.5, 5, [0, 3, 2, 0]),
  Airfield('YUL', Ground.snow, [Strip(Offset(110, 560), Offset(230, 260)), Strip(Offset(310, 520), Offset(345, 380), small: true)],
      Rect.fromLTWH(232, 420, 44, 130), 12, 8.5, 4.8, [3, 3, 1, 0]),
  Airfield('SYD', Ground.sea, [Strip(Offset(190, 540), Offset(160, 250)), Strip.pad(Offset(325, 250))], Rect.fromLTWH(240, 350, 44, 140), 13, 8,
      4.8, [0, 3, 1, 2]),
  Airfield('LHR', Ground.green, [Strip(Offset(75, 290), Offset(345, 290)), Strip(Offset(345, 500), Offset(75, 500))],
      Rect.fromLTWH(120, 372, 180, 46), 16, 7, 3.9, [0, 4, 3, 0],
      rain: true),
  Airfield('KEF', Ground.snow,
      [Strip(Offset(130, 540), Offset(130, 260)), Strip(Offset(300, 330), Offset(345, 480), small: true), Strip.pad(Offset(300, 590))],
      Rect.fromLTWH(196, 350, 44, 130), 16, 7, 4, [3, 3, 1, 2],
      night: true),
  Airfield('JFK', Ground.sea, [Strip(Offset(80, 300), Offset(330, 240)), Strip(Offset(330, 560), Offset(90, 510)), Strip.pad(Offset(345, 400))],
      Rect.fromLTWH(130, 372, 150, 48), 20, 6.5, 3.6, [0, 4, 3, 2],
      night: true, storms: 2),
];

enum Flying { air, landing, taxi, gone }

class Mover {
  final Craft craft;
  final int look, colour;
  Offset pos;

  /// Where it flies, and where its nose points while it turns.
  double course, nose;
  Flying state = Flying.air;

  /// The way that was drawn, its next point first.
  List<Offset> way = [];
  Strip? to;
  bool fromB = false, warned = false, inside = false;

  /// 1 in the air, 0 on the ground; how far along the strip; how visible.
  double height = 1, along = 0, shown = 1, spin = 0;
  Mover(this.craft, this.look, this.colour, this.pos, this.course) : nose = course;

  double get reach => craft.size * .33;
}

enum Shift { going, won, close }

/// The sky above one airfield.
class Tower {
  final Airfield f;
  final Rect sky;
  final math.Random _r;
  final List<Mover> movers = [];

  /// Planes that will come in: where, how, and in how many seconds.
  final List<(Mover, double)> coming = [];
  final List<(Offset, double)> puffs = [];
  final List<Offset> storms = [];
  final Set<(Mover, Mover)> near = {};
  double time = 0, _next = 1;
  int landed = 0, scares = 0, touches = 0, calls = 0;
  Shift state = Shift.going;
  (Mover, Mover)? met;

  Tower(this.f, this.sky, [int? seed]) : _r = math.Random(seed) {
    for (var i = 0; i < f.storms; i++) {
      storms.add(Offset(sky.left + sky.width * (.2 + .6 * _r.nextDouble()), sky.top + sky.height * (i + .3) / f.storms));
    }
  }

  static const stormSize = 44.0;
  int get stars => state != Shift.won ? 0 : scares == 0 ? 3 : scares < 3 ? 2 : 1;

  /// Where a strip begins for one that lands there from [fromB].
  static (Offset, Offset) ends(Strip s, bool fromB) => fromB ? (s.b, s.a) : (s.a, s.b);

  void _call() {
    var n = _r.nextInt(f.mix.fold(0, (a, b) => a + b)), k = 0;
    while (n >= f.mix[k]) {
      n -= f.mix[k++];
    }
    final c = Craft.values[k];
    Offset best = Offset.zero;
    var room = -1.0;
    // Of a few places at the edge, the one with the most room around it.
    for (var i = 0; i < 6; i++) {
      final side = _r.nextInt(4), t = .15 + .7 * _r.nextDouble();
      final p = switch (side) {
        0 => Offset(sky.left + sky.width * t, sky.top),
        1 => Offset(sky.right, sky.top + sky.height * t),
        2 => Offset(sky.left + sky.width * t, sky.bottom),
        _ => Offset(sky.left, sky.top + sky.height * t),
      };
      var d = 1e9;
      for (final m in [...movers, for (final x in coming) x.$1]) {
        if (m.state == Flying.air) d = math.min(d, (m.pos - p).distance);
      }
      if (d > room) {
        room = d;
        best = p;
      }
    }
    final aim = sky.center + Offset((_r.nextDouble() - .5) * sky.width * .5, (_r.nextDouble() - .5) * sky.height * .5);
    final m = Mover(c, _r.nextInt(c.shapes.length), _r.nextInt(6), best, (aim - best).direction);
    coming.add((m, 2.4));
    calls++;
  }

  /// The one under the finger.
  Mover? at(Offset p, double within) {
    Mover? best;
    var d = within;
    for (final m in movers) {
      if (m.state != Flying.air) continue;
      final x = (m.pos - p).distance;
      if (x < d) {
        d = x;
        best = m;
      }
    }
    return best;
  }

  void begin(Mover m) {
    m.way = [];
    m.to = null;
  }

  /// Adds to the way of [m]. True once it leads to a strip that fits.
  bool draw(Mover m, Offset p) {
    if (m.state != Flying.air || m.to != null) return true;
    final last = m.way.isEmpty ? m.pos : m.way.last;
    if ((p - last).distance < 5) return false;
    for (final s in f.strips) {
      if (!s.takes(m.craft)) continue;
      for (final b in s.pad ? const [false] : const [false, true]) {
        final (start, end) = ends(s, b);
        final hit = (p - start).distance < (s.pad ? 24 : 25);
        if (!hit) continue;
        if (!s.pad) {
          final u = end - start, v = p - last;
          if ((u.dx * v.dx + u.dy * v.dy) / u.distance / v.distance < -.2) continue;
        }
        m.way.add(start);
        m.to = s;
        m.fromB = b;
        return true;
      }
    }
    m.way.add(p);
    return false;
  }

  static double _turn(double from, double to, double most) {
    var d = (to - from) % (2 * math.pi);
    if (d > math.pi) d -= 2 * math.pi;
    return from + d.clamp(-most, most);
  }

  void step(double dt) {
    if (state != Shift.going) return;
    time += dt;
    _next -= dt;
    final up = [for (final m in movers) if (m.state == Flying.air) m].length + coming.length;
    if (_next <= 0 || up == 0 && _next > 2.5) {
      if (landed + up < f.goal + 3 && up < 9) _call();
      final k = (landed / f.goal).clamp(0.0, 1.0);
      _next = (f.slow + (f.fast - f.slow) * k) * (.85 + .3 * _r.nextDouble());
    }
    for (var i = coming.length - 1; i >= 0; i--) {
      final (m, t) = coming[i];
      if (t - dt > 0) {
        coming[i] = (m, t - dt);
      } else {
        coming.removeAt(i);
        movers.add(m);
      }
    }
    for (var i = 0; i < storms.length; i++) {
      var p = storms[i] + Offset(7, i.isEven ? 3 : -3) * dt;
      if (p.dx > sky.right + 60) p = Offset(sky.left - 60, sky.top + sky.height * (.2 + .6 * _r.nextDouble()));
      storms[i] = p;
    }
    for (var i = puffs.length - 1; i >= 0; i--) {
      final (p, t) = puffs[i];
      t + dt > 1.1 ? puffs.removeAt(i) : puffs[i] = (p, t + dt);
    }
    for (final m in movers) {
      switch (m.state) {
        case Flying.air:
          _fly(m, dt);
        case Flying.landing:
          _land(m, dt);
        case Flying.taxi:
          _roll(m, dt);
        case Flying.gone:
      }
    }
    movers.removeWhere((m) => m.state == Flying.gone);
    _watch();
    if (landed >= f.goal && state == Shift.going) state = Shift.won;
  }

  void _fly(Mover m, double dt) {
    var go = m.craft.speed * dt;
    m.spin += dt;
    if (!m.inside && sky.deflate(12).contains(m.pos)) m.inside = true;
    for (final s in storms) {
      // Nobody sees the drawn way inside a storm.
      if ((m.pos - s).distance < stormSize * .8 && m.way.isNotEmpty) begin(m);
    }
    while (go > 0 && m.way.isNotEmpty) {
      final v = m.way.first - m.pos, d = v.distance;
      if (d > .01) m.course = v.direction;
      if (d > go) {
        m.pos += v / d * go;
        go = 0;
      } else {
        m.pos = m.way.removeAt(0);
        go -= d;
      }
    }
    if (m.way.isEmpty && m.to != null) {
      m.state = Flying.landing;
      final (a, b) = ends(m.to!, m.fromB);
      if (!m.to!.pad) m.course = (b - a).direction;
      return;
    }
    if (go > 0) {
      // Nobody leaves the sky: at its edge everybody turns back.
      final room = sky.deflate(26);
      if (m.inside && !room.contains(m.pos)) {
        final back = (sky.center - m.pos).direction;
        m.course = _turn(m.course, back, 1.5 * dt);
      }
      m.pos += Offset.fromDirection(m.course, go);
      if (m.inside) m.pos = Offset(m.pos.dx.clamp(sky.left + 4, sky.right - 4), m.pos.dy.clamp(sky.top + 4, sky.bottom - 4));
    }
    var left = double.infinity;
    if (m.to != null) {
      left = 0;
      var p = m.pos;
      for (final q in m.way) {
        left += (q - p).distance;
        p = q;
      }
    }
    m.height = left > 130 ? 1 : .32 + .68 * left / 130;
    m.nose = _turn(m.nose, m.course, 4 * dt);
  }

  void _land(Mover m, double dt) {
    final s = m.to!;
    m.spin += dt;
    m.nose = _turn(m.nose, m.course, 5 * dt);
    if (s.pad) {
      final was = m.height;
      m.height = math.max(0, m.height - dt * .4);
      if (was > 0 && m.height == 0) {
        landed++;
        touches++;
      }
      if (m.height == 0) {
        m.along += dt;
        if (m.along > 1.6) m.shown = (m.shown - dt).clamp(0, 1);
        if (m.shown == 0) m.state = Flying.gone;
      }
      return;
    }
    final (a, b) = ends(s, m.fromB);
    final k = m.along / s.length, was = m.height;
    m.along += m.craft.speed * 1.25 * (k < .2 ? 1 : math.max(.28, 1 - (k - .2) * 1.45)) * dt;
    m.pos = a + (b - a) * (m.along / s.length);
    m.height = math.max(0, .32 * (1 - k / .17));
    if (was > 0 && m.height == 0) {
      landed++;
      touches++;
      final side = Offset.fromDirection(m.course + math.pi / 2, m.craft.size * .1);
      puffs
        ..add((m.pos + side, 0))
        ..add((m.pos - side, 0));
    }
    if (k > .8) {
      m.state = Flying.taxi;
      m.way = [apron(m.pos), gateFor(m)];
    }
  }

  /// Where the taxiway from [p] reaches the apron.
  Offset apron(Offset p) {
    final r = f.terminal.inflate(24);
    return Offset(p.dx.clamp(r.left, r.right), p.dy.clamp(r.top, r.bottom));
  }

  Offset gateFor(Mover m) {
    final r = f.terminal.inflate(15), p = apron(m.pos);
    return r.width > r.height
        ? Offset(r.left + r.width * (.15 + .7 * ((m.look * 3 + m.colour) % 7) / 6), p.dy < r.center.dy ? r.top : r.bottom)
        : Offset(p.dx < r.center.dx ? r.left : r.right, r.top + r.height * (.15 + .7 * ((m.look * 3 + m.colour) % 7) / 6));
  }

  void _roll(Mover m, double dt) {
    var go = 17 * dt;
    while (go > 0 && m.way.isNotEmpty) {
      final v = m.way.first - m.pos, d = v.distance;
      if (d > .01) m.course = v.direction;
      if (d > go) {
        m.pos += v / d * go;
        go = 0;
      } else {
        m.pos = m.way.removeAt(0);
        go -= d;
      }
    }
    m.nose = _turn(m.nose, m.course, 2.6 * dt);
    if (m.way.length < 2 && (m.way.isEmpty || (m.way.first - m.pos).distance < 14)) m.shown = (m.shown - dt * .9).clamp(0, 1);
    if (m.shown == 0) m.state = Flying.gone;
  }

  void _watch() {
    final l = [for (final m in movers) if (m.state == Flying.air && m.inside) m], now = <(Mover, Mover)>{};
    for (final m in movers) {
      m.warned = false;
    }
    for (var i = 0; i < l.length; i++) {
      for (var j = i + 1; j < l.length; j++) {
        final d = (l[i].pos - l[j].pos).distance, r = l[i].reach + l[j].reach;
        if (d < r) {
          state = Shift.close;
          met = (l[i], l[j]);
        }
        if (d > r + 26) continue;
        now.add((l[i], l[j]));
        l[i].warned = l[j].warned = true;
        if (!near.contains((l[i], l[j]))) scares++;
      }
    }
    near
      ..clear()
      ..addAll(now);
  }

  /// Plays by itself, for the tests and for the pictures: everybody gets a
  /// way as soon as a strip will be free.
  void helper() {
    final free = <Strip, double>{};
    double left(Mover m) {
      var d = 0.0, p = m.pos;
      for (final q in m.way) {
        d += (q - p).distance;
        p = q;
      }
      return d / m.craft.speed;
    }

    for (final m in movers) {
      if (m.to != null && m.state == Flying.air) free[m.to!] = math.max(free[m.to!] ?? 0, left(m));
    }
    for (final m in movers) {
      if (m.state != Flying.air || m.to != null || !m.inside) continue;
      (double, Strip, bool, List<Offset>)? best;
      for (final s in f.strips) {
        if (!s.takes(m.craft)) continue;
        for (final b in s.pad ? const [false] : const [false, true]) {
          final (a, e) = ends(s, b);
          final before = s.pad ? a : a - (e - a) / s.length * 62;
          final t = ((before - m.pos).distance + (a - before).distance) / m.craft.speed;
          if (t < (free[s] ?? -9) + 4.5) continue;
          if (best == null || t < best.$1) best = (t, s, b, s.pad ? [a] : [before, a]);
        }
      }
      if (best == null) continue;
      final (t, s, b, w) = best;
      m
        ..way = w
        ..to = s
        ..fromB = b;
      free[s] = t;
    }
  }
}
