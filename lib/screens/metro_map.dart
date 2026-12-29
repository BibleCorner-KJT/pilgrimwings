// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../app.dart';
import '../geo.dart';
import '../metro.dart';
import '../ride.dart';
import '../touch.dart';
import '../vehicles.dart';
import 'metro.dart' show onLine;

/// What moves on the map: the train of the film or of real life, and the
/// person. The map asks it before every picture.
class RideShow extends ChangeNotifier {
  RideSpot? spot;
  LatLon? me;

  /// Whether the picture goes with the train, and whether anything moves.
  bool follow = true, moving = false;
  void Function(double dt)? tick;

  /// What lies over the edges of the map, so that the train is not behind it.
  EdgeInsets inset = EdgeInsets.zero;
  void changed() => notifyListeners();
}

/// The lines as they lie in the city, side by side where they share a track,
/// and over them the way, with light running along it.
class MetroMap extends StatefulWidget {
  final MetroCity c;
  final MetroWay? way;
  final int? from, to;
  final void Function(int)? onStop;
  final RideShow? show;

  /// Where the middle of the picture is, after it moved.
  final void Function(LatLon)? onFrame;
  const MetroMap(this.c, {super.key, this.way, this.from, this.to, this.onStop, this.show, this.onFrame});
  @override
  State<MetroMap> createState() => MetroMapState();
}

class MetroMapState extends State<MetroMap> with SingleTickerProviderStateMixin {
  late List<Offset> at = planOf(widget.c);
  late var segments = _segments(widget.c);

  /// How many lines stop at each station, without the many buses of a city.
  late List<int> rail = _rail(widget.c);
  static List<int> _rail(MetroCity c) => [for (final l in c.linesAt) l.where((k) => !c.lines[k].quiet).length];
  Ride? ride;

  /// The middle of the picture on the plan, and points for each kilometre.
  Offset mid = Offset.zero;
  double k = 20, time = 0;
  bool _set = false;
  Size size = Size.zero;
  final frame = ValueNotifier(0);
  late final Ticker _tick = createTicker(_go);
  Duration _last = Duration.zero;

  ui.Picture? _base;
  double _baseK = 0;
  Object? _baseOf;

  @override
  void initState() {
    super.initState();
    _ride();
    widget.show?.addListener(_again);
  }

