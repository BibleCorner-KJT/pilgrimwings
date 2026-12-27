// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../app.dart';
import '../facts.dart';
import '../geo.dart';
import '../i18n.dart';
import '../offline.dart';
import '../pilgrim.dart';
import '../sky.dart';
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

  double far(_P p) => (p - at).length;

  /// Where the sky begins, on the screen.
  double get horizon {
    final dip = math.acos(earthKm / (earthKm + high)), look = math.asin(ahead.dot(up).clamp(-1.0, 1.0));
    return mid.dy + focal * math.tan(look + dip);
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
    for (final q in offline.places) {
      if (near(q.pos)) towns.add((q, _P.at(unproject(q.pos))));
    }
    if (store.layers.contains('pilgrim')) {
      for (final h in pilgrim.places) {
        if (near(h.pos)) sights.add((null, h, h.title.split(RegExp('[,،]')).first, _P.at(h.at)));
      }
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
  final Color? tail;

  /// Where the flight goes, for the map of the pilot.
  final Airport? goal;

  /// A swipe: -1 to the left, 1 to the right.
  final ValueChanged<int>? onTurn;

  /// For the test pictures.
  final DateTime? when;
  const WindowView(this.here, this.side, {super.key, this.clouds, this.wing = true, this.shape = const WingShape(35.8, 1.98, 6.1, 3.8, 1.6, .33, 27, .8, Tip.shark, [5.75], 2.5), this.behind = 3.5, this.tail, this.goal, this.onTurn, this.when});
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
  DateTime _told = DateTime.now();
  Duration _last = Duration.zero;
  _Land? land;
  Facts? _facts;
  double time = 0;
  List<(Rect, Spot?, Holy?)> taps = [];

  /// The wing as it was drawn last: no name is written behind it.
  Path? shade;

  static double _high(Here h) => ((h.altM ?? 10600) / 1000).clamp(.35, 14.0);

  @override
  void initState() {
    super.initState();
    _facts = Facts.now(() { if (mounted) { _facts = Facts.now(() {}); land = null; } });
    _tick.start();
  }

  @override
  void didUpdateWidget(WindowView o) {
    super.didUpdateWidget(o);
    if (!identical(o.here, widget.here)) _told = DateTime.now();
  }

  @override
  void dispose() {
    _tick.dispose();
    frame.dispose();
    super.dispose();
  }

  void _go(Duration t) {
    // Twenty pictures a second are smooth enough for a far landscape.
    if ((t - _last).inMilliseconds < 48) return;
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
      at = LatLon(at.lat + (goal.lat - at.lat) * .04, wrapLon(at.lon + wrapLon(goal.lon - at.lon) * .04));
    }
    high += (_high(h) - high) * .05;
    if (h.track case final x?) {
      final d = (x - track + 540) % 360 - 180;
      track = d.abs() > 60 ? x : (track + d * .05) % 360;
    }
    final to = _turn;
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

  @override
  Widget build(BuildContext context) => Semantics(
      label: tr('The view out of the window'),
      child: GestureDetector(
          onTapUp: (d) => _tap(d.localPosition),
          onHorizontalDragEnd: (d) => (d.primaryVelocity ?? 0).abs() > 120 ? widget.onTurn?.call((d.primaryVelocity ?? 0) > 0 ? -1 : 1) : null,
          child: RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _WindowPainter(this, MediaQuery.devicePixelRatioOf(context))))));
}

class _WindowPainter extends CustomPainter {
  final _WindowViewState s;
  final double ratio;
  _WindowPainter(this.s, this.ratio) : super(repaint: s.frame);

  static Color _mix(Color a, Color b, double t) => Color.lerp(a, b, t.clamp(0.0, 1.0))!;

  @override
  void paint(Canvas canvas, Size z) {
    final wide = z.width > z.height * 1.25;
    // The hole in the wall of the cabin.
    final hole = Rect.fromCenter(center: z.center(Offset.zero), width: wide ? z.width - 44 : math.min(z.width - 44, z.height * .86), height: z.height - 40);
    final round = RRect.fromRectAndRadius(hole, Radius.circular(math.min(hole.width, hole.height) * .34));
    final t = s.widget.when ?? DateTime.now(), sunDir = lightOver(s.at, sunAt(t)), sun = sunDir.height;
    final day = ((sun + 4) / 12).clamp(0.0, 1.0), dusk = (1 - (sun - 1).abs() / 9).clamp(0.0, 1.0);

    if ((s.turned - .5).abs() < .25) {
      final glass = Rect.fromLTRB(0, 0, z.width, z.height * .56);
      canvas.save();
      canvas.clipRect(glass.inflate(12));
      _scene(canvas, glass, t, sunDir, day, dusk);
      canvas.restore();
      _cockpit(canvas, z, glass, day, dusk);
      return;
    }
    canvas.save();
    canvas.clipRRect(round);
    _scene(canvas, hole, t, sunDir, day, dusk);
    canvas.restore();
    _frame(canvas, z, round, day);
  }

