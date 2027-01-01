// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../cockpit.dart';
import '../facts.dart';
import '../geo.dart';
import '../i18n.dart';
import '../offline.dart';
import '../pilgrim.dart';
import '../sky.dart';
import '../touch.dart';
import '../wings.dart';
import '../world.dart';
import 'onboard.dart';
import 'pilgrim.dart';
import 'spot.dart';

/// A place on the earth as a direction from its middle, in kilometres.
class _P {
  final double x, y, z;
  const _P(this.x, this.y, this.z);
  factory _P.at(LatLon p, [double up = 0]) {
    final a = p.lat * math.pi / 180, o = p.lon * math.pi / 180, r = earthKm + up;
    return _P(r * math.cos(a) * math.cos(o), r * math.cos(a) * math.sin(o), r * math.sin(a));
  }
  double dot(_P o) => x * o.x + y * o.y + z * o.z;
  _P operator +(_P o) => _P(x + o.x, y + o.y, z + o.z);
  _P operator -(_P o) => _P(x - o.x, y - o.y, z - o.z);
  _P operator *(double k) => _P(x * k, y * k, z * k);
  _P cross(_P o) => _P(y * o.z - z * o.y, z * o.x - x * o.z, x * o.y - y * o.x);
  double get length => math.sqrt(dot(this));
  _P get unit => this * (1 / length);
}

/// The eye behind the window.
class _Eye {
  final _P at, up, right, ahead, top;
  final double high, focal;
  final Offset mid;

  /// How far the ground can be seen, as a height over the middle plane.
  final double edge;
  _Eye._(this.at, this.up, this.right, this.ahead, this.top, this.high, this.focal, this.mid) : edge = earthKm * earthKm / (earthKm + high);

  factory _Eye(LatLon p, double high, double azimuth, double pitch, double focal, Offset mid) {
    final up = _P.at(p).unit, east = _P(-math.sin(p.lon * math.pi / 180), math.cos(p.lon * math.pi / 180), 0), north = up.cross(east);
    final a = azimuth * math.pi / 180, q = pitch * math.pi / 180;
    final flat = north * math.cos(a) + east * math.sin(a), right = east * math.cos(a) - north * math.sin(a);
    final ahead = flat * math.cos(q) + up * math.sin(q);
    return _Eye._(up * (earthKm + high), up, right, ahead, up * math.cos(q) - flat * math.sin(q), high, focal, mid);
  }

  /// Not behind the earth, and not behind the person.
  bool sees(_P p) => p.dot(up) > edge && (p - at).dot(ahead) > .4;

  Offset spot(_P p) {
    final v = p - at, z = math.max(.05, v.dot(ahead));
    return mid + Offset(v.dot(right) / z * focal, -v.dot(top) / z * focal);
  }

  /// The same for what is very near, as just before the landing.
  Offset spotNear(_P p) {
    final v = p - at, z = math.max(.02, v.dot(ahead));
    return mid + Offset(v.dot(right) / z * focal, -v.dot(top) / z * focal);
  }

  double far(_P p) => (p - at).length;

  /// Where the sky begins, on the screen.
  double get horizon {
    final dip = math.acos(earthKm / (earthKm + high)), look = math.asin(ahead.dot(up).clamp(-1.0, 1.0));
    return mid.dy + focal * math.tan(look + dip);
  }
}

/// One runway, as it lies on the earth.
class _Strip {
  final Runway r;
  final _P a, b, along, side;
  final double km;

  /// The course in degrees from [a] to [b].
  final double course;
  _Strip._(this.r, this.a, this.b, this.along, this.side, this.km, this.course);
  factory _Strip(Runway r) {
    final a = _P.at(r.from!), b = _P.at(r.to!), u = (b - a).unit;
    return _Strip._(r, a, b, u, u.cross(a.unit).unit, (b - a).length, bearing(r.from!, r.to!));
  }
  bool get soft => const ['G', 'N', 'D', 'S', 'T', 'E'].any(r.surface.toUpperCase().startsWith);

  /// A point [k] km after the beginning, [out] km to the right of the middle.
  _P on(double k, double out) => a + along * k + side * out;
}

/// An airport near enough to see where its planes land.
class _Field {
  final Airport port;
  final _P at;
  final List<_Strip> strips;
  _Field(this.port, this.strips) : at = _P.at(port.at);

  /// The end at which a plane with this course would come in: its name, its
  /// runway, and whether it is the first end. Null when it flies elsewhere.
  (String, _Strip, bool)? landing(LatLon from, double track) {
    (String, _Strip, bool)? best;
    var least = 28.0;
    for (final s in strips) {
      for (final first in const [true, false]) {
        final way = first ? s.course : s.course + 180, off = ((way - track + 540) % 360 - 180).abs();
        final end = first ? s.r.from! : s.r.to!, to = ((bearing(from, end) - way + 540) % 360 - 180).abs();
        if (to > 40 && distanceKm(from, end) > 1) continue;
        if (off + to * .5 < least) {
          least = off + to * .5;
          best = (first ? s.r.a : s.r.b, s, first);
        }
      }
    }
    return best;
  }
}

/// Coasts, lakes, hills and towns around the plane, made ready once for a
/// stretch of the way.
class _Land {
  final LatLon mid;
  final List<List<_P>> land = [], lakes = [];

  /// Kind of picture, place, and a number that stays with it.
  final List<(String, _P, int)> scenery = [];
  final List<(Place, _P)> towns = [];
  final List<(Spot?, Holy?, String, _P)> sights = [];

  /// The airports around, the large ones first.
  final List<(String, LatLon)> ports = [];
  final List<_Field> fields = [];
  double sand = 0, snow = 0, wood = 0;

  _Land(this.mid, double reach, Facts? f) {
    final tier = offline.tiers[2], n = tier.n;
    final c = project(mid.lat, mid.lon), up = _P.at(mid).unit;
    final w = reach / (40075 * math.max(.12, math.cos(mid.lat * math.pi / 180)));
    final least = math.cos(reach / earthKm * 1.15) * earthKm;
    for (var j = ((c.dy - w) * n).floor().clamp(0, n - 1); j <= ((c.dy + w) * n).floor().clamp(0, n - 1); j++) {
      for (var i = ((c.dx - w) * n).floor(); i <= ((c.dx + w) * n).floor(); i++) {
        for (final kind in const [0, 1]) {
          for (final r in tier.rings((i % n + n) % n, j, kind)) {
            final out = <_P>[];
            Offset? last;
            for (var k = 0; k <= r.length; k++) {
              final q = r[k % r.length] + Offset((i - (i % n + n) % n) / n, 0);
              if (last != null) {
                final km = (q - last).distance * 40075 * math.cos(mid.lat * math.pi / 180);
                final far = (q - c).distance / w * reach;
                if (k < r.length && km < math.max(.5, far / 130)) continue;
                // Long straight edges follow the round earth.
                for (var s = 1, m = (km / 30).floor().clamp(0, 60); s <= m; s++) {
                  out.add(_P.at(unproject(Offset.lerp(last, q, s / (m + 1))!)));
                }
              }
              last = q;
              if (k < r.length) out.add(_P.at(unproject(q)));
            }
            final cut = _cut(out, up, least);
            if (cut.length > 2) (kind == 0 ? land : lakes).add(cut);
          }
        }
      }
    }
    var all = 0;
    bool near(Offset p) {
      final d = p - c;
      return d.dy.abs() < w && (d.dx - d.dx.roundToDouble()).abs() < w;
    }

    for (final (i, s) in world.scenery.indexed) {
      if (!near(s.pos)) continue;
      final k = world.iconName(s.icon), at = unproject(s.pos);
      scenery.add((k, _P.at(at), i));
      // One picture on the map stands for a whole range of mountains.
      for (var n = 1; n <= (k == 'peak' ? 4 : k == 'hill' ? 2 : 0); n++) {
        scenery.add((n > 2 ? 'hill' : k, _P.at(destination(at, (i * 47 + n * 97) % 360, 7.0 + (i * 13 + n * 29) % 11)), i * 5 + n));
      }
      all++;
      if (k == 'dune') sand++;
      if (k == 'pine' || k == 'tree') wood++;
    }
    final a = mid.lat.abs();
    sand = all < 4 ? (a > 15 && a < 31 ? .5 : .1) : sand / all;
    wood = all < 4 ? .3 : wood / all;
    snow = ((a - 60) / 9).clamp(0.0, 1.0);
    for (final size in const [3, 2]) {
      for (final a in offline.airports) {
        if (a.size == size && a.iata.isNotEmpty && ports.length < 40 && (a.lat - mid.lat).abs() < 2.2 && distanceKm(a.at, mid) < 190) ports.add((a.code, a.at));
      }
    }
    for (final a in offline.airports) {
      if (a.size < 1 || (a.lat - mid.lat).abs() > .8 || distanceKm(a.at, mid) > 85) continue;
      final l = [for (final r in a.runways) if (r.from != null && r.to != null && r.lengthM > 600) _Strip(r)];
      if (l.isNotEmpty) fields.add(_Field(a, l));
    }
    for (final q in offline.places) {
      if (near(q.pos)) towns.add((q, _P.at(unproject(q.pos))));
    }
    for (final h in pilgrim.shown(store.layers, store.holy)) {
      if (near(h.pos)) sights.add((null, h, h.title.split(RegExp('[,،]')).first, _P.at(h.at)));
    }
    for (final s in world.landmarks) {
      if (near(s.pos)) sights.add((s, null, spotName(s, f), _P.at(unproject(s.pos))));
    }
  }

  /// The part of a shape on this side of a plane through the space.
  static List<_P> _cut(List<_P> l, _P n, double least) {
    if (l.every((p) => p.dot(n) >= least)) return l;
    final out = <_P>[];
    for (var i = 0; i < l.length; i++) {
      final a = l[i], b = l[(i + 1) % l.length], x = a.dot(n) - least, y = b.dot(n) - least;
      if (x >= 0) out.add(a);
      if ((x < 0) != (y < 0)) out.add(a + (b - a) * (x / (x - y)));
    }
    return out;
  }
}

/// The view out of the window of a plane, painted: what lies there stands in
/// its real place, by day and by night, without any internet.
class WindowView extends StatefulWidget {
  final Here here;
  final Side side;

  /// Cloudiness from 0 to 1, or null when nobody knows.
  final double? clouds;
  final bool wing;

  /// The wing of this kind of plane, and how many metres behind it one sits.
  final WingShape shape;
  final double behind;

  /// The cockpit of this kind of plane.
  final Cockpit? pit;

  /// A helicopter: how far its blades reach and how many there are, and
  /// whether it stands on wheels. It has no wing.
  final (double, int)? rotor;
  final bool wheels;
  final Color? tail;

  /// Where the flight goes, for the map of the pilot.
  final Airport? goal;

  /// Over the whole screen, with a narrow frame.
  final bool whole;

  /// For the test pictures: the hour, and where the pilot looks.
  final DateTime? when;
  final (double, double) look;
  const WindowView(this.here, this.side, {super.key, this.clouds, this.wing = true, this.shape = const WingShape(35.8, 1.98, 6.1, 3.8, 1.6, .33, 27, .8, Tip.shark, [5.75], 2.5), this.behind = 3.5, this.tail, this.goal, this.whole = false, this.when, this.look = (0, 0), this.pit, this.rotor, this.wheels = false});
  @override
  State<WindowView> createState() => _WindowViewState();
}

class _WindowViewState extends State<WindowView> with SingleTickerProviderStateMixin {
  final frame = ValueNotifier(0);
  late final Ticker _tick = createTicker(_go);
  late LatLon at = widget.here.at;
  late double high = _high(widget.here), track = widget.here.track ?? 0;

  /// 0 looks to the left, a half to the front, 1 to the right.
  late double turned = _turn;
  double get _turn => switch (widget.side) { Side.right => 1, Side.ahead => .5, _ => 0 };

  /// Where the pilot looks: degrees to the right of the nose, and up.
  late double yaw = widget.look.$1, tilt = widget.look.$2;
  double _spin = 0, _nod = 0;
  bool _held = false, _home = false;
  double get farSide => _pilot ? 112 : _rotor ? 58 : 42;
  double get farUp => _pilot ? 48 : _rotor ? 34 : 24;
  double get farDown => _pilot ? -38 : _rotor ? -44 : -28;
  bool get _rotor => widget.rotor != null;
  bool get _pilot => widget.side == Side.ahead;
  DateTime _told = DateTime.now();
  Duration _last = Duration.zero;
  _Land? land;
  Facts? _facts;
  double time = 0;

  /// How many milliseconds the last pictures took to paint.
  double cost = 0;
  List<(Rect, Spot?, Holy?)> taps = [];

  /// How near the landing is, 0 to 1.
  double nearPort = 0;

  /// The wing as it was drawn last: no name is written behind it.
  Path? shade;

  Here? _asked;
  double _answer = 0;

  /// The height over the ground. Planes tell it over the sea, so near an
  /// airport its own height is taken away, and one may come down to the runway.
  double _high(Here h) {
    if (identical(h, _asked)) return _answer;
    _asked = h;
    var up = (h.altM ?? 10600) / 1000, least = .35;
    if (up < 7 && !h.ground) {
      Airport? best;
      var near = 60.0;
      for (final a in offline.airports) {
        if ((a.lat - h.at.lat).abs() > .55 || a.runways.isEmpty) continue;
        final km = distanceKm(a.at, h.at) * (a.size > 1 ? 1 : 2);
        if (km < near) (best, near) = (a, km);
      }
      if (best != null) {
        if (h.measured) up -= best.elevM / 1000 * ((60 - near) / 25).clamp(0.0, 1.0);
        if (near < 25) least = .04;
      }
    }
    return _answer = up.clamp(least, 14.0);
  }

  @override
  void initState() {
    super.initState();
    _facts = Facts.now(() { if (mounted) { _facts = Facts.now(() {}); land = null; } });
    _tick.start();
    HardwareKeyboard.instance.addHandler(_key);
  }

  @override
  void didUpdateWidget(WindowView o) {
    super.didUpdateWidget(o);
    if (!identical(o.here, widget.here)) _told = DateTime.now();
    if (o.side != widget.side) yaw = tilt = _spin = _nod = 0;
  }

  /// Faint stars, spread over the whole sky, worked out once a minute.
  List<Vec> _faint = const [];
  int _minute = -1;
  List<Vec> faint(DateTime t) {
    final now = t.millisecondsSinceEpoch ~/ 60000;
    if (now != _minute) {
      _minute = now;
      final rnd = math.Random(4);
      _faint = [for (var i = 0; i < 700; i++) lightOver(at, starOver(rnd.nextDouble() * 24, math.asin(rnd.nextDouble() * 2 - 1) * 180 / math.pi, t))];
    }
    return _faint;
  }