  void _ride() => ride = widget.way == null ? null : Ride(widget.c, widget.way!, at);
  void _again() => frame.value++;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _run();
  }

  @override
  void didUpdateWidget(MetroMap o) {
    super.didUpdateWidget(o);
    if (o.show != widget.show) {
      o.show?.removeListener(_again);
      widget.show?.addListener(_again);
    }
    if (o.c != widget.c) {
      at = planOf(widget.c);
      if ((o.c.base ?? o.c) != (widget.c.base ?? widget.c)) segments = _segments(widget.c);
      rail = _rail(widget.c);
    }
    if (o.way?.key != widget.way?.key || o.c != widget.c && widget.way != null) {
      _set = false;
      _ride();
    }
    _run();
  }

  /// Light runs along the way only where there is one, and only for those
  /// who have not switched animations off on their device.
  void _run() {
    final on = widget.show != null || widget.way != null && !MediaQuery.disableAnimationsOf(context);
    if (on == _tick.isActive) return;
    _last = Duration.zero;
    on ? _tick.start() : _tick.stop();
  }

  @override
  void dispose() {
    widget.show?.removeListener(_again);
    _tick.dispose();
    _base?.dispose();
    frame.dispose();
    super.dispose();
  }

  void _go(Duration t) {
    final s = widget.show, quick = s != null && s.moving;
    if ((t - _last).inMilliseconds < (quick ? 14 : 32)) return;
    final dt = math.min(.1, (t - _last).inMicroseconds / 1e6);
    _last = t;
    time += dt;
    s?.tick?.call(dt);
    if (s != null && s.follow && ride != null && s.spot != null) _camera(s.spot!, dt);
    if (ride != null || s?.me != null) frame.value++;
  }

  Rect get _free => (widget.show?.inset ?? EdgeInsets.zero).deflateRect(Offset.zero & size);
  Offset get middle => _free.center;

  /// The picture goes with the train, and draws near where one changes.
  void _camera(RideSpot s, double dt) {
    final r = ride!, l = r.leg(s.leg), n = l.stops.length - 1;
    var km = 0.0;
    for (var i = 0; i < n; i++) {
      km += (at[l.stops[i + 1]] - at[l.stops[i]]).distance;
    }
    if (s.doing == Doing.arrived) return _near(_fitted(), dt);
    final room = _free.shortestSide, hop = math.max(.12, km / n);
    var want = (room / (hop * 3.6)).clamp(.25, 170.0);
    if (s.doing == Doing.change) want = (want * 1.7).clamp(60.0, 240.0);
    _near((r.spot(s.leg, math.min(n.toDouble(), s.u + (s.doing == Doing.ride ? .25 : 0))), want), dt);
  }

  void _near((Offset, double) to, double dt) {
    final a = 1 - math.exp(-dt * 4), b = 1 - math.exp(-dt * 1.9);
    mid += (to.$1 - mid) * a;
    k = math.exp(math.log(k) + (math.log(to.$2) - math.log(k)) * b);
  }

  static Map<(int, int), List<int>> _segments(MetroCity c) {
    final m = <(int, int), List<int>>{};
    for (final (k, l) in c.lines.indexed) {
      if (l.quiet) continue;
      for (final p in l.paths) {
        for (var i = 1; i < p.length; i++) {
          final v = m[p[i - 1] < p[i] ? (p[i - 1], p[i]) : (p[i], p[i - 1])] ??= [];
          if (!v.any((x) => c.lines[x].colour == l.colour)) v.add(k);
        }
      }
    }
    return m;
  }

  (Offset, double) _fitted() {
    final w = widget.way, z = _free.size;
    final pts = w == null ? [for (final (i, p) in at.indexed) if (p.distance < 9 && rail[i] > 0) p] : [for (final l in w.legs) for (final s in l.stops) at[s]];
    final use = pts.length < 2 ? at : pts;
    var r = Rect.fromPoints(use.first, use.first);
    for (final p in use) {
      r = r.expandToInclude(Rect.fromPoints(p, p));
    }
    return (r.center, math.min((z.width - 90) / math.max(r.width, .6), (z.height - 90) / math.max(r.height, .6)).clamp(.12, 400.0));
  }

  /// The place in the middle of the picture.
  LatLon get place => LatLon(widget.c.at.lat - mid.dy / 111.2, widget.c.at.lon + mid.dx / (111.2 * math.cos(widget.c.at.lat * math.pi / 180)));

  /// Shows the whole way, or the middle of the city.
  void fit() {
    final (m, q) = _fitted();
    mid = m;
    k = q;
    frame.value++;
  }

  void goTo(LatLon p) {
    mid = onPlan(widget.c, p);
    k = math.max(k, 55);
    frame.value++;
  }

  void _moved() {
    if (widget.show?.follow ?? false) {
      widget.show!.follow = false;
      widget.show!.changed();
    }
  }

  void _zoom(double f, Offset p) {
    final q = mid + (p - middle) / k;
    k = (k * f).clamp(widget.c.journey ? .12 : 3.0, 600.0);
    mid = q - (p - middle) / k;
    frame.value++;
    widget.onFrame?.call(place);
  }

  void _tap(Offset p) {
    int? best;
    var far = 26.0;
    for (final (i, q) in at.indexed) {
      if (i >= widget.c.real || rail[i] == 0 && k < 90) continue;
      final m = ((q - mid) * k + middle - p).distance;
      if (m < far) (best, far) = (i, m);
    }
    if (best != null) widget.onStop?.call(best);
  }

  /// All lines, faint, painted once and then only moved and stretched.
  ui.Picture base(double k, Object look, void Function(Canvas, double) draw) {
    if (_base == null || _baseOf != look || k / _baseK > 1.4 || k / _baseK < .7) {
      _base?.dispose();
      final rec = ui.PictureRecorder();
      draw(Canvas(rec), k);
      _base = rec.endRecording();
      _baseK = k;
      _baseOf = look;
    }
    return _base!;
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, b) {
        size = b.biggest;
        if (!_set) {
          final (m, q) = _fitted();
          mid = m;
          k = q;
          _set = true;
        }
        return Listener(
            onPointerSignal: (e) {
              if (e is PointerScrollEvent) {
                GestureBinding.instance.pointerSignalResolver.register(e, (_) {
                  _moved();
                  _zoom(math.exp(-e.scrollDelta.dy / 320), e.localPosition);
                });
              }
            },
            child: OwnTouch(
                onMove: (p, by, spread) {
                  _moved();
                  mid -= by / k;
                  _zoom(spread, p);
                },
                onTap: widget.onStop == null ? null : _tap,
                onDoubleTap: (p) {
                  _moved();
                  _zoom(1.9, p);
                },
                child: ClipRect(child: RepaintBoundary(child: CustomPaint(size: Size.infinite, painter: _MetroPainter(this, pal))))));
      });
}

