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

  /// How many planes must have landed before this one is opened.
  final int opens;
  const Strip(this.a, this.b, {this.small = false, this.opens = 0});
  const Strip.pad(this.a)
      : b = a,
        small = false,
        opens = 0;
  bool get pad => a == b;
  double get length => (b - a).distance;

  /// Whether two strips cross each other.
  bool crosses(Strip o) {
    if (pad || o.pad || identical(this, o)) return false;
    double side(Offset p, Offset q, Offset r) => (q.dx - p.dx) * (r.dy - p.dy) - (q.dy - p.dy) * (r.dx - p.dx);
    return side(a, b, o.a) * side(a, b, o.b) < 0 && side(o.a, o.b, a) * side(o.a, o.b, b) < 0;
  }

  bool takes(Craft c) => pad ? c == Craft.heli : c != Craft.heli && (!small || c == Craft.small);
}

enum Ground { green, sea, desert, snow }

/// What can lie on a runway for a while.
enum Danger { truck, birds, ice }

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

  /// How many planes have to take off, and what may get onto the runways.
  final int out;
  final List<Danger> dangers;
  const Airfield(this.airport, this.ground, this.strips, this.terminal, this.goal, this.slow, this.fast, this.mix,
      {this.night = false, this.rain = false, this.storms = 0, this.out = 0, this.dangers = const []});

  /// The same place for a wide screen.
  Airfield get wide {
    Offset t(Offset p) => Offset(p.dy, p.dx);
    return Airfield(airport, ground, [for (final s in strips) s.pad ? Strip.pad(t(s.a)) : Strip(t(s.a), t(s.b), small: s.small, opens: s.opens)],
        Rect.fromLTRB(terminal.top, terminal.left, terminal.bottom, terminal.right), goal, slow, fast, mix,
        night: night, rain: rain, storms: storms, out: out, dangers: dangers);
  }
}

/// Every place, drawn on a field of 420 by 780. They are inspired by the real
/// ones and are no maps of them.
const airfields = [
  Airfield('BEY', Ground.sea, [Strip(Offset(150, 520), Offset(250, 260)), Strip(Offset(108, 480), Offset(108, 262), opens: 3)],
      Rect.fromLTWH(282, 360, 40, 130), 6, 13.4, 9.1, [0, 1, 0, 0]),
  Airfield('ATH', Ground.green,
      [Strip(Offset(125, 540), Offset(125, 250)), Strip(Offset(300, 520), Offset(300, 360), small: true), Strip(Offset(366, 560), Offset(366, 270), opens: 4)],
      Rect.fromLTWH(192, 330, 46, 150), 8, 11.6, 7.8, [2, 3, 0, 0],
      out: 3),
  Airfield('CAI', Ground.desert,
      [Strip(Offset(90, 330), Offset(330, 270)), Strip(Offset(90, 470), Offset(330, 530)), Strip(Offset(84, 580), Offset(322, 640), opens: 4)],
      Rect.fromLTWH(140, 378, 140, 42), 9, 11, 7.3, [0, 3, 2, 0],
      out: 4, dangers: [Danger.truck]),
  Airfield('YUL', Ground.snow,
      [Strip(Offset(120, 560), Offset(230, 260)), Strip(Offset(316, 520), Offset(350, 380), small: true), Strip(Offset(52, 520), Offset(158, 232), opens: 4)],
      Rect.fromLTWH(232, 420, 44, 130), 10, 11, 7, [3, 3, 1, 0],
      out: 4, dangers: [Danger.ice]),
  Airfield('SYD', Ground.sea,
      [Strip(Offset(196, 570), Offset(168, 240)), Strip.pad(Offset(350, 250)), Strip(Offset(112, 330), Offset(300, 304), opens: 5), Strip(Offset(122, 640), Offset(108, 400), opens: 2)],
      Rect.fromLTWH(246, 376, 44, 140), 10, 11, 7.8, [0, 3, 1, 2],
      out: 4),
  Airfield('LHR', Ground.green,
      [Strip(Offset(75, 290), Offset(345, 290)), Strip(Offset(345, 500), Offset(75, 500)), Strip(Offset(95, 190), Offset(325, 190), opens: 5)],
      Rect.fromLTWH(120, 372, 180, 46), 13, 9.3, 5.9, [0, 4, 3, 0],
      rain: true, out: 6, dangers: [Danger.birds, Danger.truck]),
  Airfield('KEF', Ground.snow, [
    Strip(Offset(130, 560), Offset(130, 230)), Strip(Offset(300, 340), Offset(345, 490), small: true), Strip.pad(Offset(300, 600)),
    Strip(Offset(70, 306), Offset(330, 246), opens: 4),
  ], Rect.fromLTWH(196, 360, 44, 130), 12, 9.5, 6.1, [3, 3, 1, 2],
      night: true, out: 5, dangers: [Danger.ice, Danger.truck]),
  Airfield('JFK', Ground.sea, [
    Strip(Offset(100, 306), Offset(330, 246)), Strip(Offset(330, 560), Offset(104, 510)), Strip.pad(Offset(350, 400)),
    Strip(Offset(100, 206), Offset(326, 148), opens: 4), Strip(Offset(110, 612), Offset(326, 660), opens: 8),
  ], Rect.fromLTWH(130, 372, 150, 48), 15, 8.8, 5.5, [0, 4, 3, 2],
      night: true, storms: 2, out: 8, dangers: [Danger.birds, Danger.truck]),
];