  static final _arrows = {LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowUp, LogicalKeyboardKey.arrowDown};

  /// The arrow keys turn the head, and Home looks ahead.
  bool _key(KeyEvent e) {
    if (!mounted || !(ModalRoute.of(context)?.isCurrent ?? true)) return false;
    if (e.logicalKey == LogicalKeyboardKey.home && e is KeyDownEvent) _home = true;
    return _arrows.contains(e.logicalKey) || e.logicalKey == LogicalKeyboardKey.home;
  }

  void _lookAround(double dt) {
    final down = HardwareKeyboard.instance.logicalKeysPressed;
    double axis(LogicalKeyboardKey a, LogicalKeyboardKey b) => (down.contains(b) ? 1.0 : 0) - (down.contains(a) ? 1.0 : 0);
    final x = axis(LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowRight), y = axis(LogicalKeyboardKey.arrowDown, LogicalKeyboardKey.arrowUp);
    if (x != 0 || y != 0) {
      _home = false;
      _spin += (x * 75 - _spin) * math.min(1, dt * 9);
      _nod += (y * 45 - _nod) * math.min(1, dt * 9);
    }
    if (_home) {
      // Back to the front, quickly and softly.
      yaw -= yaw * math.min(1, dt * 7);
      tilt -= tilt * math.min(1, dt * 7);
      _spin = _nod = 0;
      if (yaw.abs() < .2 && tilt.abs() < .2) {
        yaw = tilt = 0;
        _home = false;
      }
      return;
    }
    if (_held) return;
    yaw = (yaw + _spin * dt).clamp(-farSide, farSide);
    tilt = (tilt + _nod * dt).clamp(farDown, farUp);
    if (x == 0) _spin *= math.exp(-dt * 5);
    if (y == 0) _nod *= math.exp(-dt * 5);
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_key);
    _tick.dispose();
    frame.dispose();
    super.dispose();
  }

  void _go(Duration t) {
    // Twenty pictures a second are smooth enough for a far landscape. While
    // the head turns there are up to sixty, as many as the device can paint.
    final turning = _held || _home || _spin.abs() > 1.5 || _nod.abs() > 1.5 || (turned - _turn).abs() > .001;
    if ((t - _last).inMilliseconds < (!turning ? 48 : cost > 11 ? 31 : 14)) return;
    final dt = math.min(.2, (t - _last).inMicroseconds / 1e6);
    _last = t;
    time += dt;
    final h = widget.here, v = (h.kmh ?? 800) / 3600;
    // The place flies on between two messages, and drifts to where it should be.
    final goal = h.track == null ? h.at : destination(h.at, h.track!, v * math.min(60, DateTime.now().difference(_told).inMilliseconds / 1000));
    if (distanceKm(at, goal) > 25) {
      at = goal;
    } else {
      if (h.track != null) at = destination(at, h.track!, v * dt);
      final k = 1 - math.exp(-dt * .82);
      at = LatLon(at.lat + (goal.lat - at.lat) * k, wrapLon(at.lon + wrapLon(goal.lon - at.lon) * k));
    }
    final soft = 1 - math.exp(-dt * 1.03);
    high += (_high(h) - high) * soft;
    if (h.track case final x?) {
      final d = (x - track + 540) % 360 - 180;
      track = d.abs() > 60 ? x : (track + d * soft) % 360;
    }
    final to = _turn;
    _lookAround(dt);
    turned += (to - turned).clamp(-dt * 1.2, dt * 1.2);
    frame.value++;
  }

  _Land ready() {
    final reach = math.min(420.0, earthKm * math.acos(earthKm / (earthKm + high)) + 30);
    final l = land;
    if (l != null && distanceKm(l.mid, at) < 14) return l;
    return land = _Land(at, reach, _facts);
  }

  void _tap(Offset p) {
    for (final (r, s, h) in taps.reversed) {
      if (!r.inflate(8).contains(p)) continue;
      if (s != null) showSpot(context, s);
      if (h != null) go(HolyScreen(h));
      return;
    }
  }

  double get _perPixel {
    final z = context.size ?? const Size(340, 400);
    return 57.3 / (_pilot ? _WindowPainter.lens(z) : z.longestSide * .72);
  }

  @override
  Widget build(BuildContext context) => Semantics(
      container: true,
      label: tr('The view out of the window'),
      child: OwnTouch(
          onTap: _tap,
          onDoubleTap: (_) => _home = true,
          onStart: () {
            _held = true;
            _home = false;
            _spin = _nod = 0;
          },
          // The world is taken with the finger, so the head turns the other way.
          onMove: (_, by, __) {
            final k = _perPixel;
            yaw = (yaw - by.dx * k).clamp(-farSide, farSide);
            tilt = (tilt + by.dy * k).clamp(farDown, farUp);
          },
          onEnd: (v) {
            final k = _perPixel;
            _held = false;
            _spin = (-v.dx * k).clamp(-160.0, 160.0);
            _nod = (v.dy * k).clamp(-90.0, 90.0);
          },
          child: RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _WindowPainter(this, MediaQuery.devicePixelRatioOf(context))))));
}

class _WindowPainter extends CustomPainter {
  final _WindowViewState s;
  final double ratio;
  _WindowPainter(this.s, this.ratio) : super(repaint: s.frame);