class _MetroPainter extends CustomPainter {
  final MetroMapState s;
  final Pal look;
  _MetroPainter(this.s, this.look) : super(repaint: s.frame);

  MetroCity get c => s.widget.c;
  Color get paper => look.surface;
  Color get land => look.raised;
  Color get ink => look.ink;

  static final Map<String, TextPainter> _texts = {};
  TextPainter _text(String t, double size, int w, Color col, {Color? edge}) {
    if (_texts.length > 700) _texts.clear();
    return _texts['$t|$size|$w|${col.toARGB32()}|${edge?.toARGB32()}'] ??= TextPainter(
        text: TextSpan(
            text: t,
            style: txt(size, w: w, c: col, h: 1.15).copyWith(
                shadows: edge == null ? null : [for (final o in const [Offset(1, 0), Offset(-1, 0), Offset(0, 1), Offset(0, -1)]) Shadow(color: edge, offset: o, blurRadius: 1.5)])),
        textDirection: TextDirection.ltr, maxLines: 2)
      ..layout(maxWidth: 170);
  }

  double _width(double k) => (k / 9).clamp(2.2, 6.5);

  void _lines(Canvas canvas, Offset Function(int) p, double w, double alpha, Rect? area) {
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeCap = StrokeCap.round;
    s.segments.forEach((q, l) {
      final a = p(q.$1), b = p(q.$2);
      if (area != null && !area.overlaps(Rect.fromPoints(a, b).inflate(1))) return;
      final d = b - a, n = d.distance < .1 ? Offset.zero : Offset(-d.dy, d.dx) / d.distance;
      for (final (i, x) in l.indexed) {
        final off = n * ((i - (l.length - 1) / 2) * w);
        canvas.drawLine(a + off, b + off, line..color = Color(c.lines[x].colour).withValues(alpha: alpha));
      }
    });
  }

  @override
  void paint(Canvas canvas, Size z) {
    final k = s.k, o = s.middle, ride = s.ride;
    canvas.drawRect(Offset.zero & z, Paint()..color = land);
    Offset p(int i) => (s.at[i] - s.mid) * k + o;
    if (ride == null) {
      _city(canvas, z, p);
    } else {
      final base = s.base(k, look, (c0, k0) {
        _lines(c0, (i) => s.at[i] * k0, _width(k0), .2, null);
        for (var i = 0; i < s.at.length; i++) {
          final n = s.rail[i];
          if (n == 0 || k0 < 13 && n < 3) continue;
          final r = (n > 2 ? 4.4 : n > 1 ? 3.7 : 2.5) * (k0 / 26).clamp(.75, 1.4);
          c0.drawCircle(s.at[i] * k0, r, Paint()..color = ink.withValues(alpha: .26));
          c0.drawCircle(s.at[i] * k0, r * .58, Paint()..color = land);
        }
      });
      canvas.save();
      final t = o - s.mid * k, f = k / s._baseK;
      canvas.translate(t.dx, t.dy);
      canvas.scale(f);
      canvas.drawPicture(base);
      canvas.restore();
      _way(canvas, z, ride);
    }
    if (s.widget.show?.me case final m?) _me(canvas, (onPlan(c, m) - s.mid) * k + o);
    if (s.widget.show == null) _scale(canvas, z);
  }