  void _scene(Canvas canvas, Rect r, DateTime t, Vec sunDir, double day, double dusk) {
    final ease = s.turned * s.turned * (3 - 2 * s.turned);
    final eye = _Eye(s.at, s.high, s.track - 90 + 180 * ease, -9.5 - 2.5 * (s.high / 11), r.longestSide * .72, r.center);
    final line = eye.horizon, low = 1 - (s.high / 11).clamp(0.0, 1.0);
    final gaze = Gaze.to((s.track - 90 + 180 * ease) % 360, -9.5 - 2.5 * (s.high / 11));
    Offset? star(Vec v) => gaze.spot(v, r.center, eye.focal);

    // The sky: darker high up, light at the edge of the earth.
    final top = _mix(_mix(const Color(0xFF040A1C), const Color(0xFF1E5E9E), day), const Color(0xFF274A86), dusk * .5);
    final mid = _mix(_mix(const Color(0xFF0B1A38), const Color(0xFF6FB4DC), day), const Color(0xFFC08A78), dusk * .35);
    final rim = _mix(_mix(const Color(0xFF1B3050), const Color(0xFFE6F1F2), day), const Color(0xFFFFB067), dusk * .9);
    canvas.drawRect(Rect.fromLTRB(r.left, r.top, r.right, line + 2),
        Paint()..shader = ui.Gradient.linear(Offset(0, r.top), Offset(0, line), [top, mid, rim], const [0, .62, 1]));
    if (day < .5) {
      for (final (i, x) in stars.indexed) {
        final d = lightOver(s.at, starOver(x.$2, x.$3, t)), p = d.height < 0 ? null : star(d);
        if (p == null || !r.contains(p) || p.dy > line) continue;
        canvas.drawCircle(p, (2.6 - x.$4 * .5).clamp(.8, 3.2), Paint()..color = Colors.white.withValues(alpha: (1 - day * 2) * (.8 + .2 * math.sin(s.time * 3 + i))));
      }
      final rnd = math.Random(4);
      for (var i = 0; i < 90; i++) {
        final p = Offset(r.left + r.width * rnd.nextDouble(), r.top + (line - r.top) * rnd.nextDouble());
        canvas.drawCircle(p, .7, Paint()..color = Colors.white.withValues(alpha: (1 - day * 2) * .45));
      }
      final moon = lightOver(s.at, moonOver(t));
      if (moon.height > 0) {
        if (star(moon) case final p? when r.inflate(20).contains(p)) {
          canvas.drawCircle(p, 34, Paint()..shader = ui.Gradient.radial(p, 34, const [Color(0x55E6EEFF), Color(0x00E6EEFF)]));
          canvas.drawCircle(p, 13, Paint()..color = const Color(0xFFF4F1E2));
        }
      }
    }
    final sunAtScreen = sunDir.height > -3 ? star(sunDir) : null;
    if (sunAtScreen case final p?) {
      canvas.drawCircle(p, 170, Paint()..shader = ui.Gradient.radial(p, 170, [_mix(const Color(0xDDFFF3CF), const Color(0xDDFFB45E), dusk), const Color(0x00FFE1A0)]));
      canvas.drawCircle(p, 17, Paint()..color = _mix(const Color(0xFFFFFDF2), const Color(0xFFFFD08A), dusk));
    }

    // The sea, with the light of the sun on it.
    Color lit(Color c) => _mix(_mix(_mix(c, const Color(0xFF0C1838), .74), c, day), const Color(0xFFE88A4E), dusk * .16);
    final seaNear = lit(const Color(0xFF1C6A8C)), seaFar = _mix(lit(const Color(0xFF5FA9BE)), rim, .45);
    final ground = Rect.fromLTRB(r.left, line, r.right, r.bottom + 1);
    canvas.drawRect(ground, Paint()..shader = ui.Gradient.linear(Offset(0, line), Offset(0, r.bottom), [seaFar, _mix(seaFar, seaNear, .7), seaNear], const [0, .3, 1]));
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
    final soil = Paint()..shader = ui.Gradient.linear(Offset(0, line), Offset(0, r.bottom), [far, _mix(far, near, .75), near], const [0, .3, 1]);
    canvas.drawPath(path, soil);
    canvas.drawPath(path, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.4..strokeJoin = StrokeJoin.round..shader = ui.Gradient.linear(Offset(0, line), Offset(0, r.bottom),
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
    _clouds(canvas, eye, r, day, dusk, low);
    _names(canvas, eye, r, land);
    if (s.widget.wing) _wing(canvas, r, eye, day, dusk, ease);
    // A little light on the glass.
    canvas.drawRect(r, Paint()..shader = ui.Gradient.linear(r.topLeft, r.center, const [Color(0x26FFFFFF), Color(0x00FFFFFF)]));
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
        canvas.drawCircle(m, k, Paint()..color = const Color(0xFF7A1F2B));
        paintCross(canvas, m, k * 1.5, const Color(0xFFF6D98A));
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

  /// The wing of this very kind of plane, built from its real measures and
  /// seen from the seat. The front edge always points the way the plane flies.
  void _wing(Canvas canvas, Rect r, _Eye e, double day, double dusk, double ease) {
    // It leaves the picture while the head turns to the front.
    final out = math.min(1.0, 5 * ease * (1 - ease)), right = ease > .5;
    if (out > .97) return;
    final x = s.widget.shape, q = (-9.5 - 2.5 * (s.high / 11)) * math.pi / 180, co = math.cos(q), si = math.sin(q);
    // The eye: at the window, some metres behind the end of the wing, and
    // higher than a low wing.
    final ahead = x.root + (s.widget.behind - (x.high ? 3.6 : 0)).clamp(-x.root * .7, 16.0), over = x.high ? -1.15 : 1.55 + x.body * .22;
    final bump = math.sin(s.time * 1.3) * .05 + math.sin(s.time * 3.1) * .02;
    canvas.save();
    canvas.translate((right ? -1 : 1) * out * r.width * 1.1, 0);
    Offset? at(double side, double fore, double up) {
      final a = side - x.body + .35, z = up - over, d = a * co + z * si;
      if (d < .12) return null;
      // Looking to the right the nose of the plane is on the left, and the other way round.
      return Offset(e.mid.dx + (right ? -1 : 1) * (fore + ahead) / d * e.focal, e.mid.dy - (z * co - a * si) / d * e.focal);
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
    for (final m in x.engines) {
      final k = (m - x.body) / (x.span / 2 - x.body), t = x.thick, f = x.front(k), z = rise(k) - (x.high ? .1 : t * .62), len = x.high ? 2.2 : t * 1.15;
      if (x.high) {
        // A propeller that turns, before its engine.
        fill([at(m - t / 2, f + len, z), at(m + t / 2, f + len, z), at(m + t / 2, f - x.depth(k) * .98, z - .15), at(m - t / 2, f - x.depth(k) * .98, z - .15)], const Color(0xFFE9EDF0));
        final hub = at(m, f + len + .25, z), rim = at(m, f + len + .25, z + 1.95);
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
    if (!x.high) {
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

  /// What the pilot sees: the glass in front, and the screens below it.
  void _cockpit(Canvas canvas, Size z, Rect glass, double day, double dusk) {
    final glow = 1 - day * .55;
    Color c(int v) => _mix(const Color(0xFF0A0F14), Color(v), .32 + .68 * day);
    // The frame of the glass: the roof, both sides and the post in the middle.
    final frame = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & z);
    final w = z.width, top = glass.top, low = glass.bottom, m = w / 2;
    frame
      ..addPolygon([Offset(w * .1, top + 12), Offset(m - 9, top + 6), Offset(m - 6, low), Offset(w * .03, low)], true)
      ..addPolygon([Offset(w * .9, top + 12), Offset(m + 9, top + 6), Offset(m + 6, low), Offset(w * .97, low)], true)
      ..addPolygon([Offset(0, top + 30), Offset(w * .065, top + 16), Offset(-2, low - 20)], true)
      ..addPolygon([Offset(w, top + 30), Offset(w * .935, top + 16), Offset(w + 2, low - 20)], true);
    canvas.drawPath(frame, Paint()..shader = ui.Gradient.linear(Offset(0, top), Offset(0, z.height), [c(0xFF6D7781), c(0xFF4B545D), c(0xFF343B43)], const [0, .55, 1]));
    canvas.drawPath(frame, Paint()..style = PaintingStyle.stroke..strokeWidth = 2.2..color = const Color(0xFF14191E));
    // The black shade over the screens.
    final hood = Path()
      ..moveTo(-4, low + 20)
      ..quadraticBezierTo(w * .22, low - 12, m, low - 8)
      ..quadraticBezierTo(w * .78, low - 12, w + 4, low + 20)
      ..lineTo(w + 4, low + 46)
      ..lineTo(-4, low + 46)
      ..close();
    canvas.drawPath(hood, Paint()..shader = ui.Gradient.linear(Offset(0, low - 10), Offset(0, low + 44), [c(0xFF2B3138), c(0xFF171B20)]));
    final h = s.widget.here, ft = s.high * 1000 / .3048;
    final values = [(tr('Speed'), h.kmh == null ? '–' : speedText(h.kmh! / 1.852)), (tr('Heading'), '${(s.track.round() % 360).toString().padLeft(3, '0')}°'), (tr('Altitude'), altText(ft.round()))];
    final cell = math.min(w * .3, 118.0);
    for (final (i, (k, v)) in values.indexed) {
      final r = Rect.fromCenter(center: Offset(m + (i - 1) * (cell + 4), low + 19), width: cell, height: 30);
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(5)), Paint()..color = const Color(0xFF05080A));
      _put(canvas, k, r.topCenter + const Offset(0, 6.5), 9.5, const Color(0xFF9DB0BC), cell - 6);
      _put(canvas, v, r.bottomCenter - const Offset(0, 10), 14, const Color(0xFFFFC04D), cell - 6);
    }
    final size = math.min((w - 40) / 2, z.height - low - 60), y = low + 50 + size / 2;
    final left = Rect.fromCenter(center: Offset(m - size / 2 - 8, y), width: size, height: size), right = Rect.fromCenter(center: Offset(m + size / 2 + 8, y), width: size, height: size);
    for (final r in [left, right]) {
      canvas.drawRRect(RRect.fromRectAndRadius(r.inflate(5), const Radius.circular(9)), Paint()..color = const Color(0xFF12171C));
      canvas.drawRRect(RRect.fromRectAndRadius(r.inflate(14), const Radius.circular(16)), Paint()..color = const Color(0xFF6FB8E8).withValues(alpha: .07 * glow));
    }
    _horizonGlass(canvas, left);
    _mapGlass(canvas, right);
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
      final y = 4 - k * r.height * .15, l = k.isEven ? 20.0 : 12.0;
      canvas.drawLine(Offset(-l, y), Offset(l, y), white);
    }
    canvas.restore();
    final own = Paint()..color = const Color(0xFFFFD23F)..strokeWidth = 4..strokeCap = StrokeCap.round, k = r.width;
    canvas.drawLine(r.center + Offset(-k * .3, 0), r.center + Offset(-k * .13, 0), own);
    canvas.drawLine(r.center + Offset(k * .13, 0), r.center + Offset(k * .3, 0), own);
    canvas.drawCircle(r.center, 3, own);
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
      if (r.contains(own + u * (far - 12))) _put(canvas, d % 90 == 0 ? compass(d) : '${d ~/ 10}', own + u * (far - 12), 9, const Color(0xFFDDE6EC), 30);
    }
    if (s.widget.goal case final g?) {
      final to = spot(g.at), a = (to - own).direction;
      canvas.drawLine(own, (to - own).distance > 600 ? own + Offset.fromDirection(a, 600) : to, Paint()..strokeWidth = 2.4..color = const Color(0xFF4CF08A));
    }
    var n = 0;
    final done = <Offset>[];
    for (final (code, p) in s.ready().ports) {
      final q = spot(p);
      if (!r.deflate(6).contains(q) || n >= 7 || done.any((o) => (o.dx - q.dx).abs() < 24 && (o.dy - q.dy).abs() < 17)) continue;
      n++;
      done.add(q);
      canvas.drawCircle(q, 3.2, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = const Color(0xFF56C8F2));
      _put(canvas, code, q + const Offset(0, 10), 9, const Color(0xFF56C8F2), 40);
    }
    canvas.drawPath(Path()..moveTo(own.dx, own.dy - 8)..lineTo(own.dx + 6, own.dy + 7)..lineTo(own.dx - 6, own.dy + 7)..close(), Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0xFFFFD23F));
    if (s.widget.goal case final g?) {
      _put(canvas, '${g.code}  ${distText(distanceKm(s.at, g.at))}', Offset(r.center.dx, r.bottom - 9), 11, const Color(0xFF4CF08A), r.width - 8);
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
    canvas.drawRRect(hole.inflate(9), Paint()..style = PaintingStyle.stroke..strokeWidth = 16..color = c(0xFFE8E2D6));
    canvas.drawRRect(hole.inflate(17), Paint()..style = PaintingStyle.stroke..strokeWidth = 1.4..color = c(0xFFB9B1A2));
    canvas.drawRRect(hole.inflate(2.5), Paint()..style = PaintingStyle.stroke..strokeWidth = 5..color = c(0xFFA9A192));
    canvas.drawRRect(hole.deflate(1), Paint()..style = PaintingStyle.stroke..strokeWidth = 2.4..color = const Color(0x66000000));
  }

  @override
  bool shouldRepaint(_WindowPainter o) => true;
}