/// On the way in: [air], [landing], [taxi]. On the way out: [out] of the gate,
/// [ready] beside the runway, [takeoff], [climb].
enum Flying { air, landing, taxi, out, ready, takeoff, climb, gone }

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

  /// On ice it takes the whole runway to stop.
  bool slides = false;

  /// Seconds that it has been waiting for its take-off.
  double waits = 0;

  /// It may go, and does so by itself as soon as its runway is free.
  bool cleared = false;

  /// 1 in the air, 0 on the ground; how far along the strip; how visible.
  double height = 1, along = 0, shown = 1, spin = 0;
  Mover(this.craft, this.look, this.colour, this.pos, this.course) : nose = course;

  double get reach => craft.size * .3;
}

enum Shift { going, won, close }

/// Something on a runway: it comes, stays and goes again.
class Block {
  final Danger what;
  final Strip strip;
  final double where, stays;
  double t = 0;
  bool met = false;
  Block(this.what, this.strip, this.where, this.stays);
  static const comes = 3.2;
  bool get there => t > comes - .6 && t < comes + stays;
  bool get over => t > 2 * comes + stays;

  /// How far it has come, from 0 beside the runway to 1 on it.
  double get part => (t < comes ? t / comes : 1 - (t - comes - stays) / comes).clamp(0.0, 1.0);
  Offset get on => Offset.lerp(strip.a, strip.b, where)!;
}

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
  double time = 0, _next = 1, _nextOut = 7, _nextBlock = 26;
  int landed = 0, departed = 0, scares = 0, touches = 0, calls = 0, opened = 0, alarms = 0;
  Shift state = Shift.going;
  (Offset, Offset)? met;

  /// The round ended on a runway, not in the air.
  bool onRunway = false;
  final List<Block> blocks = [];

  /// Runways to which a plane is coming although they are not free.
  final Set<Strip> danger = {};

  /// When each runway was opened, to greet it with a light.
  final Map<Strip, double> openedAt = {};
  bool isOpen(Strip s) => landed >= s.opens;
  bool fits(Strip s, Craft c) => isOpen(s) && s.takes(c);

  Tower(this.f, this.sky, [int? seed]) : _r = math.Random(seed) {
    for (var i = 0; i < f.storms; i++) {
      storms.add(Offset(sky.left + sky.width * (.2 + .6 * _r.nextDouble()), sky.top + sky.height * (i + .3) / f.storms));
    }
  }

  static const stormSize = 44.0;
  int get stars => state != Shift.won ? 0 : scares == 0 ? 3 : scares < 4 ? 2 : 1;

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

  /// The one under the finger. A plane that has not touched the ground yet
  /// can still be sent around.
  Mover? at(Offset p, double within) {
    Mover? best;
    var d = within;
    for (final m in movers) {
      if (m.state != Flying.air && m.state != Flying.ready && !(m.state == Flying.landing && m.height > .02)) continue;
      final x = (m.pos - p).distance;
      if (x < d) {
        d = x;
        best = m;
      }
    }
    return best;
  }

  void begin(Mover m) {
    if (m.state == Flying.landing) {
      m.state = Flying.air;
      m.along = 0;
    }
    m.way = [];
    m.to = null;
  }

  // --- Planes that leave ---

  /// Across a strip, towards the terminal.
  Offset _towards(Strip s) {
    final u = (s.b - s.a) / s.length, n = Offset(-u.dy, u.dx), t = f.terminal.center - (s.a + s.b) / 2;
    return n.dx * t.dx + n.dy * t.dy < 0 ? -n : n;
  }

  static const beside = 37.0;

  /// Where a plane waits for its take-off from this end.
  Offset holdAt(Strip s, bool fromB) => ends(s, fromB).$1 + _towards(s) * beside;

  /// Where the way to it leaves the taxiway.
  Offset turnAt(Strip s, bool fromB) {
    final (a, b) = ends(s, fromB);
    return a + (b - a) * .2 + _towards(s) * beside;
  }

  void _leave() {
    final fit = <(Craft, Strip, bool)>[
      for (final s in f.strips)
        if (!s.pad && isOpen(s))
          for (final b in const [false, true])
            if (!movers.any((m) => m.to == s && m.fromB == b && (m.state == Flying.out || m.state == Flying.ready)))
              for (final c in Craft.values)
                if (f.mix[c.index] > 0 && s.takes(c)) (c, s, b)
    ];
    if (fit.isEmpty) return;
    final (c, s, b) = fit[_r.nextInt(fit.length)];
    final turn = turnAt(s, b);
    final m = Mover(c, _r.nextInt(c.shapes.length), _r.nextInt(6), Offset.zero, 0);
    m
      ..pos = apron(turn)
      ..pos = gateFor(m)
      ..state = Flying.out
      ..height = 0
      ..shown = 0
      ..to = s
      ..fromB = b
      ..way = [apron(turn), turn, holdAt(s, b)];
    m.course = m.nose = (m.way.first - m.pos).distance < 1 ? 0 : (m.way.first - m.pos).direction;
    movers.add(m);
  }

  /// Whether a plane may roll now without meeting anybody.
  bool free(Strip s, [Mover? but]) =>
      !blocks.any((b) => b.strip == s && b.what != Danger.ice) &&
      !movers.any((o) => o != but && o.to != null && (o.to == s || o.to!.crosses(s)) && (_rolls(o) || o.state == Flying.air && _until(o) < 9));

  /// Lets a waiting plane go: at once, or as soon as its runway is free.
  void depart(Mover m) {
    if (m.state != Flying.ready) return;
    m.cleared = true;
    if (!free(m.to!, m)) return;
    m
      ..state = Flying.takeoff
      ..along = 0
      ..way = [ends(m.to!, m.fromB).$1];
  }

  void _start(Mover m, double dt) {
    final s = m.to!;
    final (a, b) = ends(s, m.fromB);
    final dir = (b - a).direction;
    m.spin += dt;
    if (m.way.isNotEmpty) {
      final v = m.way.first - m.pos, d = v.distance, go = 24 * dt;
      m.nose = _turn(m.nose, d < 16 ? dir : v.direction, 3.4 * dt);
      if (d > go) {
        m.pos += v / d * go;
        return;
      }
      m.pos = m.way.removeAt(0);
    }
    m.course = dir;
    m.nose = _turn(m.nose, dir, 4 * dt);
    final k = m.along / s.length;
    m.along += m.craft.speed * (.5 + 1.9 * math.min(1, k * 1.5)) * dt;
    m.pos = a + (b - a) / s.length * m.along;
    m.height = ((k - .62) / .38 * .4).clamp(0.0, .4);
    if (m.along >= s.length) {
      m.state = Flying.climb;
      m.to = null;
      departed++;
    }
  }

  /// It climbs above all the others and flies away.
  void _climb(Mover m, double dt) {
    m.spin += dt;
    m.pos += Offset.fromDirection(m.course, m.craft.speed * 2.3 * dt);
    m.height = math.min(1.7, m.height + dt * .55);
    if (!sky.inflate(50).contains(m.pos)) m.state = Flying.gone;
  }

  /// Seconds until [m] is over the beginning of its runway.
  static double _until(Mover m) {
    var d = 0.0, p = m.pos;
    for (final q in m.way) {
      d += (q - p).distance;
      p = q;
    }
    return d / m.craft.speed;
  }

  static bool _rolls(Mover m) => m.state == Flying.landing || m.state == Flying.takeoff;

  /// Whether somebody uses this runway now, or will in a moment.
  bool _inUse(Strip s, double soon) => movers.any((m) => m.to == s && (_rolls(m) || m.state == Flying.air && _until(m) < soon));

  static double _off(Offset p, Strip s) {
    final u = s.b - s.a, v = p - s.a, t = ((u.dx * v.dx + u.dy * v.dy) / u.distanceSquared).clamp(0.0, 1.0);
    return (v - u * t).distance;
  }

  /// Taxiing planes stop in front of a runway that is in use.
  bool _mustWait(Mover m) {
    if (m.way.isEmpty) return false;
    final v = m.way.first - m.pos;
    if (v.distance < 1) return false;
    final u = v / v.distance;
    for (final s in f.strips) {
      if (s.pad || !isOpen(s) || m.state == Flying.out && s == m.to) continue;
      final now = _off(m.pos, s);
      if (now < 22 || now > 48 || _off(m.pos + u * 8, s) > now - 3) continue;
      if (math.min((m.way.first - m.pos).distance, 60) < 14) continue;
      if (_inUse(s, 4.5)) return true;
    }
    return false;
  }

  void _block() {
    if (f.dangers.isEmpty) return;
    final l = [
      for (final s in f.strips)
        if (!s.pad && !s.small && isOpen(s) && !_inUse(s, 9) && !blocks.any((b) => b.strip == s)) s
    ];
    // One runway always stays free.
    if (l.length < 2) return;
    blocks.add(Block(f.dangers[_r.nextInt(f.dangers.length)], l[_r.nextInt(l.length)], .36 + .28 * _r.nextDouble(), 7 + 4 * _r.nextDouble()));
  }

  /// Adds to the way of [m]. True once it leads to a strip that fits.
  bool draw(Mover m, Offset p) {
    if (m.state != Flying.air || m.to != null) return true;
    final last = m.way.isEmpty ? m.pos : m.way.last;
    if ((p - last).distance < 5) return false;
    for (final s in f.strips) {
      if (!fits(s, m.craft)) continue;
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
      if (landed + up < f.goal + (departed < f.out ? 1 : 3) && up < 6) _call();
      final k = (landed / f.goal).clamp(0.0, 1.0);
      _next = (f.slow + (f.fast - f.slow) * k) * (.85 + .3 * _r.nextDouble());
    }
    if (departed + movers.where((m) => m.state.index >= Flying.out.index && m.state.index <= Flying.takeoff.index).length < f.out) {
      _nextOut -= landed >= f.goal ? dt * 4 : dt;
      if (_nextOut <= 0) {
        if (movers.where((m) => m.state == Flying.out || m.state == Flying.ready).length < 2) _leave();
        _nextOut = f.slow * f.goal / f.out * (.6 + .3 * _r.nextDouble());
      }
    }
    _nextBlock -= dt;
    if (_nextBlock <= 0) {
      _nextBlock = 26 + 12 * _r.nextDouble();
      _block();
    }
    for (final b in blocks) {
      b.t += dt;
    }
    blocks.removeWhere((b) => b.over);
    for (final s in f.strips) {
      if (s.opens > 0 && isOpen(s) && !openedAt.containsKey(s)) {
        openedAt[s] = time;
        opened++;
      }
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
        case Flying.taxi || Flying.out:
          _roll(m, dt);
        case Flying.ready:
          m.waits += dt;
          if (m.cleared) depart(m);
          m.nose = _turn(m.nose, (ends(m.to!, m.fromB).$1 - m.pos).direction, 1.6 * dt);
        case Flying.takeoff:
          _start(m, dt);
        case Flying.climb:
          _climb(m, dt);
        case Flying.gone:
      }
    }
    movers.removeWhere((m) => m.state == Flying.gone);
    _watch();
    if (landed >= f.goal && departed >= f.out && state == Shift.going) state = Shift.won;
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
    final high = left > 130 ? 1.0 : .32 + .68 * left / 130;
    m.height += (high - m.height).clamp(-1.4 * dt, 1.4 * dt);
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
    m.along += m.craft.speed * 1.25 * (k < .2 ? 1 : math.max(m.slides ? .62 : .28, 1 - (k - .2) * (m.slides ? .7 : 1.45))) * dt;
    m.pos = a + (b - a) * (m.along / s.length);
    m.height = math.max(0, .32 * (1 - k / .17));
    if (was > 0 && m.height == 0) {
      m.slides = blocks.any((b) => b.what == Danger.ice && b.strip == s && b.there);
      landed++;
      touches++;
      final side = Offset.fromDirection(m.course + math.pi / 2, m.craft.size * .1);
      puffs
        ..add((m.pos + side, 0))
        ..add((m.pos - side, 0));
    }
    if (k > (m.slides ? .96 : .8)) {
      m.state = Flying.taxi;
      m.to = null;
      final x = a + (b - a) * .8;
      m.way = [if (m.slides) x, apron(x), gateFor(m)];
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
    if (m.state == Flying.out) m.shown = math.min(1, m.shown + dt);
    var go = _mustWait(m) ? 0.0 : 17 * dt;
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
    if (m.state == Flying.out) {
      if (m.way.isEmpty) {
        m.state = Flying.ready;
        calls++;
      }
      return;
    }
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
          met = (l[i].pos, l[j].pos);
        }
        if (d > r + 20) continue;
        now.add((l[i], l[j]));
        l[i].warned = l[j].warned = true;
        if (!near.contains((l[i], l[j]))) scares++;
      }
    }
    _runways(now);
    near
      ..clear()
      ..addAll(now);
  }

  /// Who is on a runway together, and to which one nobody should come now.
  void _runways(Set<(Mover, Mover)> now) {
    final l = [for (final m in movers) if (_rolls(m) && !(m.to?.pad ?? true)) m];
    for (var i = 0; i < l.length; i++) {
      for (var j = i + 1; j < l.length; j++) {
        // One that has lifted off is above the other.
        if (l[i].height > .3 || l[j].height > .3) continue;
        final d = (l[i].pos - l[j].pos).distance, r = (l[i].reach + l[j].reach) * .92;
        if (d < r) {
          state = Shift.close;
          onRunway = true;
          met = (l[i].pos, l[j].pos);
        }
        if (d > r + 9) continue;
        now.add((l[i], l[j]));
        l[i].warned = l[j].warned = true;
        if (!near.contains((l[i], l[j]))) scares++;
      }
    }
    for (final b in blocks) {
      if (!b.there || b.what == Danger.ice || b.met) continue;
      for (final m in l) {
        if (m.to != b.strip || m.height > .25 || (m.pos - b.on).distance > m.reach + 9) continue;
        b.met = true;
        if (b.what == Danger.birds) {
          // They fly up in time, but it was close.
          scares++;
          b.t = math.max(b.t, Block.comes + b.stays);
        } else {
          state = Shift.close;
          onRunway = true;
          met = (m.pos, b.on);
        }
      }
    }
    final was = {...danger};
    danger.clear();
    for (final m in movers) {
      final s = m.to;
      if (s == null || s.pad) continue;
      final lands = m.state == Flying.air && _until(m) < 6 || m.state == Flying.landing && m.height > 0;
      if (!lands && m.state != Flying.takeoff) continue;
      final (a, _) = ends(s, m.fromB);
      final bad = lands && blocks.any((b) => b.strip == s && b.what != Danger.ice && b.t < Block.comes + b.stays) ||
          movers.any((o) =>
              !identical(o, m) && o.to != null && _rolls(o) &&
              (o.to == s && (o.fromB != m.fromB || (o.pos - a).distance < 70 && lands) || o.to!.crosses(s) && o.along < o.to!.length * .7));
      if (bad) danger.add(s);
    }
    if (danger.difference(was).isNotEmpty) alarms++;
  }

  /// Plays by itself, for the tests and for the pictures: everybody gets a
  /// way as soon as a strip will be free.
  void helper() {
    // When each runway will be free, and from which end it is used.
    final free = <Strip, double>{}, end = <Strip, bool>{};
    void use(Strip s, double until, bool b) {
      for (final o in f.strips) {
        if (o != s && !o.crosses(s)) continue;
        free[o] = math.max(free[o] ?? 0, until + (o == s ? 0 : 5));
      }
      end[s] = b;
    }

    for (final m in movers) {
      final s = m.to;
      if (s == null) continue;
      if (m.state == Flying.air) use(s, _until(m), m.fromB);
      if (m.state == Flying.landing) use(s, -m.along / m.craft.speed, m.fromB);
      if (m.state == Flying.takeoff) use(s, 5, m.fromB);
    }
    bool shut(Strip s, double at) => blocks.any((b) => b.strip == s && (b.what != Danger.ice || at < 20) && at < 2 * Block.comes + b.stays - b.t + 1);
    for (final m in movers) {
      if (m.state != Flying.air || m.to != null || !m.inside) continue;
      (double, Strip, bool, List<Offset>)? best;
      for (final s in f.strips) {
        if (!fits(s, m.craft)) continue;
        for (final b in s.pad ? const [false] : const [false, true]) {
          final (a, e) = ends(s, b);
          final before = s.pad ? a : a - (e - a) / s.length * 62;
          final t = ((before - m.pos).distance + (a - before).distance) / m.craft.speed;
          if (t < (free[s] ?? -99) + (end[s] == null || end[s] == b ? 6.5 : 17) || shut(s, t)) continue;
          if (best == null || t < best.$1) best = (t, s, b, s.pad ? [a] : [before, a]);
        }
      }
      if (best == null) continue;
      final (t, s, b, w) = best;
      m
        ..way = w
        ..to = s
        ..fromB = b;
      use(s, t, b);
    }
    for (final m in movers) {
      if (m.state != Flying.ready) continue;
      final s = m.to!;
      // Twelve seconds without anybody, on this runway and on those that cross it.
      final busy = movers.any((o) => o != m && o.to != null && (o.to == s || o.to!.crosses(s)) && (_rolls(o) || o.state == Flying.air && _until(o) < 13));
      if (!busy && !shut(s, 0)) {
        depart(m);
        break;
      }
    }
  }
}