  /// The whole city, when nobody looks for a way yet.
  void _city(Canvas canvas, Size z, Offset Function(int) p) {
    final area = (Offset.zero & z).inflate(40), k = s.k;
    _lines(canvas, p, _width(k), 1, area);
    final names = <(int, int)>[];
    for (var i = 0; i < s.at.length; i++) {
      final q = p(i);
      if (!area.contains(q)) continue;
      final n = s.rail[i], key = i == s.widget.from || i == s.widget.to;
      if (n == 0 && !key) {
        // The stops of the buses, when one looks closely.
        if (k < 90 || i >= c.real) continue;
        canvas.drawCircle(q, 3, Paint()..color = ink.withValues(alpha: .55));
        if (k > 170) names.add((i, 0));
        continue;
      }
      if (k < 13 && n < 3 && !key) continue;
      final r = key ? 7.5 : (n > 2 ? 4.4 : n > 1 ? 3.7 : 2.5) * (k / 26).clamp(.75, 1.4);
      canvas.drawCircle(q, r, Paint()..color = key ? look.accent : ink);
      canvas.drawCircle(q, r * .58, Paint()..color = paper);
      names.add((i, key ? 100 : n));
    }
    names.sort((a, b) => b.$2.compareTo(a.$2));
    final taken = <Rect>[];
    for (final (i, rank) in names) {
      if (k < 14 && rank < 3 || k < 40 && rank < 2) continue;
      if (taken.length > 90) break;
      _name(canvas, z, p(i), _text(c.stops[i].label, rank >= 100 ? 15 : 11.5, rank > 1 ? 700 : 560, ink, edge: land), taken, 8);
    }
  }

  static const _sides = 4;
  final _side = <int, int>{};

  /// Writes a name where there is room: right, left, below or above.
  bool _name(Canvas canvas, Size z, Offset q, TextPainter t, List<Rect> taken, double off, {int? of}) {
    final first = of == null ? 0 : _side[of] ?? 0, all = (Offset.zero & z).inflate(2);
    for (var n = 0; n < _sides; n++) {
      final side = (first + n) % _sides;
      final d = switch (side) {
        0 => Offset(off, -t.height / 2),
        1 => Offset(-off - t.width, -t.height / 2),
        2 => Offset(-t.width / 2, off),
        _ => Offset(-t.width / 2, -off - t.height)
      };
      final r = (q + d) & t.size;
      if (!all.contains(r.topLeft) || !all.contains(r.bottomRight) || taken.any((x) => x.overlaps(r))) continue;
      if (of != null) _side[of] = side;
      taken.add(r.inflate(2));
      t.paint(canvas, r.topLeft);
      return true;
    }
    return false;
  }