  static Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t.clamp(0.0, 1.0))!;

  @override
  void paint(Canvas canvas, Size z) {
    final watch = Stopwatch()..start();
    _paint(canvas, z);
    s.cost += (watch.elapsedMicroseconds / 1000 - s.cost) * .2;
  }

  void _paint(Canvas canvas, Size z) {
    final wide = z.width > z.height * 1.25, rim = s.widget.rotor != null ? 26.0 : s.widget.whole ? 30.0 : 34.0;
    // The hole in the wall of the cabin.
    final hole = Rect.fromCenter(center: z.center(Offset.zero), width: wide ? z.width - rim : math.min(z.width - rim, z.height * .92), height: z.height - rim);
    final round = RRect.fromRectAndRadius(hole, Radius.circular(math.min(hole.width, hole.height) * (s.widget.rotor != null ? .13 : .3)));
    final t = s.widget.when ?? DateTime.now(), sunDir = lightOver(s.at, sunAt(t)), sun = sunDir.height;
    final (:day, :dusk, air: _, stars: _) = lightAt(sun);

    if ((s.turned - .5).abs() < .25) {
      canvas.save();
      canvas.clipRect(Offset.zero & z);
      _scene(canvas, Offset.zero & z, t, sunDir, day, dusk, pilot: true);
      _cockpit(canvas, z, day);
      canvas.restore();
      return;
    }
    canvas.save();
    canvas.clipRRect(round);
    _scene(canvas, hole, t, sunDir, day, dusk);
    canvas.restore();
    s.widget.rotor != null ? _door(canvas, z, round, day) : _frame(canvas, z, round, day);
  }

  /// The eye of the pilot: how strongly it draws near, and where straight
  /// ahead is on the screen.
  static double lens(Size z) => math.max(z.width, z.height) * (z.width > z.height * 1.25 ? .62 : .64);
  static Offset front(Size z) => Offset(z.width / 2, z.height * (z.width > z.height * 1.25 ? .43 : .49));

  void _scene(Canvas canvas, Rect r, DateTime t, Vec sunDir, double day, double dusk, {bool pilot = false}) {
    final ease = s.turned * s.turned * (3 - 2 * s.turned);
    final way = pilot ? s.track + s.yaw : s.track - 90 + 180 * ease + s.yaw, pitch = pilot ? s.tilt : -9.5 - 2.5 * (s.high / 11) + s.tilt, mid0 = pilot ? front(r.size) : r.center;
    final eye = _Eye(s.at, s.high, way, pitch, pilot ? lens(r.size) : r.longestSide * .72, mid0);
    final line = eye.horizon, low = 1 - (s.high / 11).clamp(0.0, 1.0);
    final gaze = Gaze.to(way % 360, pitch);
    Offset? star(Vec v) => gaze.spot(v, mid0, eye.focal);

    // Sunset is only on the side of the sun; from high up one sees it longer.
    final (:air, stars: clear, day: _, dusk: _) = lightAt(sunDir.height);
    final aside = Vec.at(way % 360, 0), below = math.acos(earthKm / (earthKm + s.high)) * 180 / math.pi;
    final flat = math.max(.05, math.sqrt(sunDir.e * sunDir.e + sunDir.n * sunDir.n));
    final warm = dusk * (.12 + .88 * math.pow((1 + (aside.e * sunDir.e + aside.n * sunDir.n) / flat) / 2, 1.6));
    // The sky: darker high up, light at the edge of the earth.
    final top = _mix(_mix(const Color(0xFF040A1C), const Color(0xFF1E5E9E), air), const Color(0xFF274A86), dusk * .5);
    final mid = _mix(_mix(const Color(0xFF0B1A38), const Color(0xFF6FB4DC), air), const Color(0xFFC08A78), warm * .4);
    final rim = _mix(_mix(const Color(0xFF1B3050), const Color(0xFFE6F1F2), air), const Color(0xFFFFB067), warm * .9);
    // Looking down, the edge of the sky lies above the picture.
    final roof = math.min(r.top, line - 160);
    canvas.drawRect(Rect.fromLTRB(r.left, roof, r.right, line + 2),
        Paint()..shader = ui.Gradient.linear(Offset(0, roof), Offset(0, line), [top, mid, rim], const [0, .62, 1]));
    if (clear > 0) {
      for (final (i, x) in stars.indexed) {
        final d = lightOver(s.at, starOver(x.$2, x.$3, t)), p = d.height < -below ? null : star(d);
        if (p == null || !r.contains(p) || p.dy > line) continue;
        canvas.drawCircle(p, (2.6 - x.$4 * .5).clamp(.8, 3.2), Paint()..color = Colors.white.withValues(alpha: clear * (.8 + .2 * math.sin(s.time * 3 + i))));
      }
      // The faint stars stay in their place when the head turns.
      final faint = Paint()..color = Colors.white.withValues(alpha: clear * .45);
      for (final v in s.faint(t)) {
        final p = v.height < -below ? null : star(v);
        if (p != null && r.contains(p) && p.dy < line) canvas.drawCircle(p, .7, faint);
      }
    }
    if (dusk > 0) {
      // The glow over the place where the sun goes down or comes up.
      final az = math.atan2(sunDir.e, sunDir.n) * 180 / math.pi;
      if (star(Vec.at(az, math.max(-below, sunDir.height))) case final p?) {
        canvas.drawCircle(p, eye.focal * .9, Paint()..shader = ui.Gradient.radial(p, eye.focal * .9, [const Color(0xFFFF9A52).withValues(alpha: .6 * dusk), const Color(0x00FF9A52)]));
      }
    }
    final moon = lightOver(s.at, moonOver(t));
    if (moon.height > -below) {
      if (star(moon) case final p? when r.inflate(20).contains(p)) _moon(canvas, p, moonLit(t), moon, sunDir, gaze, eye.focal, mid0, air);
    }
    final sunAtScreen = sunDir.height > -below - .8 ? star(sunDir) : null;
    if (sunAtScreen case final p?) {
      canvas.drawCircle(p, 170, Paint()..shader = ui.Gradient.radial(p, 170, [_mix(const Color(0xDDFFF3CF), const Color(0xDDFFB45E), dusk), const Color(0x00FFE1A0)]));
      canvas.drawCircle(p, 17, Paint()..color = _mix(const Color(0xFFFFFDF2), const Color(0xFFFFD08A), dusk));
    }

    // The sea, with the light of the sun on it.
    Color lit(Color c) => _mix(_mix(_mix(c, const Color(0xFF0C1838), .74), c, day), const Color(0xFFE88A4E), dusk * .16);
    final seaNear = lit(const Color(0xFF1C6A8C)), seaFar = _mix(lit(const Color(0xFF5FA9BE)), rim, .45);
    final ground = Rect.fromLTRB(r.left, line, r.right, r.bottom + 1);
    canvas.drawRect(ground, Paint()..shader = ui.Gradient.linear(Offset(0, line), Offset(0, math.max(line + 80, r.bottom)), [seaFar, _mix(seaFar, seaNear, .7), seaNear], const [0, .3, 1]));
    if (sunAtScreen case final p? when day > .1) {
      canvas.drawRect(ground, Paint()..shader = ui.Gradient.linear(Offset(p.dx - 120, 0), Offset(p.dx + 120, 0),
          [const Color(0x00FFF2C8), _mix(const Color(0x50FFF6DC), const Color(0x80FFC27A), dusk), const Color(0x00FFF2C8)], const [0, .5, 1]));
    }
    final land = s.ready();
    _waves(canvas, eye, r, day);

    // The land.
    final path = _path(land.land, eye), lakes = _path(land.lakes, eye);
    final base = _mix(_mix(_mix(const Color(0xFF9DBB6A), const Color(0xFF5F9150), land.wood * 1.5), const Color(0xFFE2C184), land.sand * 1.5), const Color(0xFFEEF3F6), land.snow);
    final near = lit(base), far = _mix(lit(_mix(base, const Color(0xFFB9C7A4), .4)), rim, .5);
    for (final (w, a) in const [(9.0, .2), (4.5, .4)]) {
      canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeJoin = StrokeJoin.round..strokeWidth = w..color = const Color(0xFFA9E4DC).withValues(alpha: a * (.15 + .85 * day)));
    }
    final soil = Paint()..shader = ui.Gradient.linear(Offset(0, line), Offset(0, math.max(line + 80, r.bottom)), [far, _mix(far, near, .75), near], const [0, .3, 1]);
    canvas.drawPath(path, soil);
    canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.4..strokeJoin = StrokeJoin.round..shader = ui.Gradient.linear(Offset(0, line), Offset(0, math.max(line + 80, r.bottom)),
        [far, _mix(far, lit(const Color(0xFFEBD9A8)), .8), lit(const Color(0xFFF1DFAE))], const [0, .3, 1]));
    canvas.save();
    canvas.clipPath(path);
    _fields(canvas, eye, r, land, lit, rim);
    canvas.drawPath(lakes, Paint()..color = _mix(seaNear, seaFar, .35));
    canvas.restore();
    if (day < .5) {
      // Villages: a few small lights on every stretch of land.
      canvas.save();
      canvas.clipPath(path);
      final p = Paint()..strokeCap = StrokeCap.round;
      _grid(eye, 7, 150, (c, h) {
        if (h % 100 > 78 - land.sand * 90) return;
        final q = eye.spot(c), d = eye.far(c), w = (eye.focal * 1.6 / d).clamp(1.0, 14.0), a = (1 - day * 2) * (1 - d / 190).clamp(0.0, 1.0);
        if (!r.contains(q)) return;
        p
          ..color = const Color(0xFFFFCE85).withValues(alpha: .1 * a)
          ..strokeWidth = w * 1.25;
        canvas.drawPoints(ui.PointMode.points, [q], p);
        p
          ..color = const Color(0xFFFFE3AE).withValues(alpha: .85 * a)
          ..strokeWidth = (w * .2).clamp(1.0, 2.2);
        canvas.drawPoints(ui.PointMode.points, [for (var n = 0; n < 2 + h % 6; n++) q + Offset(math.cos(n * 2.4 + h) * w * (.2 + n * .13), math.sin(n * 2.4 + h) * w * .3)], p);
      });
      canvas.restore();
    }
    _stand(canvas, eye, r, land, lit, rim, day);
    // Haze lies over what is far away.
    canvas.drawRect(Rect.fromLTRB(r.left, line - 14, r.right, line + 60),
        Paint()..shader = ui.Gradient.linear(Offset(0, line - 14), Offset(0, line + 60), [rim.withValues(alpha: 0), rim.withValues(alpha: .62), rim.withValues(alpha: 0)], const [0, .22, 1]));
    _airports(canvas, eye, r, land, lit, rim, day);
    _clouds(canvas, eye, r, day, dusk, low);
    _names(canvas, eye, r, land);
    if (s.widget.rotor case final x?) {
      _blades(canvas, eye, x, pilot, ease, day, pitch);
    } else if (s.widget.wing && !pilot) {
      _wing(canvas, r, eye, day, dusk, ease);
    }
    // A little light on the glass.
    canvas.drawRect(r, Paint()..shader = ui.Gradient.linear(r.topLeft, r.center, const [Color(0x26FFFFFF), Color(0x00FFFFFF)]));
  }

  /// The moon as it is today: the bright side looks to the sun.
  void _moon(Canvas canvas, Offset p, double lit, Vec moon, Vec sunDir, Gaze gaze, double focal, Offset mid, double air) {
    // A small step on the sky from the moon to the sun gives the direction.
    final e = moon.e * .97 + sunDir.e * .03, n = moon.n * .97 + sunDir.n * .03, u = moon.u * .97 + sunDir.u * .03;
    final q = gaze.spot(Vec(e, n, u), mid, focal), turn = q == null ? 0.0 : (q - p).direction;
    const size = 13.0;
    final seen = 1 - .55 * air;
    canvas.drawCircle(p, 34, Paint()..shader = ui.Gradient.radial(p, 34, [const Color(0xFFE6EEFF).withValues(alpha: .34 * lit * (1 - air)), const Color(0x00E6EEFF)]));
    if (air < .5) canvas.drawCircle(p, size, Paint()..color = const Color(0xFF2A3350).withValues(alpha: 1 - 2 * air));
    canvas.save();
    canvas.translate(p.dx, p.dy);
    canvas.rotate(turn);
    final k = 1 - 2 * lit, path = Path()..moveTo(0, -size);
    path.arcToPoint(const Offset(0, size), radius: const Radius.circular(size));
    for (var i = 1; i <= 16; i++) {
      final a = math.pi * i / 16;
      path.lineTo(k * size * math.sin(a), size * math.cos(a));
    }
    canvas.drawPath(path..close(), Paint()..color = const Color(0xFFF4F1E2).withValues(alpha: seen));
    canvas.restore();
  }

  Path _path(List<List<_P>> l, _Eye e) {
    final p = Path()..fillType = PathFillType.nonZero;
    final front = e.at.dot(e.ahead) + .4;
    for (final ring in l) {
      var q = _Land._cut(ring, e.ahead, front);
      if (q.length < 3) continue;
      q = _Land._cut(q, e.up, e.edge);
      if (q.length < 3) continue;
      p.addPolygon([for (final x in q) e.spot(x)], true);
    }
    return p;
  }

  /// Small bright lines on the sea that stay in their place.
  void _waves(Canvas canvas, _Eye e, Rect r, double day) {
    final p = Paint()..strokeWidth = 1.2..strokeCap = StrokeCap.round;
    _grid(e, 1.4, 42, (c, h) {
      if (h % 3 != 0) return;
      final q = e.spot(c), d = e.far(c), l = (e.focal * .35 / d).clamp(1.0, 9.0);
      if (!r.contains(q)) return;
      p.color = Colors.white.withValues(alpha: (.1 + .22 * day) * (1 - d / 60).clamp(0.0, 1.0));
      canvas.drawLine(q - Offset(l, 0), q + Offset(l, 0), p);
    });
  }

  /// Points of a net that lies still on the earth, [step] km apart.
  void _grid(_Eye e, double step, double reach, void Function(_P, int) each, {double up = 0}) {
    final la = step / 111.2, i0 = ((s.at.lat - reach / 111.2) / la).floor(), i1 = ((s.at.lat + reach / 111.2) / la).ceil();
    for (var i = i0; i <= i1; i++) {
      final co = math.max(.08, math.cos(i * la * math.pi / 180)), lo = la / ((co * 40).round() / 40).clamp(.05, 1.0);
      final j0 = ((s.at.lon - reach / 111.2 / co) / lo).floor(), j1 = ((s.at.lon + reach / 111.2 / co) / lo).ceil();
      for (var j = j0; j <= j1; j++) {
        var h = (i * 73856093) ^ (j * 19349663);
        h = (h ^ (h >> 13)) & 0x7fffffff;
        final c = _P.at(LatLon((i + (h % 97) / 97) * la, (j + (h % 89) / 89) * lo), up);
        if (e.sees(c) || up > 0 && (c - e.at).dot(e.ahead) > 1) each(c, h);
      }
    }
  }

  /// Fields and woods on the land, as painted patches.
  void _fields(Canvas canvas, _Eye e, Rect r, _Land l, Color Function(Color) lit, Color rim) {
    final cols = [
      for (final c in l.snow > .5
          ? const [0xFFFFFFFF, 0xFFDCE6EC, 0xFF7C9A86, 0xFFE9F0F3, 0xFFCBD9DF]
          : l.sand > .45
              ? const [0xFFEBCF98, 0xFFD3AF72, 0xFFC79C63, 0xFFE8D3A4, 0xFFB9A169]
              : const [0xFFC9CC77, 0xFF7BA557, 0xFF4F8147, 0xFFDAC98A, 0xFF8FB765])
        lit(Color(c))
    ];
    final step = (s.high * .32).clamp(.5, 3.4), list = <(double, Offset, double, int)>[];
    _grid(e, step, math.min(95, 22 + s.high * 6), (c, h) {
      final q = e.spot(c), d = e.far(c);
      if (r.inflate(40).contains(q)) list.add((d, q, e.focal * step / d, h));
    });
    list.sort((a, b) => b.$1.compareTo(a.$1));
    for (final (d, q, w, h) in list) {
      if (w < 1.6) continue;
      // Seen from the side, what lies flat becomes narrow.
      final flat = (s.high / d).clamp(.06, 1.0), fade = (1 - d / 100).clamp(0.0, 1.0);
      canvas.save();
      canvas.translate(q.dx, q.dy);
      canvas.scale(1, flat);
      canvas.rotate((h % 7) * .22 - .6);
      final box = Rect.fromCenter(center: Offset.zero, width: w * (.7 + (h % 5) * .13), height: w * (.6 + (h % 3) * .2));
      canvas.drawRRect(RRect.fromRectAndRadius(box, Radius.circular(w * (h % 4 == 0 ? .5 : .08))), Paint()..color = _mix(rim, cols[h % 5], .35 + .65 * fade).withValues(alpha: .62));
      if (w > 26 && h % 4 != 0 && l.sand < .4 && l.snow < .5) {
        final p = Paint()..strokeWidth = 1..color = const Color(0x22304020);
        for (var x = box.left + 5; x < box.right; x += 6) {
          canvas.drawLine(Offset(x, box.top), Offset(x, box.bottom), p);
        }
      }
      canvas.restore();
    }
  }

  /// Mountains, trees, dunes, towns and lights, the far ones first.
  void _stand(Canvas canvas, _Eye e, Rect r, _Land l, Color Function(Color) lit, Color rim, double day) {
    final list = <(double, void Function())>[];
    for (final (k, p, i) in l.scenery) {
      if (!e.sees(p)) continue;
      final q = e.spot(p), d = e.far(p);
      if (q.dx < r.left - 90 || q.dx > r.right + 90 || q.dy > r.bottom + 90) continue;
      final f = (1 - d / 330).clamp(0.0, 1.0);
      Color c(int v) => _mix(rim, lit(Color(v)), .3 + .7 * f);
      switch (k) {
        case 'peak' || 'hill':
          final w = e.focal * (k == 'peak' ? 21 : 12) / d * (.75 + (i % 5) * .14);
          if (w < 5) continue;
          list.add((d, () => _mountain(canvas, q, w, k == 'peak', c, l, i)));
        case 'dune':
          final w = e.focal * 6 / d;
          if (w < 6) continue;
          list.add((d, () {
            canvas.drawOval(Rect.fromCenter(center: q, width: w, height: w * .24), Paint()..color = c(0xFFD9B26F).withValues(alpha: .8));
            canvas.drawOval(Rect.fromCenter(center: q + Offset(-w * .12, -w * .04), width: w * .6, height: w * .12), Paint()..color = c(0xFFF0D7A0).withValues(alpha: .8));
          }));
        default:
          final w = e.focal * 1.5 / d;
          if (w < 3) continue;
          // A wood: a handful of round trees.
          list.add((d, () {
            for (var n = 0; n < 7; n++) {
              final o = q + Offset(math.cos(n * 2.4 + i) * w * (.5 + n * .22), math.sin(n * 2.4 + i) * w * .25);
              canvas.drawCircle(o + Offset(w * .12, w * .12), w * .34, Paint()..color = const Color(0x30000000));
              canvas.drawCircle(o, w * .34, Paint()..color = c(k == 'pine' ? 0xFF3C6B4A : 0xFF55884A));
              canvas.drawCircle(o - Offset(w * .08, w * .1), w * .18, Paint()..color = c(k == 'pine' ? 0xFF5C8F66 : 0xFF7DB062));
            }
          }));
      }
    }
    for (final (t, p) in l.towns) {
      if (!e.sees(p)) continue;
      final q = e.spot(p), d = e.far(p);
      if (!r.inflate(60).contains(q)) continue;
      final size = (t.rank < 2 ? 15.0 : t.rank < 4 ? 10.0 : 6.0) * (t.capital ? 1.3 : 1);
      final w = (e.focal * size / d).clamp(7.0, 170.0), f = (1 - d / 330).clamp(0.0, 1.0);
      list.add((d, () => _town(canvas, q, w, (s.high / d).clamp(.12, .8), t.name.hashCode & 0xffff, (v) => _mix(rim, lit(Color(v)), .35 + .65 * f), day, f)));
    }
    list.sort((a, b) => b.$1.compareTo(a.$1));
    for (final x in list) {
      x.$2();
    }
  }

  /// Airports: their runways where they really lie, as long and as wide as
  /// they are. At night the lights that lead the pilot in.
  void _airports(Canvas canvas, _Eye e, Rect r, _Land l, Color Function(Color) lit, Color rim, double day) {
    final list = [for (final f in l.fields) (e.far(f.at), f)]..sort((a, b) => b.$1.compareTo(a.$1));
    const front = .03;
    double ahead(_P p) => (p - e.at).dot(e.ahead);
    Path shape(List<_P> q) {
      q = _Land._cut([for (final p in q) p - e.at], e.ahead, front);
      return Path()..addPolygon([for (final v in q) e.mid + Offset(v.dot(e.right), -v.dot(e.top)) * (e.focal / v.dot(e.ahead))], true);
    }

    final dark = (1 - day * 1.7).clamp(0.0, 1.0);
    for (final (d, f) in list) {
      if (d > 70) continue;
      Color c(int v) => _mix(rim, lit(Color(v)), .35 + .65 * (1 - d / 80).clamp(0.0, 1.0));
      // The open ground around it.
      for (final s in f.strips) {
        canvas.drawPath(shape([s.on(-.35, -.28), s.on(s.km + .35, -.28), s.on(s.km + .35, .28), s.on(-.35, .28)]),
            Paint()..color = c(l.sand > .45 ? 0xFFDCC590 : l.snow > .5 ? 0xFFE4ECEF : 0xFF9DB56C).withValues(alpha: .9));
      }
      _terminal(canvas, e, f, c, dark);
      for (final s in f.strips) {
        final mid = s.on(s.km / 2, 0), away = math.max(.1, e.far(mid)), pixel = away / e.focal;
        final half = math.max(math.max(s.r.widthM, 15) / 2000, pixel * 1.5), q = [s.on(0, -half), s.on(s.km, -half), s.on(s.km, half), s.on(0, half)];
        if (s.soft) {
          canvas.drawPath(shape(q), Paint()..color = c(0xFFB9C98A));
          continue;
        }
        canvas.drawPath(shape(q), Paint()..color = c(s.r.surface.toUpperCase().startsWith('C') ? 0xFF7C8186 : 0xFF4B5056));
        final first = e.far(s.a) < e.far(s.b);

        /// [k] km after the near end, [out] km to the right of who lands there.
        _P on(double k, double out) => first ? s.on(k, out) : s.on(s.km - k, -out);
        final close = math.max(.05, e.far(on(0, 0)));
        if (away < 16 && day > .12) {
          // White paint: the edges, the line in the middle, and the bars at both ends.
          final w = Paint()..color = c(0xFFF4F4EE);
          for (final x in [-half * .94, half * .94]) {
            final t = half * .03;
            canvas.drawPath(shape([on(0, x - t), on(s.km, x - t), on(s.km, x + t), on(0, x + t)]), w);
          }
          if (away < 9) {
            for (var k = .1; k < s.km - .1; k += .06) {
              canvas.drawPath(shape([on(k, -half * .022), on(k + .034, -half * .022), on(k + .034, half * .022), on(k, half * .022)]), w);
            }
            for (final end in [.008, s.km - .04]) {
              for (var i = 0; i < 8; i++) {
                final x = half * (.14 + (i ~/ 2) * .2) * (i.isEven ? 1 : -1), t = half * .055;
                canvas.drawPath(shape([on(end, x - t), on(end + .032, x - t), on(end + .032, x + t), on(end, x + t)]), w);
              }
            }
            // The two broad marks where the wheels should touch.
            if (s.km > 1.4) {
              for (final x in [-half * .42, half * .42]) {
                canvas.drawPath(shape([on(.32, x - half * .1), on(.37, x - half * .1), on(.37, x + half * .1), on(.32, x + half * .1)]), w);
              }
            }
          }
        }
        void lamps(Iterable<_P> l, Color col, [double size = 1]) {
          final near = <Offset>[], off = <Offset>[];
          for (final p in l) {
            final z = ahead(p);
            if (z < front || p.dot(e.up) < e.edge) continue;
            final q = e.spotNear(p);
            if (r.contains(q)) (z < close * 1.6 && z < 3 ? near : off).add(q);
          }
          for (final (q, w) in [(off, 1.5), (near, 2.6)]) {
            if (q.isEmpty) continue;
            canvas.drawPoints(ui.PointMode.points, q, Paint()..strokeCap = StrokeCap.round..strokeWidth = w * size * 2.6..color = col.withValues(alpha: col.a * .2));
            canvas.drawPoints(ui.PointMode.points, q, Paint()..strokeCap = StrokeCap.round..strokeWidth = w * size..color = col);
          }
        }

        if (dark > 0 && d < 60) {
          final far = away > 22, step = far ? .25 : .06;
          lamps([for (var k = 0.0; k <= s.km; k += step) ...[on(k, -half), on(k, half)]], const Color(0xFFFFF1CF).withValues(alpha: dark));
          lamps([for (var i = -5; i <= 5; i++) on(0, half * i / 5)], const Color(0xFF53F08A).withValues(alpha: dark));
          lamps([for (var i = -5; i <= 5; i++) on(s.km, half * i / 5)], const Color(0xFFFF5548).withValues(alpha: dark));
          if (f.port.size > 1 && s.km > 1.5) {
            // White rows before the runway, and a flash that runs towards it.
            lamps([for (var k = .06; k <= .9; k += .06) for (final x in const [-1, 0, 1]) on(-k, x * .0022), for (var i = -6; i <= 6; i++) on(-.3, i * .0025)], const Color(0xFFFFFBEF).withValues(alpha: dark), .9);
            lamps([on(-.9 + .06 * ((this.s.time * 24).floor() % 15), 0)], Colors.white.withValues(alpha: dark), 1.9);
          }
        }
        // They shine only towards those who come in.
        final course = first ? s.course : s.course + 180, start = first ? s.r.from! : s.r.to!;
        final seen = ((bearing(this.s.at, start) - course + 540) % 360 - 180).abs() < 14;
        if (seen && away < 22 && f.port.size > 1 && s.km > 1.5) {
          // Four lamps tell the height: two white and two red is right.
          final base = on(.3, 0), from = math.max(.05, math.sqrt(math.max(0, e.far(base) * e.far(base) - e.high * e.high))), slope = math.atan(e.high / from) * 180 / math.pi;
          final gap = math.max(.009, pixel * 4.5);
          for (final (i, at) in const [3.5, 3.17, 2.83, 2.5].indexed) {
            lamps([on(.3, -half - .015 - gap * (i + .6))], slope > at ? const Color(0xFFFFFFFF) : const Color(0xFFFF2E24), 1.25);
          }
        }
      }
    }
  }

  /// The house of the airport: no plan of it, but where it stands.
  void _terminal(Canvas canvas, _Eye e, _Field f, Color Function(int) c, double dark) {
    if (f.port.size < 2) return;
    final long = f.strips.reduce((a, b) => a.km > b.km ? a : b), v = f.at - long.a;
    final k = v.dot(long.along).clamp(.2, long.km - .2).toDouble();
    var out = v.dot(long.side);
    // Never on a runway: beside all of them where the middle lies on one.
    bool taken(double x) => f.strips.any((s) => s != long && ((long.on(k, x) - s.a).dot(s.side)).abs() < .2 && (long.on(k, x) - s.a).dot(s.along).clamp(0, s.km) == (long.on(k, x) - s.a).dot(s.along));
    for (final x in [out, .45, -.45, .8, -.8, 1.2, -1.2]) {
      out = x;
      if (x.abs() >= .3 && !taken(x)) break;
    }
    final big = f.port.size > 2, len = big ? .55 : .2;
    final at = long.on(k, out), d = e.far(at);
    if (d > 30 || (at - e.at).dot(e.ahead) < .6) return;
    final up = at.unit, t = long.along, s = long.side * (out > 0 ? 1.0 : -1.0);
    Path face(List<_P> q) => Path()..addPolygon([for (final p in q) e.spotNear(p)], true);
    _P p(double x, double y, double z) => at + t * x + s * y + up * z;
    canvas.drawPath(face([p(-len * .8, -.16, 0), p(len * .8, -.16, 0), p(len * .8, .1, 0), p(-len * .8, .1, 0)]), Paint()..color = c(0xFFA9AEB0));
    void house(double x0, double x1, double y0, double y1, double z, int wall, int roof) {
      final sides = [
        [p(x0, y0, 0), p(x1, y0, 0), p(x1, y0, z), p(x0, y0, z)], [p(x0, y1, 0), p(x1, y1, 0), p(x1, y1, z), p(x0, y1, z)],
        [p(x0, y0, 0), p(x0, y1, 0), p(x0, y1, z), p(x0, y0, z)], [p(x1, y0, 0), p(x1, y1, 0), p(x1, y1, z), p(x1, y0, z)],
      ]..sort((a, b) => e.far((b[0] + b[1]) * .5).compareTo(e.far((a[0] + a[1]) * .5)));
      for (final (i, q) in sides.indexed) {
        canvas.drawPath(face(q), Paint()..color = _mix(c(i == 3 ? wall : 0xFF8FA3AE), const Color(0xFFFFDE9C), dark * .75));
      }
      canvas.drawPath(face([p(x0, y0, z), p(x1, y0, z), p(x1, y1, z), p(x0, y1, z)]), Paint()..color = c(roof));
    }

    house(-len / 2, len / 2, 0, .06, .022, 0xFFBFD3DC, 0xFFE9EDEE);
    if (big) house(-len * .06, len * .06, -.1, 0, .018, 0xFFBFD3DC, 0xFFE2E7E8);
    house(len * .5 + .05, len * .5 + .066, .01, .026, .07, 0xFFE8E4D8, 0xFF50616B);
  }

  void _mountain(Canvas canvas, Offset q, double w, bool high, Color Function(int) c, _Land l, int i) {
    final h = w * (high ? .4 : .2), top = q + Offset(w * ((i % 7) - 3) * .03, -h);
    final a = q - Offset(w / 2, 0), b = q + Offset(w / 2, 0), side = c(l.sand > .45 ? 0xFFB98A5C : high ? 0xFF7E8B86 : 0xFF86A362), shade = c(l.sand > .45 ? 0xFF93694A : high ? 0xFF5A6A6C : 0xFF67874F);
    canvas.drawPath(Path()..moveTo(a.dx, a.dy)..quadraticBezierTo(q.dx - w * .2, q.dy - h * .5, top.dx, top.dy)..quadraticBezierTo(q.dx + w * .22, q.dy - h * .45, b.dx, b.dy)..quadraticBezierTo(q.dx, q.dy + w * .05, a.dx, a.dy)..close(), Paint()..color = side);
    canvas.drawPath(Path()..moveTo(top.dx, top.dy)..quadraticBezierTo(q.dx + w * .22, q.dy - h * .45, b.dx, b.dy)..quadraticBezierTo(q.dx + w * .2, q.dy + w * .03, q.dx + w * .06, q.dy + w * .02)..lineTo(top.dx + w * .03, top.dy + h * .5)..close(), Paint()..color = shade);
    if (!high || l.sand > .45 || s.at.lat.abs() < 24) return;
    canvas.drawPath(Path()..moveTo(top.dx, top.dy)..lineTo(top.dx + w * .11, top.dy + h * .34)..lineTo(top.dx + w * .05, top.dy + h * .27)..lineTo(top.dx, top.dy + h * .4)..lineTo(top.dx - w * .05, top.dy + h * .27)..lineTo(top.dx - w * .1, top.dy + h * .36)..close(), Paint()..color = c(0xFFFDFEFF));
  }

  /// Small houses with red roofs; at night their lights.
  void _town(Canvas canvas, Offset q, double w, double flat, int seed, Color Function(int) c, double day, double f) {
    final r = math.Random(seed), n = (w / 3.2).clamp(5, 46).round(), size = (w / 13).clamp(1.6, 9.0);
    final at = [for (var i = 0; i < n; i++) Offset.fromDirection(r.nextDouble() * 6.283, math.sqrt(r.nextDouble()) * w / 2)]..sort((a, b) => a.dy.compareTo(b.dy));
    if (day > .35) {
      canvas.drawOval(Rect.fromCenter(center: q, width: w * 1.1, height: w * 1.1 * flat), Paint()..color = c(0xFFD9CDB2).withValues(alpha: .75));
      for (final (i, o) in at.indexed) {
        final p = q + Offset(o.dx, o.dy * flat), tall = size * (i % 9 == 0 && w > 60 ? 1.9 : .9);
        canvas.drawRect(Rect.fromLTRB(p.dx - size * .6, p.dy - tall, p.dx + size * .6, p.dy), Paint()..color = c(i.isEven ? 0xFFF5EAD2 : 0xFFE6D3B0));
        canvas.drawRect(Rect.fromLTRB(p.dx + size * .2, p.dy - tall, p.dx + size * .6, p.dy), Paint()..color = c(0xFFC9B48E));
        canvas.drawRect(Rect.fromLTRB(p.dx - size * .7, p.dy - tall - size * .32, p.dx + size * .7, p.dy - tall), Paint()..color = c(i % 3 == 0 ? 0xFF9C4B34 : 0xFFC0603F));
      }
    }
    if (day < .6) {
      final k = 1 - day / .6;
      canvas.drawOval(Rect.fromCenter(center: q, width: w * 1.7, height: w * 1.7 * flat), Paint()
        ..color = const Color(0xFFFFC46A).withValues(alpha: .26 * k * (.4 + .6 * f))..maskFilter = MaskFilter.blur(BlurStyle.normal, math.max(1, w * .16)));
      final warm = Paint()..strokeCap = StrokeCap.round..color = const Color(0xFFFFE2A6).withValues(alpha: k * (.45 + .55 * f))..strokeWidth = (size * .5).clamp(1.2, 3.2);
      canvas.drawPoints(ui.PointMode.points, [for (final o in at) q + Offset(o.dx, o.dy * flat), for (final o in at) q + Offset(-o.dy, o.dx * flat) * 1.15], warm);
    }
  }

  /// Clouds under the plane that move past, nearer ones faster.
  void _clouds(Canvas canvas, _Eye e, Rect r, double day, double dusk, double low) {
    final much = s.widget.clouds ?? .22;
    if (much <= .02 || s.high < 2.6) return;
    final list = <(double, Offset, int)>[], up = math.min(2.4, s.high * .4);
    _grid(e, 13, 190, (c, h) {
      if ((h % 1000) / 1000 > much * .8) return;
      final q = e.spot(c);
      if (r.inflate(150).contains(q)) list.add((e.far(c), q, h));
    }, up: up);
    list.sort((a, b) => b.$1.compareTo(a.$1));
    final white = _mix(_mix(const Color(0xFF26324E), Colors.white, day), const Color(0xFFFFC79A), dusk * .55), grey = _mix(_mix(const Color(0xFF18213A), const Color(0xFFB9CAD6), day), const Color(0xFFB98A95), dusk * .5);
    for (final (d, q, h) in list) {
      if (d < 20) continue;
      final w = (e.focal * (7 + h % 6) / d).clamp(6.0, 150.0), a = (.92 - d / 330).clamp(.2, .88);
      canvas.drawOval(Rect.fromCenter(center: q + Offset(w * .1, w * .32), width: w * 1.3, height: w * .3), Paint()..color = const Color(0xFF0E2536).withValues(alpha: .13 * a));
      for (final (dy, col) in [(w * .07, grey), (0.0, white)]) {
        final p = Paint()..color = col.withValues(alpha: a);
        final path = Path();
        for (var i = 0; i < 6; i++) {
          final x = (i - 2.5) * w * .2, s = w * (.2 + .09 * math.sin(i * 2.1 + h % 9));
          path.addOval(Rect.fromCenter(center: q + Offset(x, dy - s * .3), width: s * 2.1, height: s * 1.35));
        }
        canvas.drawPath(path, p);
      }
    }
  }

  static final Map<String, TextPainter> _texts = {};
  static TextPainter _text(String t, bool star) {
    if (_texts.length > 160) _texts.clear();
    return _texts['$lang$star$t'] ??= TextPainter(
        text: TextSpan(style: txt(14, w: 700, c: const Color(0xFF15303A), h: 1.15), children: [
          if (star) TextSpan(text: String.fromCharCode(Icons.star_rounded.codePoint), style: TextStyle(fontFamily: Icons.star_rounded.fontFamily, fontSize: 15, color: const Color(0xFFB4540A), height: 1)),
          TextSpan(text: star ? ' $t' : t),
        ]),
        textDirection: lang == 'ar' ? TextDirection.rtl : TextDirection.ltr, maxLines: 1, ellipsis: '…')
      ..layout(maxWidth: 170);
  }

  /// Landmarks and holy places in their place, and the names of a few towns.
  void _names(Canvas canvas, _Eye e, Rect r, _Land l) {
    final taken = <Rect>[], taps = <(Rect, Spot?, Holy?)>[];
    final inside = Rect.fromLTRB(r.left + 14, e.horizon - 30, r.right - 14, r.bottom - 34);
    bool free(Rect q) {
      if (s.widget.wing && s.turned != .5 && [q.centerLeft, q.center, q.centerRight, q.bottomLeft, q.bottomRight].any((p) => s.shade?.contains(p) ?? false)) return false;
      if (!inside.contains(q.centerLeft) || !inside.contains(q.centerRight) || taken.any(q.overlaps)) return false;
      taken.add(q.inflate(3));
      return true;
    }

    void tag(String name, Offset at, {bool star = false}) {
      final t = _text(name, star), box = Rect.fromCenter(center: at, width: t.width + 14, height: t.height + 6);
      if (!free(box)) return;
      canvas.drawRRect(RRect.fromRectAndRadius(box, const Radius.circular(8)), Paint()..color = const Color(0xE6FFFDF4));
      t.paint(canvas, box.topLeft + const Offset(7, 3));
    }

    // The airport where one lands comes before all other names.
    final goal = s.widget.goal?.icao;
    _Field? port;
    var far = s.high < 6 ? 45.0 : 0.0;
    for (final f in l.fields) {
      final d = e.far(f.at) * (f.port.icao == goal ? .2 : 1);
      if (d < far && (f.port.size > 1 || f.port.icao == goal) && (f.at - e.at).dot(e.ahead) > 1) (port, far) = (f, d);
    }
    s.nearPort = port == null ? 0 : ((3.2 - s.high) / 1.4).clamp(0.0, 1.0);
    if (port != null) {
      final way = port.landing(s.at, s.track), end = way == null ? port.at : way.$3 ? way.$2.b : way.$2.a;
      if ((end - e.at).dot(e.ahead) > .05) {
        tag(way == null ? port.port.code : tr('{0}, runway {1}', [port.port.code, way.$1]), Offset(e.spot(end).dx, e.horizon - 16));
      }
    }
    final list = [
      for (final x in l.sights)
        if (e.sees(x.$4)) (e.far(x.$4), x)
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    var shown = 0;
    for (final (d, (spot, holy, name, p)) in list) {
      if (shown >= 7) break;
      final q = e.spot(p), w = (e.focal * 11 / d).clamp(26.0, 78.0);
      final box = Rect.fromCenter(center: q - Offset(0, w * .42), width: w, height: w);
      if (!free(box.deflate(w * .1))) continue;
      shown++;
      if (spot != null) {
        world.draw(canvas, [(spot.icon, box.center, w)]);
      } else {
        final m = box.center, k = w * .3;
        canvas.drawCircle(m, k + 2, Paint()..color = Colors.white);
        canvas.drawCircle(m, k, Paint()..color = Color(holy?.latin ?? false ? 0xFF1F4E79 : 0xFF7A1F2B));
        paintCross(canvas, m, k * 1.5, const Color(0xFFF6D98A), latin: holy?.latin ?? false);
      }
      taps.add((box, spot, holy));
      tag(name, Offset(q.dx, box.bottom + 11));
    }
    final towns = [
      for (final (t, p) in l.towns)
        if (t.rank < 7 && e.sees(p)) (e.far(p) * (t.capital ? .5 : 1) * (1 + t.rank * .12), t, p)
    ]..sort((a, b) => a.$1.compareTo(b.$1));
    var n = 0;
    for (final (_, t, p) in towns) {
      if (n >= 5) break;
      final q = e.spot(p), before = taken.length;
      tag(t.name, q + Offset(0, 6 + (e.focal * 4 / e.far(p)).clamp(6.0, 34.0)), star: t.capital);
      if (taken.length > before) n++;
    }
    s.taps = taps;
  }

  /// The blades over a helicopter, and what it stands on. Seen from the seat:
  /// in front under the edge of the disc, or at the door beside its middle.
  void _blades(Canvas canvas, _Eye e, (double, int) rotor, bool pilot, double ease, double day, double pitch) {
    final (reach, count) = rotor;
    final right = ease > .5;
    final out = pilot ? 0.0 : math.min(1.0, 5 * ease * (1 - ease));
    if (out > .97) return;
    // The way one looks, against the nose of the machine.
    final way = (pilot ? s.yaw : (right ? 90 : -90) + s.yaw) * math.pi / 180, q = pitch * math.pi / 180;
    final cw = math.cos(way), sw = math.sin(way), co = math.cos(q), si = math.sin(q);
    canvas.save();
    canvas.translate((right ? -1 : 1) * out * e.mid.dx * 2.2, 0);
    // To the right, to the front and up, in metres from the eye.
    (double, double, double) turn(double x, double y, double z) {
      final u = x * cw - y * sw, d0 = x * sw + y * cw;
      return (u, z * co - d0 * si, d0 * co + z * si);
    }

    Offset? spot(double x, double y, double z) {
      final (u, v, d) = turn(x, y, z);
      return d < .25 ? null : Offset(e.mid.dx + u / d * e.focal, e.mid.dy - v / d * e.focal);
    }

    // What lies before the eye of a flat shape; the rest is cut away.
    Path flat(List<(double, double, double)> l) {
      final p = [for (final (x, y, z) in l) turn(x, y, z)], o = <Offset>[];
      for (var i = 0; i < p.length; i++) {
        final a = p[i], b = p[(i + 1) % p.length];
        Offset at((double, double, double) t) => Offset(e.mid.dx + t.$1 / t.$3 * e.focal, e.mid.dy - t.$2 / t.$3 * e.focal);
        if (a.$3 >= .25) o.add(at(a));
        if ((a.$3 >= .25) != (b.$3 >= .25)) {
          final k = (.25 - a.$3) / (b.$3 - a.$3);
          o.add(at((a.$1 + (b.$1 - a.$1) * k, a.$2 + (b.$2 - a.$2) * k, .25)));
        }
      }
      return o.length < 3 ? Path() : (Path()..addPolygon(o, true));
    }

    // The seat: the pilot sits before the mast, the traveller at his window.
    final hubX = pilot ? 0.0 : (right ? -.55 : .55), hubY = pilot ? -1.7 : -.5;
    final shake = math.sin(s.time * 29) * .006, top = (pilot ? 1.25 : 1.3) + shake;
    (double, double, double) on(double a, double r) => (hubX + math.sin(a) * r, hubY + math.cos(a) * r, top + r * .045);
    Color lit(Color c) => _mix(const Color(0xFF141C28), c, .25 + .75 * day);
    // The disc, as thin as a breath, with a lighter edge.
    canvas.drawPath(flat([for (var i = 0; i < 48; i++) on(i * math.pi / 24, reach)]), Paint()..color = lit(const Color(0xFF39434C)).withValues(alpha: .1));
    final edge = Path();
    Offset? was;
    for (var i = 0; i <= 72; i++) {
      final (x, y, z) = on(i * math.pi / 36, reach * .985);
      final p = spot(x, y, z);
      if (p != null && was != null) edge..moveTo(was.dx, was.dy)..lineTo(p.dx, p.dy);
      was = p;
    }
    canvas.drawPath(edge, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.4..color = lit(const Color(0xFFF2C14E)).withValues(alpha: .4));
    // Each blade is a smear: dark where it is now, and fading behind it.
    for (var n = 0; n < count; n++) {
      final a = s.time * 7.3 + n * 2 * math.pi / count;
      for (var k = 0; k < 5; k++) {
        final b = a - k * .085, w = .2 / reach;
        canvas.drawPath(
            flat([on(b - w * 1.6, reach * .1), on(b - w, reach), on(b + w, reach), on(b + w * 1.6, reach * .1)]), Paint()..color = lit(const Color(0xFF242C33)).withValues(alpha: .34 - k * .062));
      }
    }
    if (!pilot) {
      // Under the door: the step and the skid, or the wheel.
      final side = right ? 1.0 : -1.0;
      List<(double, double, double)> bar(double x0, double y0, double z0, double x1, double y1, double z1, double w) {
        final long = (y1 - y0).abs() > .5;
        return long
            ? [(x0 - w, y0, z0), (x0 + w, y0, z0), (x1 + w, y1, z1), (x1 - w, y1, z1)]
            : [(x0, y0 - w, z0), (x0, y0 + w, z0), (x1, y1 + w, z1), (x1, y1 - w, z1)];
      }

      final dark = Paint()..color = lit(const Color(0xFF59636B)), light = Paint()..color = lit(const Color(0xFFAEB8BF));
      if (s.widget.wheels) {
        canvas.drawPath(flat(bar(side * .25, -1.1, -1.05, side * .95, -1.1, -1.5, .13)), light);
        canvas.drawPath(flat([for (var i = 0; i < 20; i++) (side * .98, -1.1 + math.sin(i * math.pi / 10) * .33, -1.62 + math.cos(i * math.pi / 10) * .33)]), Paint()..color = lit(const Color(0xFF1B2126)));
        canvas.drawPath(flat([for (var i = 0; i < 16; i++) (side * 1.0, -1.1 + math.sin(i * math.pi / 8) * .15, -1.62 + math.cos(i * math.pi / 8) * .15)]), light);
      } else {
        for (final y in const [-1.25, .85]) {
          canvas.drawPath(flat(bar(side * .2, y, -1.0, side * 1.22, y, -1.72, .045)), dark);
        }
        canvas.drawPath(flat(bar(side * 1.24, -1.9, -1.76, side * 1.24, 1.7, -1.76, .055)), dark);
        canvas.drawPath(flat(bar(side * 1.23, -1.9, -1.74, side * 1.23, 1.7, -1.74, .022)), light);
        canvas.drawPath(flat(bar(side * 1.24, 1.68, -1.76, side * 1.24, 2.25, -1.5, .055)), dark);
      }
    }
    canvas.restore();
  }

  /// The door of a helicopter: one large pane, a thin dark frame and a handle.
  void _door(Canvas canvas, Size z, RRect hole, double day) {
    final all = Offset.zero & z, dim = .5 + .5 * day;
    Color c(int v) => _mix(const Color(0xFF11181F), Color(v), dim);
    canvas.drawPath(Path.combine(PathOperation.difference, Path()..addRect(all), Path()..addRRect(hole)),
        Paint()..shader = ui.Gradient.linear(all.topLeft, all.bottomRight, [c(0xFF6B747B), c(0xFF454D54)]));
    canvas.drawRRect(hole.inflate(3), Paint()..style = PaintingStyle.stroke..strokeWidth = 8..color = c(0xFF1C2227));
    canvas.drawRRect(hole.inflate(8), Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = c(0xFF8D979F));
    for (var i = 0; i < 6; i++) {
      for (final y in [6.5, z.height - 6.5]) {
        canvas.drawCircle(Offset(z.width * (i + .5) / 6, y), 1.7, Paint()..color = c(0xFFA7B0B7));
      }
    }
  }

  /// The wing of this very kind of plane, built from its real measures and
  /// seen from the seat. The front edge always points the way the plane flies.
  void _wing(Canvas canvas, Rect r, _Eye e, double day, double dusk, double ease) {
    // It leaves the picture while the head turns to the front.
    final out = math.min(1.0, 5 * ease * (1 - ease)), right = ease > .5;
    if (out > .97) return;
    final x = s.widget.shape, q = (-9.5 - 2.5 * (s.high / 11) + s.tilt) * math.pi / 180, co = math.cos(q), si = math.sin(q);
    final turn = s.yaw * math.pi / 180, cy = math.cos(turn), sy = math.sin(turn);
    // The eye: at the window, some metres behind the end of the wing, and
    // higher than a low wing.
    final ahead = x.root + (s.widget.behind - (x.high ? 3.6 : x.span < 12 ? 4.1 : x.span < 20 ? 3.2 : 0)).clamp(-x.root * .7, 16.0), over = x.high ? -1.15 : 1.55 + x.body * .22;
    final bump = math.sin(s.time * 1.3) * .05 + math.sin(s.time * 3.1) * .02;
    canvas.save();
    canvas.translate((right ? -1 : 1) * out * r.width * 1.1, 0);
    Offset? at(double side, double fore, double up) {
      // Looking to the right the nose of the plane is on the left, and the other way round.
      final a0 = side - x.body + .35, w0 = (right ? -1 : 1) * (fore + ahead), a = a0 * cy + w0 * sy, w = w0 * cy - a0 * sy;
      final z = up - over, d = a * co + z * si;
      if (d < .12) return null;
      return Offset(e.mid.dx + w / d * e.focal, e.mid.dy - (z * co - a * si) / d * e.focal);
    }

    double rise(double k) => x.rise(k) + bump * k * k * x.span / 12;
    Offset? on(double k, double chord, [double up = 0]) => at(x.out(k), x.front(k) - x.depth(k) * chord, rise(k) + up);
    Color lit(Color c) => _mix(_mix(const Color(0xFF182338), c, .25 + .75 * day), const Color(0xFFFFB27A), dusk * .22);
    void fill(List<Offset?> l, Color c) {
      final p = [for (final o in l) if (o != null) o];
      if (p.length > 2) canvas.drawPath(Path()..addPolygon(p, true), Paint()..color = lit(c));
    }

    void line(List<Offset?> l, Color c, double w) {
      final p = [for (final o in l) if (o != null) o];
      if (p.length > 1) canvas.drawPath(Path()..addPolygon(p, false), Paint()..style = PaintingStyle.stroke..strokeWidth = w..strokeJoin = StrokeJoin.round..strokeCap = StrokeCap.round..color = lit(c));
    }

    final steps = [for (var i = 0; i <= 24; i++) .02 + .98 * i / 24];
    final skin = x.high ? const Color(0xFFB4BEC7) : const Color(0xFFDCE3E9);
    // Engines hang below and before the front edge.
    final prop = x.high || x.span < 20;
    for (final m in x.engines) {
      final k = (m - x.body) / (x.span / 2 - x.body), t = x.thick, f = x.front(k), z = rise(k) - (prop ? .1 : t * .62), len = prop ? 2.2 : t * 1.15;
      if (prop) {
        // A propeller that turns, before its engine.
        fill([at(m - t / 2, f + len, z), at(m + t / 2, f + len, z), at(m + t / 2, f - x.depth(k) * .98, z - .15), at(m - t / 2, f - x.depth(k) * .98, z - .15)], const Color(0xFFE9EDF0));
        final hub = at(m, f + len + .25, z), rim = at(m, f + len + .25, z + (x.high ? 1.95 : 1.2));
        if (hub != null && rim != null) {
          final h = (hub - rim).distance;
          canvas.drawOval(Rect.fromCenter(center: hub, width: h * .5, height: h * 2), Paint()..color = const Color(0xFF39434C).withValues(alpha: .22));
          for (var n = 0; n < 6; n++) {
            final a = s.time * 23 + n * math.pi / 3;
            canvas.drawLine(hub, hub + Offset(math.cos(a) * h * .25, math.sin(a) * h), Paint()..strokeWidth = 2..color = const Color(0xFF2B333A).withValues(alpha: .3));
          }
          canvas.drawCircle(hub, h * .09, Paint()..color = lit(const Color(0xFFD9DEE2)));
        }
        continue;
      }
      List<Offset?> ring(double fore, double size) => [for (var n = 0; n <= 14; n++) at(m + math.cos(n * math.pi / 7) * t / 2 * size, f + fore, z + math.sin(n * math.pi / 7) * t / 2 * size)];
      for (var n = 0; n < 8; n++) {
        final a = ring(-t * .6 + (len + t * .6) * n / 8, 1 - .1 * (1 - n / 8)), b = ring(-t * .6 + (len + t * .6) * (n + 1) / 8, 1 - .1 * (1 - (n + 1) / 8));
        for (var g = 0; g < 7; g++) {
          final shade = .5 + .5 * math.sin((g + .5) * math.pi / 7);
          fill([a[g], a[g + 1], b[g + 1], b[g]], n == 7 ? const Color(0xFFC9D2D9) : Color.lerp(const Color(0xFF9FACB7), const Color(0xFFF7F9FA), shade)!);
        }
      }
    }
    // The skin in strips from the cabin to the tip: the front edge of bare
    // metal, the box of the wing, and the flaps at the back.
    for (var i = 0; i < 24; i++) {
      final a = steps[i], b = steps[i + 1];
      Color c(Color base, double d) => Color.lerp(base, const Color(0xFF93A2AF), d + .12 * (1 - b))!;
      fill([on(a, 0), on(b, 0), on(b, .13), on(a, .13)], const Color(0xFFF6F8FA));
      fill([on(a, .125), on(b, .125), on(b, .45), on(a, .45)], c(skin, .02));
      fill([on(a, .445), on(b, .445), on(b, .73), on(a, .73)], c(skin, .14));
      fill([on(a, .725), on(b, .725), on(b, 1), on(a, 1)], c(skin, .3));
    }
    const seam = Color(0xFF7C8D9B);
    line([for (final k in steps) on(k, .13)], seam, .9);
    line([for (final k in steps) on(k, .73)], seam, 1.5);
    line([for (final k in steps) on(k, 1)], const Color(0xFF6B7C8A), 1.3);
    line([for (final k in steps) on(k, 0)], const Color(0xFFFFFFFF), 2.4);
    // Two flaps and the aileron; the spoilers before them.
    for (final k in [x.bendAt * .97, x.bendAt + (1 - x.bendAt) * .56, .95]) {
      line([on(k, .73), on(k, 1)], seam, 1.5);
    }
    if (!x.high && x.span > 20) {
      final from = x.bendAt * 1.06, to = x.bendAt + (1 - x.bendAt) * .54;
      line([for (var n = 0; n <= 8; n++) on(from + (to - from) * n / 8, .58)], seam, .9);
      for (var n = 0; n <= 5; n++) {
        final k = from + (to - from) * n / 5;
        line([on(k, .58), on(k, .72)], seam, .9);
      }
      // The small canoes under the flaps that carry them stick out behind.
      for (final k in [x.bendAt * .62, x.bendAt + (1 - x.bendAt) * .16, x.bendAt + (1 - x.bendAt) * .42]) {
        final m = x.out(k), f = x.front(k) - x.depth(k), z = rise(k), w = x.end * .13;
        fill([at(m - w, f + .1, z), at(m + w, f + .1, z), at(m + w * .5, f - x.end * .24, z - .1), at(m, f - x.end * .33, z - .12), at(m - w * .5, f - x.end * .24, z - .1)], const Color(0xFFC3CDD5));
      }
    }
    _tip(x, at, fill, line, rise(1));
    final edge = [for (final k in steps) on(k, 0), for (final k in steps.reversed) on(k, 1)].whereType<Offset>().toList();
    if (edge.length > 2) s.shade = Path()..addPolygon(edge, true);
    final lamp = at(x.span / 2, x.front(1), rise(1));
    if (lamp != null && day < .7) {
      // Green on the right wing, red on the left one, and the white flash.
      final col = right ? const Color(0xFF45F08A) : const Color(0xFFFF4B3E);
      canvas.drawCircle(lamp, 9, Paint()..shader = ui.Gradient.radial(lamp, 9, [col, col.withValues(alpha: 0)]));
      if ((s.time % 1.4) < .12) canvas.drawCircle(lamp, 24, Paint()..shader = ui.Gradient.radial(lamp, 24, const [Color(0xEEFFFFFF), Color(0x00FFFFFF)]));
    }
    canvas.restore();
  }

  void _tip(WingShape x, Offset? Function(double, double, double) at, void Function(List<Offset?>, Color) fill, void Function(List<Offset?>, Color, double) line, double z) {
    final m = x.span / 2, f = x.front(1), c = x.end, col = s.widget.tail ?? const Color(0xFF2E6F9E);
    // A blade: it rises by [h], leans out by [o] and is swept back by [b].
    void blade(double h, double o, double b, double top, {double from = 0, double bow = .25}) {
      final fore = <Offset?>[], aft = <Offset?>[];
      for (var n = 0; n <= 10; n++) {
        final k = n / 10, up = math.pow(k, 1 + bow * 3).toDouble(), side = 1 - math.pow(1 - k, 1 + bow * 3).toDouble();
        fore.add(at(m + o * side, f - from * c - b * k, z + h * up));
        aft.add(at(m + o * side, f - c - (b + from * c + top - c) * k, z + h * up));
      }
      fill([...fore, ...aft.reversed], col);
      line(fore, const Color(0xFFFFFFFF), 1.6);
    }

    switch (x.tip) {
      case Tip.none:
        break;
      case Tip.fence:
        final h = x.span > 60 ? 1.2 : .75;
        fill([at(m, f + .1, z), at(m, f - c * .55, z + h), at(m, f - c * 1.25, z + h * .85), at(m, f - c * 1.1, z), at(m, f - c * 1.25, z - h * .8), at(m, f - c * .6, z - h)], col);
      case Tip.shark:
        blade(2.35, .75, 1.7, .55, bow: .35);
      case Tip.blended:
        blade(x.span > 30 ? 2.4 : 1.5, .6, x.span > 30 ? 1.7 : 1.1, .55, bow: .28);
      case Tip.split:
        blade(-1.15, .7, 1.3, .35, from: .15, bow: .05);
        blade(2.45, .85, 1.6, .45, bow: .15);
      case Tip.canted:
        blade(1.75, 1.0, 1.7, .9, bow: .02);
      case Tip.raked:
        blade(x.flex * .16, 2.6, 3.3, .35, bow: .02);
      case Tip.bow:
        blade(2.3, 2.0, 2.9, .45, bow: .45);
    }
  }

  /// A direction in the cockpit: degrees to the right of the nose, and up.
  static _P _at(double side, double up) {
    final a = side * math.pi / 180, h = up * math.pi / 180;
    return _P(math.sin(a) * math.cos(h), math.cos(a) * math.cos(h), math.sin(h));
  }

  /// The cockpit around the pilot. It stands still while the head turns: glass
  /// in front and at both sides, the roof with its switches, the side desks,
  /// and the screens in front.
  void _cockpit(Canvas canvas, Size z, double day) {
    final f = lens(z), m0 = front(z), a = s.yaw * math.pi / 180, p = s.tilt * math.pi / 180;
    final right = _P(math.cos(a), -math.sin(a), 0), ahead = _P(math.sin(a) * math.cos(p), math.cos(a) * math.cos(p), math.sin(p)), up = _P(-math.sin(a) * math.sin(p), -math.cos(a) * math.sin(p), math.cos(p));
    final glow = 1 - day * .55;
    Color c(int v) => _mix(const Color(0xFF0A0F14), Color(v), .32 + .68 * day);
    // A shape given by directions, with its edges following the round of the
    // view, and without what lies behind the head.
    Path shape(List<(double, double)> l) {
      final out = <_P>[];
      for (var i = 0; i < l.length; i++) {
        final u = l[i], v = l[(i + 1) % l.length], n = math.max(1, ((v.$1 - u.$1).abs() / 6).ceil());
        for (var k = 0; k < n; k++) {
          out.add(_at(u.$1 + (v.$1 - u.$1) * k / n, u.$2 + (v.$2 - u.$2) * k / n));
        }
      }
      final cut = _Land._cut(out, ahead, .12);
      if (cut.length < 3) return Path();
      return Path()
        ..addPolygon([for (final d in cut) m0 + Offset(d.dot(right) / d.dot(ahead) * f, -d.dot(up) / d.dot(ahead) * f)], true);
    }

    List<(double, double)> flip(List<(double, double)> l) => [for (final (x, y) in l) (-x, y)];
    final pit = s.widget.pit ?? cockpitOf(null);
    // Large glass comes first: what lies outside matters more than the walls.
    final panes = switch (pit.panes) {
      Panes.six => const [
          [(1.0, 37.0), (33.0, 35.5), (39.8, -20.0), (0.8, -20.0)],
          [(35.3, 35.0), (68.4, 33.0), (77.0, -23.5), (42.0, -21.8)],
          [(70.8, 32.5), (93.0, 28.0), (114.0, -6.0), (111.0, -20.0), (79.4, -24.0)],
        ],
      Panes.four => const [
          [(1.0, 37.0), (42.3, 35.5), (51.8, -21.5), (0.8, -20.0)],
          [(44.8, 35.5), (89.0, 31.0), (111.0, -3.0), (106.0, -22.0), (54.4, -24.0)],
        ],
      Panes.bubble => const [
          [(1.1, 41.0), (47.0, 39.0), (59.0, 4.0), (57.0, -30.0), (31.0, -33.0), (25.5, -18.5), (1.1, -17.2)],
          [(62.5, 37.0), (103.0, 33.0), (116.0, -8.0), (112.0, -44.0), (70.0, -44.0), (62.0, -30.0), (64.0, 4.0)],
          [(30.0, -37.0), (56.0, -34.0), (62.0, -50.0), (46.0, -60.0), (31.0, -58.0)],
          [(13.0, 46.0), (45.0, 44.0), (50.0, 66.0), (15.0, 70.0)],
        ],
      Panes.one => const [
          [(53.0, 36.0), (101.0, 32.0), (107.0, -30.0), (57.0, -27.0)],
        ],
    };
    final glass = [
      for (final q in panes) ...[shape(q), shape(flip(q))],
      if (pit.panes == Panes.one) shape(const [(-49, 36), (49, 36), (54, -20), (-54, -20)]),
      if (pit.brows)
        for (final q in const [[(26.0, 46.0), (40.0, 44.0), (41.0, 38.0), (26.0, 39.0)], [(45.0, 43.5), (60.0, 41.0), (61.0, 35.5), (45.0, 37.5)]]) ...[shape(q), shape(flip(q))],
    ];
    final frame = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect((Offset.zero & z).inflate(4));
    for (final g in glass) {
      frame.addPath(g, Offset.zero);
    }
    final wall = Color(pit.wall);
    Color wallAt(double k) => _mix(const Color(0xFF0A0F14), k > 1 ? _mix(wall, Colors.white, k - 1) : _mix(Colors.black, wall, k), .2 + .8 * day);
    final level = m0.dy + f * math.tan(p.clamp(-1.2, 1.2));
    void walls() {
      canvas.drawPath(frame, Paint()..shader = ui.Gradient.linear(Offset(0, level - f * .9), Offset(0, level + f * .9), [wallAt(.75), wallAt(1.08), wallAt(.72), wallAt(.42)], const [0, .28, .55, 1]));
      if (pit.mask) {
        canvas.save();
        canvas.clipPath(frame);
        for (final g in glass) {
          canvas.drawPath(g, Paint()..style = PaintingStyle.stroke..strokeWidth = 34..strokeJoin = StrokeJoin.round..color = c(0xFF23292F));
        }
        canvas.restore();
      }
      for (final g in glass) {
        canvas.drawPath(g, Paint()..style = PaintingStyle.stroke..strokeWidth = 7..strokeJoin = StrokeJoin.round..color = c(0xFF3A434B));
        canvas.drawPath(g, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..strokeJoin = StrokeJoin.round..color = const Color(0xFF11161B));
      }
    }

    if (s.nearPort <= 0) {
      walls();
    } else {
      // With two eyes one sees past the post in the middle, and there lies the runway.
      final post = shape(const [(-2.4, 36), (2.4, 36), (2.2, -19.4), (-2.2, -19.4)]);
      canvas.save();
      canvas.clipPath(Path.combine(PathOperation.difference, Path()..addRect((Offset.zero & z).inflate(4)), post));
      walls();
      canvas.restore();
      canvas.saveLayer(post.getBounds(), Paint()..color = Colors.white.withValues(alpha: 1 - .86 * s.nearPort));
      canvas.clipPath(post);
      walls();
      canvas.restore();
    }
    // The roof with its rows of switches; between the roof windows of a
    // helicopter there is only a narrow one.
    final heli = pit.board == Board.heli;
    canvas.drawPath(shape(heli ? const [(-9, 45), (9, 45), (11, 76), (-11, 76)] : const [(-18, 40), (18, 40), (25, 76), (-25, 76)]), Paint()..color = _mix(wallAt(.5), c(0xFF2A3138), .5));
    for (var row = 0; row < 6; row++) {
      for (var n = heli ? 2 : 0; n < (heli ? 5 : 7); n++) {
        final x = -15.6 + n * 5.2, y = (heli ? 48.0 : 43.0) + row * 5.2, on = (row * 5 + n * 3) % 7;
        canvas.drawPath(shape([(x - 1.7, y - 1.6), (x + 1.7, y - 1.6), (x + 1.7, y + 1.6), (x - 1.7, y + 1.6)]),
            Paint()..color = on == 0 ? const Color(0xFF63D98C).withValues(alpha: .55 + .4 * glow) : on == 3 ? const Color(0xFFFFC04D).withValues(alpha: .5 + .4 * glow) : c(0xFF59646E));
      }
    }
    // The desks at both sides, with the stick and a shelf for maps.
    for (final side in heli ? const <double>[] : const [1.0, -1.0]) {
      Path desk(List<(double, double)> l) => shape(side > 0 ? l : flip(l));
      canvas.drawPath(desk(const [(47, -31), (112, -28), (118, -62), (50, -58)]), Paint()..color = wallAt(.5));
      canvas.drawPath(desk(const [(47, -31), (112, -28), (112, -30), (47, -33.5)]), Paint()..color = wallAt(.85));
      canvas.drawPath(desk(const [(76, -34), (98, -33), (99, -47), (77, -48)]), Paint()..color = c(0xFFE9E4D6));
      for (final y in const [-37.0, -40.0, -43.0]) {
        canvas.drawPath(desk([(79, y), (95, y + .6), (95, y - .1), (79, y - .7)]), Paint()..color = c(0xFF9AA3AA));
      }
      if (pit.grip == Grip.stick) {
        canvas.drawPath(desk(const [(56, -45), (66, -45), (67, -51), (55, -51)]), Paint()..color = c(0xFF1C2227));
        canvas.drawPath(desk(const [(59, -28), (63.5, -28), (63, -47), (59, -47)]), Paint()..color = c(0xFF15191D));
        canvas.drawPath(desk(const [(58.4, -26.5), (64.2, -26.5), (63.8, -33), (58.8, -33)]), Paint()..color = c(0xFF2F373E));
        canvas.drawPath(desk(const [(60.2, -27.6), (62.2, -27.6), (62.2, -29.2), (60.2, -29.2)]), Paint()..color = const Color(0xFFE5533D));
      } else if (pit.grip != Grip.bar) {
        // The small wheel that steers on the ground.
        canvas.drawPath(desk(const [(57, -36), (66, -36), (68, -39), (66, -42), (57, -42), (55, -39)]), Paint()..color = c(0xFF1C2227));
        canvas.drawPath(desk(const [(59.5, -37.6), (63.5, -37.6), (64, -39), (63.5, -40.4), (59.5, -40.4), (59, -39)]), Paint()..color = wallAt(.7));
      }
    }
    _board(canvas, z, glow, c, pit);
  }

  /// The board with the screens stands like a wall before the pilot; turning
  /// the head shows it from the side.
  void _board(Canvas canvas, Size z, double glow, Color Function(int) c, Cockpit pit) {
    final f = lens(z), m0 = front(z), a = s.yaw * math.pi / 180, p = s.tilt * math.pi / 180;
    final sa = math.sin(a), ca = math.cos(a), sp = math.sin(p), cp = math.cos(p);
    (double, double, double) at(double x, double y) {
      final u = (x - m0.dx) / f, v = -(y - m0.dy) / f;
      final cx = u * ca - sa, cz = u * sa * cp + ca * cp + v * sp, cy = -u * sa * sp - ca * sp + v * cp;
      return (m0.dx * cz + f * cx, m0.dy * cz - f * cy, cz);
    }

    bool before(Rect r) => [r.topLeft, r.topRight, r.bottomLeft, r.bottomRight].every((o) => at(o.dx, o.dy).$3 > .06);
    // Wide enough for the whole cockpit, whatever the screen.
    final heli = pit.board == Board.heli;
    final m = m0.dx, half = f * (heli ? .43 : .95), w0 = m - half, w1 = m + half, low = m0.dy + f * .355;
    if (!before(Rect.fromLTRB(m - f * .1, low, m + f * .1, low + 10))) return;
    final (ox, oy, ow) = at(0, 0);
    final (xx, xy, xw) = at(1, 0);
    final (yx, yy, yw) = at(0, 1);
    canvas.save();
    canvas.transform(Float64List.fromList([xx - ox, xy - oy, 0, xw - ow, yx - ox, yy - oy, 0, yw - ow, 0, 0, 1, 0, ox, oy, 0, ow]));
    // Only what is before the head, also when it is turned far.
    final t = s.yaw.abs() < 20 ? double.infinity : f * math.tan((83 - s.yaw.abs()) * math.pi / 180);
    final (left0, right0) = (s.yaw > 0 ? math.max(w0, m - t) : w0, s.yaw < 0 ? math.min(w1, m + t) : w1);
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(left0, low - 30, right0, low + f * 1.5));
    if (heli) {
      // The board stands on a narrow foot, so that the feet and the ground are seen.
      canvas.clipPath(Path()
        ..addPolygon([Offset(w0, low - 30), Offset(w1, low - 30), Offset(w1, low + .3 * f), Offset(m + .2 * f, low + .42 * f), Offset(m + .23 * f, low + 1.5 * f), Offset(m - .23 * f, low + 1.5 * f), Offset(m - .2 * f, low + .42 * f), Offset(w0, low + .3 * f)], true));
    }
    canvas.drawRect(Rect.fromLTRB(left0, low + 20, right0, low + f * 1.5), Paint()..shader = ui.Gradient.linear(Offset(0, low + 20), Offset(0, low + f), [c(pit.panel), _mix(c(pit.panel), Colors.black, .5)]));
    // The black shade over the screens.
    final hood = Path()..moveTo(left0, low + 46);
    for (var i = 0; i <= 24; i++) {
      final x = left0 + (right0 - left0) * i / 24, k = (x - m) / half;
      hood.lineTo(x, low - 9 + 26 * k * k);
    }
    hood
      ..lineTo(right0, low + 46)
      ..close();
    canvas.drawPath(hood, Paint()..shader = ui.Gradient.linear(Offset(0, low - 10), Offset(0, low + 44), [c(0xFF2B3138), c(0xFF171B20)]));
    final w = math.min(z.width, f * 1.5);
    final h = s.widget.here, ft = s.high * 1000 / .3048;
    final values = [(tr('Speed'), h.kmh == null ? '–' : speedText(h.kmh! / 1.852)), (tr('Heading'), '${(s.track.round() % 360).toString().padLeft(3, '0')}°'), (tr('Altitude'), altText(ft.round()))];
    final cell = math.min(heli ? .27 * f : w * .3, 118.0);
    for (final (i, (k, v)) in values.indexed) {
      final r = Rect.fromCenter(center: Offset(m + (i - 1) * (cell + 4), low + 19), width: cell, height: 30);
      if (!before(r)) continue;
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(5)), Paint()..color = const Color(0xFF05080A));
      _put(canvas, k, r.topCenter + const Offset(0, 6.5), 9.5, const Color(0xFF9DB0BC), cell - 6);
      _put(canvas, v, r.bottomCenter - const Offset(0, 10), 14, pit.amber ? const Color(0xFFFFC04D) : const Color(0xFFF3F7FA), cell - 6);
    }
    final t0 = low + 38;
    bool shown(Rect r) => before(r) && r.right > left0 && r.left < right0;
    Rect area(double x0, double x1, double y0, double y1) => Rect.fromLTRB(m + x0 * f, t0 + y0 * f, m + x1 * f, t0 + y1 * f);

    /// A screen with one or two pictures, given by letters: h horizon, n map,
    /// e engines, s systems.
    void screen(double x0, double x1, double y0, double y1, String kind) {
      final r = area(x0, x1, y0, y1);
      if (!shown(r)) return;
      canvas.drawRRect(RRect.fromRectAndRadius(r.inflate(9), const Radius.circular(12)), Paint()..color = const Color(0xFF6FB8E8).withValues(alpha: .09 * glow));
      canvas.drawRRect(RRect.fromRectAndRadius(r.inflate(3), const Radius.circular(6)), Paint()..color = const Color(0xFF12171C));
      canvas.drawRect(r, Paint()..color = const Color(0xFF020507));
      final part = r.width / kind.length;
      for (var i = 0; i < kind.length; i++) {
        final q = Rect.fromLTWH(r.left + i * part, r.top, part, r.height).deflate(kind.length > 1 ? 1 : 0);
        switch (kind[i]) {
          case 'h':
            _horizonGlass(canvas, q);
          case 'n':
            _mapGlass(canvas, q);
          case 'e':
            _engineGlass(canvas, q, pit.levers.clamp(1, 4));
          default:
            _systemGlass(canvas, q);
        }
      }
    }

    void both(double x0, double x1, double y0, double y1, String kind) {
      screen(-x1, -x0, y0, y1, kind.split('').reversed.join());
      screen(x0, x1, y0, y1, kind);
    }

    void dial(double x, double y, double size, double k, [bool level = false]) {
      final r = area(x - size, x + size, y - size, y + size);
      if (!shown(r)) return;
      final o = r.center, q = r.width / 2;
      canvas.drawCircle(o, q + 2, Paint()..color = c(0xFF2A3036));
      canvas.drawCircle(o, q, Paint()..color = const Color(0xFF07090B));
      if (level) {
        canvas.save();
        canvas.clipPath(Path()..addOval(r.deflate(1.5)));
        _horizonGlass(canvas, r);
        canvas.restore();
        return;
      }
      // The numbers of round dials are lit from inside at night.
      final ink = Paint()..color = _mix(const Color(0xFFE9EEF0), const Color(0xFFFFE2AE), glow - .45)..strokeWidth = 1;
      for (var i = 0; i < 9; i++) {
        final u = Offset.fromDirection(math.pi * (.75 + 1.5 * i / 8));
        canvas.drawLine(o + u * (q * .78), o + u * (q * .94), ink);
      }
      final way = Offset.fromDirection(math.pi * (.75 + 1.5 * (k + .008 * math.sin(s.time * 1.3 + x * 40 + y * 17))));
      canvas.drawLine(o - way * (q * .16), o + way * (q * .72), ink..strokeWidth = 1.8..strokeCap = StrokeCap.round);
      canvas.drawCircle(o, q * .1, ink);
    }

    void dials(double x, double y, double size, double k) {
      dial(-x, y, size, k);
      dial(x, y, size, k);
    }

    switch (pit.board) {
      case Board.heli:
        screen(-.4, -.17, 0, .2, 'h');
        screen(.17, .4, 0, .2, 'n');
        for (final (n, y) in const [(0, .045), (1, .15)]) {
          dials(.095, y, .045, .62 - n * .1);
        }
        dial(0, .1, .045, .7);
        screen(-.1, .1, .235, .33, 'e');
      case Board.airbus:
        screen(-.11, .11, 0, .22, 'e');
        screen(-.11, .11, .25, .47, 's');
        both(.14, .38, 0, .24, 'n');
        both(.405, .645, 0, .24, 'h');
      case Board.boeing:
        screen(-.115, .115, 0, .23, 'e');
        screen(-.115, .115, .27, .49, 's');
        both(.145, .38, 0, .235, 'n');
        both(.405, .64, 0, .235, 'h');
      case Board.eight:
        screen(-.095, .095, 0, .24, 'e');
        screen(-.095, .095, .265, .49, 's');
        both(.12, .3, .265, .49, 's');
        both(.12, .33, 0, .24, 'n');
        both(.355, .565, 0, .24, 'h');
      case Board.giant:
        screen(-.165, .165, 0, .225, 'es');
        screen(-.165, .165, .25, .475, 'ss');
        both(.19, .62, 0, .235, 'nh');
        both(.645, .9, 0, .235, 's');
      case Board.broad:
        both(.012, .325, 0, .23, 'en');
        both(.35, .665, 0, .23, 'hs');
        screen(-.155, .155, .26, .47, 'ss');
      case Board.four:
        both(.012, .325, 0, .23, 'en');
        both(.35, .665, 0, .23, 'hs');
      case Board.five:
        screen(-.095, .095, 0, .24, 'e');
        both(.12, .31, 0, .24, 'n');
        both(.335, .525, 0, .24, 'h');
      case Board.row:
        screen(-.165, -.01, 0, .21, 'e');
        screen(.01, .165, 0, .21, 's');
        both(.19, .35, 0, .21, 'n');
        both(.375, .535, 0, .21, 'h');
      case Board.mixed:
        screen(-.085, .085, 0, .145, 'e');
        screen(-.085, .085, .17, .315, 's');
        both(.29, .43, 0, .14, 'h');
        both(.29, .43, .165, .305, 'n');
        for (final (n, y) in const [(0, .065), (1, .2)]) {
          dials(.225, y, .048, .3 + n * .25);
          dials(.5, y, .048, .65 - n * .2);
          dials(.145, y, .024, .5);
        }
        dials(.605, .065, .04, .4);
      case Board.dials:
        for (var n = 0; n < 2; n++) {
          for (var y = 0; y < 4; y++) {
            dial(-.04 + n * .08, .036 + y * .08, .034, .72 - y * .11);
          }
        }
        for (final d in const [-1.0, 1.0]) {
          dial(d * .33, .07, .07, 0, true);
          dial(d * .33, .225, .07, .5);
        }
        for (final (n, y) in const [(0, .065), (1, .2)]) {
          dials(.2, y, .05, .35 + n * .2);
          dials(.46, y, .05, .6 - n * .2);
          dials(.575, y, .038, .3 + n * .3);
        }
      case Board.small:
        for (var n = 0; n < 6; n++) {
          dial(-.44 + (n % 3) * .165, .085 + (n ~/ 3) * .17, .075, .3 + n * .08, n == 1);
        }
        screen(.03, .21, .0, .09, 's');
        screen(.03, .21, .11, .2, 'n');
        for (var n = 0; n < 4; n++) {
          dial(.3 + (n % 2) * .13, .07 + (n ~/ 2) * .14, .055, .35 + n * .12);
        }
    }

    // Between the pilots: the levers of the engines.
    final low1 = pit.board == Board.small ? .33 : .54, desk = area(-.17, .17, low1, low1 + .8);
    if (shown(desk)) {
      if (heli) {
        // The radios on the foot of the board.
        for (var k = 0; k < 4; k++) {
          final r = area(-.13, .13, .4 + k * .1, .48 + k * .1);
          canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(.01 * f)), Paint()..color = c(0xFF14191D));
          canvas.drawRect(area(-.115, .02, .415 + k * .1, .455 + k * .1), Paint()..color = _mix(const Color(0xFF3A2A10), const Color(0xFFFFC04D), k == 0 ? .5 : .22));
          canvas.drawCircle(area(.05, .07, .425 + k * .1, .455 + k * .1).center, .014 * f, Paint()..color = c(0xFF8E979E));
          canvas.drawCircle(area(.09, .11, .425 + k * .1, .455 + k * .1).center, .014 * f, Paint()..color = c(0xFF8E979E));
        }
      } else if (pit.board == Board.small) {
        for (final (x, v) in const [(-.03, 0xFF15191D), (.05, 0xFFC23B2E)]) {
          final o = Offset(m + x * f, t0 + low1 * f);
          canvas.drawCircle(o, .032 * f, Paint()..color = c(0xFF2A3036));
          canvas.drawCircle(o, .024 * f, Paint()..color = c(v));
        }
      } else {
        canvas.drawRRect(RRect.fromRectAndRadius(desk, Radius.circular(.03 * f)), Paint()..color = _mix(c(pit.panel), Colors.white, .08));
        canvas.drawRRect(RRect.fromRectAndRadius(desk.deflate(.02 * f), Radius.circular(.02 * f)), Paint()..color = _mix(c(pit.panel), Colors.black, .45));
        final all = pit.levers + (pit.props ? 2 : 0), step = all > 2 ? .062 : .075;
        for (var n = 0; n < all; n++) {
          final x = m + (n - (all - 1) / 2) * step * f, y = t0 + (low1 + .09) * f, fuel = n >= pit.levers;
          canvas.drawLine(Offset(x, y - .03 * f), Offset(x, y + .2 * f), Paint()..strokeWidth = .012 * f..color = const Color(0xFF07090B));
          canvas.drawLine(Offset(x, y + .05 * f), Offset(x, y + .16 * f), Paint()..strokeWidth = .022 * f..color = c(0xFF8E979E));
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, y + .045 * f), width: .05 * f, height: .045 * f), Radius.circular(.012 * f)),
              Paint()..color = c(fuel ? 0xFFC23B2E : pit.grip == Grip.stick ? 0xFF2B3238 : 0xFFDDE1E2));
        }
        // The small keyboards behind them.
        for (final d in const [-1.0, 1.0]) {
          for (var k = 0; k < 12; k++) {
            canvas.drawRect(area(d * .08 + (k % 4 - 2) * .032 + .004, d * .08 + (k % 4 - 1) * .032 - .004, low1 + .36 + (k ~/ 4) * .035, low1 + .385 + (k ~/ 4) * .035), Paint()..color = c(0xFF7E888F));
          }
        }
      }
    }

    // What the pilots hold, or the table that folds out in its place.
    if (heli) {
      canvas.restore();
      for (final d in const [-1.0, 1.0]) {
        if (!before(area(d * .52 - .12, d * .52 + .12, .1, .8))) continue;
        Offset q(double a, double b) => Offset(m + (d * .52 + d * a) * f, t0 + b * f);
        final dark = c(0xFF1D2328), line = Paint()..style = PaintingStyle.stroke..strokeCap = StrokeCap.round;
        // The stick between the knees, bent to the hand.
        final stick = Path()
          ..moveTo(q(-.01, .95).dx, q(-.01, .95).dy)
          ..quadraticBezierTo(q(.05, .55).dx, q(.05, .55).dy, q(.0, .3).dx, q(.0, .3).dy);
        canvas.drawPath(stick, line..strokeWidth = .034 * f..color = _mix(dark, Colors.white, .3));
        canvas.drawPath(stick, line..strokeWidth = .024 * f..color = _mix(dark, Colors.white, .12));
        canvas.drawLine(q(.0, .33), q(-.012, .2), line..strokeWidth = .06 * f..color = dark);
        canvas.drawCircle(q(-.02, .19), .011 * f, Paint()..color = const Color(0xFFE5533D));
        canvas.drawCircle(q(.008, .185), .009 * f, Paint()..color = c(0xFFB7C0C6));
        // The pedals before the glass at the feet.
        for (final x in const [-.1, .07]) {
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromLTRB(math.min(q(x, 0).dx, q(x + .07, 0).dx), t0 + .43 * f, math.max(q(x, 0).dx, q(x + .07, 0).dx), t0 + .5 * f), Radius.circular(.012 * f)), Paint()..color = c(0xFF7D878E));
        }
      }
    }
    for (final d in heli ? const <double>[] : const [-1.0, 1.0]) {
      if (pit.grip == Grip.stick) {
        if (!shown(d < 0 ? area(-.66, -.33, .3, .52) : area(.33, .66, .3, .52))) continue;
        Offset q(double x, double y) => Offset(m + d * x * f, t0 + y * f);
        canvas.drawPath(Path()..addPolygon([q(.36, .3), q(.63, .3), q(.66, .47), q(.33, .47)], true), Paint()..color = _mix(c(pit.panel), Colors.white, .22));
        canvas.drawPath(Path()..addPolygon([q(.33, .47), q(.66, .47), q(.66, .49), q(.33, .49)], true), Paint()..color = _mix(c(pit.panel), Colors.black, .35));
        canvas.drawPath(Path()..addPolygon([q(.44, .32), q(.55, .32), q(.565, .45), q(.43, .45)], true), Paint()..color = c(0xFFE9E4D6));
        continue;
      }
      final x = pit.grip == Grip.bar ? .31 : .42, y = pit.grip == Grip.bar ? .36 : .37;
      if (!shown(d < 0 ? area(-x - .16, -x + .16, y - .1, y + .12) : area(x - .16, x + .16, y - .1, y + .12))) continue;
      Offset q(double a, double b) => Offset(m + (d * x + a) * f, t0 + (y + b) * f);
      final bar = Path(), dark = c(0xFF22282D);
      for (final e in const [-1.0, 1.0]) {
        switch (pit.grip) {
          case Grip.horn:
            bar
              ..moveTo(q(0, .0).dx, q(0, .0).dy)
              ..quadraticBezierTo(q(e * .06, -.1).dx, q(e * .06, -.1).dy, q(e * .115, -.05).dx, q(e * .115, -.05).dy)
              ..quadraticBezierTo(q(e * .15, -.01).dx, q(e * .15, -.01).dy, q(e * .14, .07).dx, q(e * .14, .07).dy);
          case Grip.bar:
            bar
              ..moveTo(q(0, .0).dx, q(0, .0).dy)
              ..lineTo(q(e * .1, .0).dx, q(e * .1, .0).dy)
              ..lineTo(q(e * .12, -.075).dx, q(e * .12, -.075).dy);
          default:
            bar
              ..moveTo(q(0, .02).dx, q(0, .02).dy)
              ..quadraticBezierTo(q(e * .1, .05).dx, q(e * .1, .05).dy, q(e * .135, .0).dx, q(e * .135, .0).dy)
              ..lineTo(q(e * .115, -.085).dx, q(e * .115, -.085).dy);
        }
      }
      if (pit.grip != Grip.bar) canvas.drawLine(q(0, .02), q(0, .9), Paint()..strokeWidth = .05 * f..color = c(0xFF4A5259));
      final line = Paint()..style = PaintingStyle.stroke..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round;
      canvas.drawPath(bar, line..strokeWidth = .042 * f..color = _mix(dark, Colors.white, .16));
      canvas.drawPath(bar, line..strokeWidth = .032 * f..color = dark);
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: q(0, .012), width: .085 * f, height: .055 * f), Radius.circular(.014 * f)), Paint()..color = _mix(dark, Colors.white, .1));
    }
    if (!heli) canvas.restore();
    canvas.restore();
  }

  /// How hard every engine works.
  void _engineGlass(Canvas canvas, Rect r, int count) {
    final cols = count == 1 ? 1 : 2, rows = count > 2 ? 2 : 1, q = math.min(r.width / cols, r.height * .74 / rows) * .38;
    final ring = Paint()..style = PaintingStyle.stroke..strokeWidth = math.max(1.6, q * .16);
    for (var n = 0; n < count; n++) {
      final o = Offset(r.left + r.width * (n % cols + .5) / cols, r.top + r.height * .74 * (n ~/ cols + .54) / rows), k = .72 + .01 * math.sin(s.time * 1.7 + n);
      final box = Rect.fromCircle(center: o, radius: q);
      canvas.drawArc(box, math.pi * .75, math.pi * 1.5, false, ring..color = const Color(0xFF33404A));
      canvas.drawArc(box, math.pi * .75, math.pi * 1.5 * k, false, ring..color = const Color(0xFF4CF08A));
      if (q > 11) _put(canvas, '${(k * 100).round()}', o, math.min(11, q * .7), Colors.white, q * 2);
    }
    for (var i = 0; i < 2; i++) {
      final y = r.bottom - r.height * (.07 + .09 * i);
      canvas.drawLine(Offset(r.left + r.width * .14, y), Offset(r.left + r.width * (.7 - i * .2), y), Paint()..strokeWidth = 2..color = i == 0 ? const Color(0xFF56C8F2) : const Color(0xFF4CF08A));
    }
  }

  /// The plane from above, with its tanks.
  void _systemGlass(Canvas canvas, Rect r) {
    final o = r.center, k = math.min(r.width, r.height) * .4, p = Paint()..style = PaintingStyle.stroke..strokeWidth = 1.3..strokeJoin = StrokeJoin.round..color = const Color(0xFFB9C7D0);
    Offset q(double x, double y) => o + Offset(x * k, y * k);
    canvas.drawPath(Path()..addPolygon([
      q(0, -1), q(.1, -.8), q(.1, -.25), q(.95, .25), q(.95, .4), q(.1, .15), q(.08, .7), q(.35, .9), q(.35, 1), //
      q(-.35, 1), q(-.35, .9), q(-.08, .7), q(-.1, .15), q(-.95, .4), q(-.95, .25), q(-.1, -.25), q(-.1, -.8),
    ], true), p);
    for (final d in const [-1.0, 1.0]) {
      canvas.drawLine(q(d * .28, .0), q(d * .62, .21), Paint()..strokeWidth = math.max(2, k * .11)..color = const Color(0xFF4CF08A));
    }
  }

  void _put(Canvas canvas, String t, Offset at, double size, Color c, double most) {
    final p = TextPainter(
        text: TextSpan(text: t, style: txt(size, w: 700, c: c, h: 1.1)), textDirection: lang == 'ar' ? TextDirection.rtl : TextDirection.ltr, maxLines: 1, ellipsis: '…')
      ..layout(maxWidth: math.max(10, most));
    p.paint(canvas, at - Offset(p.width / 2, p.height / 2));
  }

  /// The artificial horizon.
  void _horizonGlass(Canvas canvas, Rect r) {
    final m = r.center + Offset(0, math.sin(s.time * .5) * 1.5);
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(r, const Radius.circular(6)));
    canvas.save();
    canvas.translate(m.dx, m.dy);
    canvas.rotate(math.sin(s.time * .37) * .012);
    canvas.drawRect(Rect.fromLTRB(-400, -400, 400, 4), Paint()..color = const Color(0xFF2F86C9));
    canvas.drawRect(const Rect.fromLTRB(-400, 4, 400, 400), Paint()..color = const Color(0xFF8A5A2B));
    final white = Paint()..color = Colors.white..strokeWidth = 1.6;
    canvas.drawLine(const Offset(-400, 4), const Offset(400, 4), white);
    for (final k in const [-2, -1, 1, 2]) {
      final y = 4 - k * r.height * .15, l = r.width * (k.isEven ? .13 : .08);
      canvas.drawLine(Offset(-l, y), Offset(l, y), white);
    }
    canvas.restore();
    final own = Paint()..color = const Color(0xFFFFD23F)..strokeWidth = (r.width * .035).clamp(2.0, 4.0)..strokeCap = StrokeCap.round, k = r.width;
    canvas.drawLine(r.center + Offset(-k * .3, 0), r.center + Offset(-k * .13, 0), own);
    canvas.drawLine(r.center + Offset(k * .13, 0), r.center + Offset(k * .3, 0), own);
    canvas.drawCircle(r.center, (r.width * .025).clamp(1.4, 3.0), own);
    canvas.restore();
  }

  /// The map in front of the plane: its way, the airports and the towns.
  void _mapGlass(Canvas canvas, Rect r) {
    canvas.save();
    canvas.clipRRect(RRect.fromRectAndRadius(r, const Radius.circular(6)));
    canvas.drawRect(r, Paint()..color = const Color(0xFF020507));
    final own = Offset(r.center.dx, r.bottom - r.height * .2), far = r.height * .7, km = s.high > 5 ? 160.0 : 60.0;
    Offset spot(LatLon p) => own + Offset.fromDirection((bearing(s.at, p) - s.track - 90) * math.pi / 180, distanceKm(s.at, p) / km * far);
    final arc = Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = const Color(0xFFDDE6EC);
    canvas.drawCircle(own, far, arc);
    canvas.drawCircle(own, far / 2, arc..color = const Color(0x66DDE6EC));
    for (var d = 0; d < 360; d += 30) {
      final a = (d - s.track - 90) * math.pi / 180, u = Offset.fromDirection(a);
      canvas.drawLine(own + u * far, own + u * (far - 5), arc..color = const Color(0xFFDDE6EC));
      if ((r.width > 90 || d % 90 == 0) && r.contains(own + u * (far - 12))) _put(canvas, d % 90 == 0 ? compass(d) : '${d ~/ 10}', own + u * (far - 12), 9, const Color(0xFFDDE6EC), 30);
    }
    if (s.widget.goal case final g?) {
      final to = spot(g.at), a = (to - own).direction;
      canvas.drawLine(own, (to - own).distance > 600 ? own + Offset.fromDirection(a, 600) : to, Paint()..strokeWidth = 2.4..color = const Color(0xFF4CF08A));
    }
    var n = 0;
    final done = <Offset>[];
    for (final (code, p) in s.ready().ports) {
      final q = spot(p);
      if (!r.deflate(6).contains(q) || (r.width < 100 && (q.dy < r.top + 18 || (q - own).distance < 12 || q.dy > r.bottom - 16)) || n >= r.width ~/ 22 || done.any((o) => (o.dx - q.dx).abs() < 24 && (o.dy - q.dy).abs() < 17)) continue;
      n++;
      done.add(q);
      canvas.drawCircle(q, 3.2, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = const Color(0xFF56C8F2));
      _put(canvas, code, q + const Offset(0, 10), 9, const Color(0xFF56C8F2), 40);
    }
    canvas.drawPath(Path()..moveTo(own.dx, own.dy - 8)..lineTo(own.dx + 6, own.dy + 7)..lineTo(own.dx - 6, own.dy + 7)..close(), Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0xFFFFD23F));
    if (s.widget.goal case final g?) {
      _put(canvas, r.width < 100 ? g.code : '${g.code}  ${distText(distanceKm(s.at, g.at))}', r.width < 100 ? Offset(r.left + 13, r.bottom - 7) : Offset(r.center.dx, r.bottom - 9), r.width < 100 ? 9 : 11, const Color(0xFF4CF08A), r.width - 8);
    }
    canvas.restore();
  }

  /// The wall of the cabin around the glass.
  void _frame(Canvas canvas, Size z, RRect hole, double day) {
    final all = Offset.zero & z;
    final wall = Path.combine(PathOperation.difference, Path()..addRect(all), Path()..addRRect(hole));
    final dim = .55 + .45 * day;
    Color c(int v) => _mix(const Color(0xFF1A2430), Color(v), dim);
    canvas.drawPath(wall, Paint()..shader = ui.Gradient.linear(all.topLeft, all.bottomRight, [c(0xFFF3EFE6), c(0xFFDAD4C8)]));
    canvas.drawRRect(hole.inflate(7), Paint()..style = PaintingStyle.stroke..strokeWidth = 11..color = c(0xFFE8E2D6));
    canvas.drawRRect(hole.inflate(12.5), Paint()..style = PaintingStyle.stroke..strokeWidth = 1.4..color = c(0xFFB9B1A2));
    canvas.drawRRect(hole.inflate(2), Paint()..style = PaintingStyle.stroke..strokeWidth = 4..color = c(0xFFA9A192));
    canvas.drawRRect(hole.deflate(1), Paint()..style = PaintingStyle.stroke..strokeWidth = 2.4..color = const Color(0x66000000));
  }

  @override
  bool shouldRepaint(_WindowPainter o) => true;
}