  void _way(Canvas canvas, Size z, Ride ride) {
    final k = s.k, o = s.middle, w = _width(k) + 2.5, show = s.widget.show, spot = show?.spot, time = s.time;
    Offset at(int leg, double u) => (ride.spot(leg, u) - s.mid) * k + o;
    const fine = 9;
    final legs = <List<Offset>>[
      for (var i = 0; i < ride.way.legs.length; i++) [for (var n = 0; n <= (ride.stops(i) - 1) * fine; n++) at(i, n / fine)]
    ];
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    // A soft light around everything, then the lines themselves.
    for (final (i, l) in ride.way.legs.indexed) {
      if (l.line == null) continue;
      final path = Path()..addPolygon(legs[i], false), col = _seen(Color(l.line!.colour));
      for (final (more, a) in const [(20.0, .07), (13.0, .10), (8.0, .14)]) {
        canvas.drawPath(path, line..strokeWidth = w + more..color = col.withValues(alpha: a));
      }
      canvas.drawPath(path, line..strokeWidth = w + (l.line!.mode == 'b' ? 7 : 4)..color = paper);
    }
    for (final (i, l) in ride.way.legs.indexed) {
      final pts = legs[i];
      if (l.line == null) {
        // A walk: dots that wander.
        final n = math.max(3, ((pts.last - pts.first).distance / 9).round()), run = (time * 1.4) % 1;
        for (var d = 0; d < n; d++) {
          final x = (d + run) / n;
          canvas.drawCircle(Offset.lerp(pts.first, pts.last, x)!, 2.3, Paint()..color = ink.withValues(alpha: .85 * math.min(1, math.min(x, 1 - x) * 6)));
        }
        continue;
      }
      final col = Color(l.line!.colour), path = Path()..addPolygon(pts, false);
      if (l.line!.mode == 'b') {
        // A bus drives on a road: dark, with dashes in the middle and the
        // colour of the line along its sides.
        void road(List<Offset> on, bool lit) {
          final q = Path()..addPolygon(on, false);
          canvas.drawPath(q, line..strokeWidth = w + 5..color = lit ? _seen(col) : Color.lerp(_seen(col), land, .5)!);
          canvas.drawPath(q, line..strokeWidth = w + 1..color = lit ? const Color(0xFF2B343D) : Color.lerp(const Color(0xFF2B343D), land, .35)!);
        }

        road(pts, spot == null);
        if (spot != null && (i < spot.leg || i == spot.leg && spot.u > 0)) {
          final behind = i < spot.leg ? pts : [...pts.take((spot.u * fine).floor() + 1), at(i, spot.u)];
          if (behind.length > 1) road(behind, true);
        }
        _dashes(canvas, pts, z);
        continue;
      }
      canvas.drawPath(path, line..strokeWidth = w..color = spot == null ? col : Color.lerp(col, land, .5)!);
      if (spot != null && (i < spot.leg || i == spot.leg && spot.u > 0)) {
        final behind = i < spot.leg ? pts : [...pts.take((spot.u * fine).floor() + 1), at(i, spot.u)];
        if (behind.length > 1) {
          final done = Path()..addPolygon(behind, false);
          canvas.drawPath(done, line..strokeWidth = w..color = col);
          canvas.drawPath(done, line..strokeWidth = w * .28..color = Colors.white.withValues(alpha: .4));
        }
      }
      _light(canvas, pts, w, time + i * .37, spot == null ? 0 : i < spot.leg ? 9e9 : i == spot.leg ? spot.u * fine : 0);
    }
    // The stations of the way.
    final taken = <Rect>[if (spot != null && spot.doing != Doing.arrived) ride.leg(spot.leg).line?.mode == 'b' ? Rect.fromCenter(center: at(spot.leg, spot.u) - const Offset(0, 14), width: 78, height: 52) : Rect.fromCircle(center: at(spot.leg, spot.u), radius: 21)], late = <void Function()>[];
    final last = ride.way.legs.length - 1;
    // Where one starts or arrives on foot.
    for (final (i, n) in {(0, 0), (last, ride.stops(last) - 1)}) {
      if (ride.leg(i).line != null) continue;
      final q = legs[i][n * fine], goal = n > 0, there = spot?.doing == Doing.arrived;
      canvas.drawCircle(q, 9.5, Paint()..color = ink);
      canvas.drawCircle(q, 7.2, Paint()..color = paper);
      canvas.drawCircle(q, 4, Paint()..color = look.accent);
      if (goal) _flag(canvas, q, there ? math.sin(time * 5).abs() * 5 : 0);
      final t = _text(c.stops[ride.leg(i).stops[n]].label, 15.5, 750, ink, edge: land);
      late.add(() {
        if (goal) taken.add(Rect.fromLTRB(q.dx - 12, q.dy - 42, q.dx + 12, q.dy));
        _name(canvas, z, q, t, taken, 14, of: -1 - n);
      });
    }
    for (final (i, l) in ride.way.legs.indexed) {
      if (l.line == null) continue;
      final col = Color(l.line!.colour);
      for (var n = 0; n < l.stops.length; n++) {
        final q = legs[i][n * fine], ends = n == 0 || n == l.stops.length - 1;
        if (!(Offset.zero & z).inflate(60).contains(q)) continue;
        final gone = spot != null && (i < spot.leg || i == spot.leg && n <= spot.u + .02);
        if (!ends) {
          final r = (w * .62).clamp(3.0, 5.4);
          canvas.drawCircle(q, r, Paint()..color = gone ? Colors.white : paper);
          canvas.drawCircle(q, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.6..color = gone ? col : ink);
          // A bus stops at every corner: only the next names are written.
          if ((l.line!.bus || l.line!.far) && l.stops.length > 9 && (spot == null || spot.leg != i || (n - spot.u).abs() > 2.6)) continue;
          late.add(() => _name(canvas, z, q, _text(c.stops[l.stops[n]].label, 12.5, 650, ink, edge: land), taken, 10, of: l.stops[n]));
          continue;
        }
        final begin = i == 0 && n == 0, goal = i == last && n > 0, change = !begin && !goal;
        final beat = (time * .7) % 1, now = spot != null && spot.doing != Doing.ride && (spot.leg == i && n > 0 || spot.leg + 1 == i && n == 0);
        if (change && (now || spot == null) || goal && spot?.doing == Doing.arrived) {
          for (final x in [beat, (beat + .5) % 1]) {
            canvas.drawCircle(q, 9 + x * (now ? 34 : 18), Paint()..style = PaintingStyle.stroke..strokeWidth = 2.4 * (1 - x)..color = (goal ? look.accent : ink).withValues(alpha: .75 * (1 - x)));
          }
        }
        canvas.drawCircle(q, 9.5, Paint()..color = ink);
        canvas.drawCircle(q, 7.2, Paint()..color = paper);
        canvas.drawCircle(q, 4, Paint()..color = begin || goal ? look.accent : col);
        if (goal) _flag(canvas, q, spot?.doing == Doing.arrived ? (math.sin(time * 5).abs() * 5) : 0);
        final next = n > 0 && i < last ? ride.way.legs[i + 1].line : null;
        final t = _text(c.stops[l.stops[n]].label, 15.5, 750, ink, edge: land);
        if (n > 0 || begin || ride.way.legs[i - 1].line == null) {
          late.insert(0, () {
            if (goal) taken.add(Rect.fromLTRB(q.dx - 12, q.dy - 42, q.dx + 12, q.dy));
            _name(canvas, z, q, t, taken, spot != null && spot.doing != Doing.arrived && (at(spot.leg, spot.u) - q).distance < 22 ? 26 : 14, of: l.stops[n]);
            if (next != null) _bubble(canvas, z, q, l.line!, next, taken);
          });
        }
      }
    }
    for (final f in late) {
      f();
    }
    if (spot == null) return;
    if (spot.doing == Doing.change && spot.leg < last && ride.way.legs[spot.leg + 1].line != null) _arrows(canvas, legs[spot.leg + 1], w, time);
    if (spot.doing != Doing.arrived) _train(canvas, ride, spot, legs[spot.leg], fine);
  }

  static Color _seen(Color c) => seen(c);

  /// The white dashes in the middle of a road.
  void _dashes(Canvas canvas, List<Offset> pts, Size z) {
    const gap = 15.0, long = 7.0;
    final p = Paint()..strokeWidth = 1.7..strokeCap = StrokeCap.round..color = Colors.white.withValues(alpha: .85), area = (Offset.zero & z).inflate(20);
    var left = gap / 2;
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i], d = (b - a).distance;
      if (d < .01) continue;
      while (left < d) {
        final q = Offset.lerp(a, b, left / d)!;
        if (area.contains(q)) canvas.drawLine(q, q + (b - a) / d * long, p);
        left += gap;
      }
      left -= d;
    }
  }

  /// Small lights that run along a line in the direction of the journey.
  void _light(Canvas canvas, List<Offset> pts, double w, double time, double after) {
    const gap = 92.0, tail = 26.0;
    var left = gap - (time * 62) % gap;
    final p = Paint()..strokeCap = StrokeCap.round;
    for (var i = 1; i < pts.length; i++) {
      final a = pts[i - 1], b = pts[i], d = (b - a).distance;
      if (d < .01) continue;
      while (left < d) {
        final q = Offset.lerp(a, b, left / d)!, back = (a - b) / d;
        if (i > after) {
          for (var n = 0; n < 5; n++) {
            canvas.drawCircle(q + back * (tail * n / 5), w * (.34 - n * .045), p..color = Colors.white.withValues(alpha: .9 - n * .18));
          }
        }
        left += gap;
      }
      left -= d;
    }
  }

  /// Arrowheads on the line one changes to.
  void _arrows(Canvas canvas, List<Offset> pts, double w, double time) {
    var gone = 0.0;
    final marks = [for (var n = 0; n < 4; n++) 26.0 + n * 26 + (time * 40) % 26];
    for (var i = 1; i < pts.length && marks.isNotEmpty; i++) {
      final a = pts[i - 1], b = pts[i], d = (b - a).distance;
      while (marks.isNotEmpty && d > .01 && gone + d > marks.first) {
        final x = marks.removeAt(0), q = Offset.lerp(a, b, (x - gone) / d)!, u = (b - a) / d, n = Offset(-u.dy, u.dx), fade = (1 - (x - 26) / 108).clamp(0.0, 1.0);
        canvas.drawPath(Path()..addPolygon([q - u * 5 + n * 7, q + u * 4, q - u * 5 - n * 7], false),
            Paint()..style = PaintingStyle.stroke..strokeWidth = 4..strokeCap = StrokeCap.round..strokeJoin = StrokeJoin.round..color = Colors.white.withValues(alpha: fade));
      }
      gone += d;
    }
  }

  /// The bus, the train of this line with its lights on, or somebody on foot.
  void _train(Canvas canvas, Ride ride, RideSpot spot, List<Offset> pts, int fine) {
    final leg = ride.leg(spot.leg);
    final long = [0.0];
    for (var i = 1; i < pts.length; i++) {
      long.add(long.last + (pts[i] - pts[i - 1]).distance);
    }
    (Offset, Offset) place(double x) {
      var i = 1;
      while (i < pts.length - 1 && long[i] < x) {
        i++;
      }
      final d = long[i] - long[i - 1], u = d < .01 ? const Offset(1, 0) : (pts[i] - pts[i - 1]) / d;
      return (pts[i - 1] + u * (x - long[i - 1]), u);
    }

    final f = (spot.u * fine).clamp(0.0, pts.length - 1.0), i0 = math.min(pts.length - 2, f.floor());
    final x = long[i0] + (long[i0 + 1] - long[i0]) * (f - i0);
    if (leg.line == null) {
      final (q, _) = place(x);
      canvas.drawCircle(q, 15, Paint()..color = look.accent);
      final t = _icon(Icons.directions_walk_rounded, look.onAccent, 21);
      t.paint(canvas, q - Offset(t.width / 2, t.height / 2));
      return;
    }
    final col = Color(leg.line!.colour), size = (s.k / 42).clamp(.85, 1.3);
    if (leg.line!.mode == 'b') {
      // The bus is drawn from the side, upright, and leans with the road.
      final (q, u) = place(x);
      canvas.save();
      canvas.translate(q.dx, q.dy + 2);
      if (u.dx < 0) canvas.scale(-1, 1);
      canvas.rotate(math.atan2(u.dy, u.dx.abs()).clamp(-.3, .3));
      paintBus(canvas, col, x, size: math.max(.95, size));
      canvas.restore();
      return;
    }
    final cars = carsOf(leg.line!.mode);
    var gone = 0.0;
    final spots = <(double, Car)>[];
    for (final (n, car) in cars.indexed) {
      if (n > 0) gone += (cars[n - 1].long + car.long) / 2 * size + 2.5;
      if (n == 0 || x - gone >= 0) spots.add((math.max(0, x - gone), car));
    }
    for (final (y, car) in spots.reversed) {
      final (q, u) = place(y);
      canvas.save();
      canvas.translate(q.dx, q.dy);
      canvas.rotate(u.direction);
      paintCar(canvas, car, col, size, (s.k / 42).clamp(.4, 1.0));
      canvas.restore();
    }
  }

  static final Map<(int, int), TextPainter> _icons = {};
  static TextPainter _icon(IconData i, Color c, double size) => _icons[(i.codePoint, c.toARGB32())] ??= TextPainter(
      text: TextSpan(text: String.fromCharCode(i.codePoint), style: TextStyle(fontFamily: i.fontFamily, fontSize: size, color: c, height: 1)), textDirection: TextDirection.ltr)
    ..layout();

  /// "4 > 1": the line one leaves and the one one takes.
  void _bubble(Canvas canvas, Size z, Offset q, MetroLine a, MetroLine b, List<Rect> taken) {
    final x = _text(_short(a.spoken), 13, 750, onLine(a.colour)), y = _text(_short(b.spoken), 13, 750, onLine(b.colour)), arrow = _icon(Icons.arrow_forward_rounded, ink, 15);
    final wa = math.max(24.0, x.width + 12), wb = math.max(24.0, y.width + 12), all = wa + wb + 32;
    for (final d in [Offset(-all / 2, 20), Offset(-all / 2, -54), Offset(16, 14), Offset(-all - 16, 14), Offset(-all / 2, 42)]) {
      final r = (q + d) & Size(all, 34);
      if (taken.any((t) => t.overlaps(r)) || r.left < 4 || r.right > z.width - 4) continue;
      taken.add(r);
      final box = RRect.fromRectAndRadius(r, const Radius.circular(17));
      canvas.drawRRect(box.shift(const Offset(0, 2)), Paint()..color = const Color(0x45000000)..maskFilter = const MaskFilter.blur(BlurStyle.normal, 4));
      canvas.drawRRect(box, Paint()..color = paper);
      for (final (left, w, t, l) in [(r.left + 5, wa, x, a), (r.right - 5 - wb, wb, y, b)]) {
        final pill = RRect.fromRectAndRadius(Rect.fromLTWH(left, r.top + 5, w, 24), const Radius.circular(12));
        canvas.drawRRect(pill, Paint()..color = Color(l.colour));
        t.paint(canvas, pill.center - Offset(t.width / 2, t.height / 2));
      }
      arrow.paint(canvas, Offset(r.left + 5 + wa + 3.5, r.center.dy - arrow.height / 2));
      return;
    }
  }

  static String _short(String s) => s.length > 13 ? '${s.substring(0, 12)}…' : s;

  /// The pin on the last station.
  void _flag(Canvas canvas, Offset q, double up) {
    final t = q - Offset(0, 8 + up);
    canvas.drawPath(
        Path()
          ..moveTo(t.dx, t.dy)
          ..quadraticBezierTo(t.dx - 13, t.dy - 15, t.dx - 11, t.dy - 25)
          ..arcToPoint(Offset(t.dx + 11, t.dy - 25), radius: const Radius.circular(11.2))
          ..quadraticBezierTo(t.dx + 13, t.dy - 15, t.dx, t.dy),
        Paint()..color = look.accent);
    canvas.drawCircle(t - const Offset(0, 25), 4.8, Paint()..color = look.onAccent);
  }

  /// The person, as a blue dot with a slow ring around it.
  void _me(Canvas canvas, Offset q) {
    final x = (s.time * .5) % 1;
    canvas.drawCircle(q, 12 + 20 * x, Paint()..color = const Color(0xFF2E8BFF).withValues(alpha: .35 * (1 - x)));
    canvas.drawCircle(q, 10.5, Paint()..color = Colors.white);
    canvas.drawCircle(q, 7.5, Paint()..color = const Color(0xFF2E8BFF));
  }

  void _scale(Canvas canvas, Size z) {
    final km = [.5, 1.0, 2.0, 5.0, 10.0, 20.0, 50.0, 100.0, 200.0].firstWhere((x) => x * s.k > 46, orElse: () => 400.0), e = Offset(z.width - 16, z.height - 16);
    canvas.drawLine(e, e - Offset(km * s.k, 0), Paint()..color = ink..strokeWidth = 2);
    final t = TextPainter(text: TextSpan(text: distText(km), style: figure(12, c: ink)), textDirection: TextDirection.ltr)..layout();
    t.paint(canvas, e - Offset(t.width, t.height + 3));
  }

  @override
  bool shouldRepaint(_MetroPainter o) => true;
}
