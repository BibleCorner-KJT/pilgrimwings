import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'airline_colors.dart';
import 'app.dart';
import 'geo.dart';
import 'live.dart';
import 'offline.dart';
import 'sprites.dart';

class MapCamera extends ChangeNotifier {
  Offset _mid;
  double _zoom;
  Size size = const Size(390, 700);

  /// Space at the bottom covered by a card, so things centre above it.
  double coveredBelow = 0;
  /// True while a finger moves the map: a simpler outline of the world is
  /// drawn then, and the detailed one as soon as it stops.
  bool moving = false;
  static const minZoom = 1.2, maxZoom = 14.0;

  MapCamera(LatLon at, double zoom)
      : _mid = project(at.lat, at.lon),
        _zoom = zoom;

  Offset get mid => _mid;
  double get zoom => _zoom;
  double get world => 256 * math.pow(2, _zoom).toDouble();
  LatLon get centre => unproject(_mid);

  Offset toScreen(Offset p) {
    var dx = p.dx - _mid.dx;
    dx -= dx.roundToDouble();
    return Offset(size.width / 2 + dx * world, size.height / 2 + (p.dy - _mid.dy) * world);
  }

  /// Like [toScreen] but keeps a line in one piece across the date line.
  Offset toScreenRaw(Offset p, double shift) => Offset(
      size.width / 2 + (p.dx + shift - _mid.dx) * world,
      size.height / 2 + (p.dy - _mid.dy) * world);

  Offset fromScreen(Offset s) => Offset(_mid.dx + (s.dx - size.width / 2) / world,
      _mid.dy + (s.dy - size.height / 2) / world);

  void look(Offset mid, double zoom) {
    final lowest = math.max(minZoom, math.log(size.height / 256) / math.ln2);
    _zoom = zoom.clamp(lowest, maxZoom);
    final half = size.height / 2 / world;
    _mid = Offset(mid.dx - mid.dx.floorToDouble(),
        half >= .5 ? .5 : mid.dy.clamp(half, 1 - half));
    notifyListeners();
  }

  void settle() {
    moving = false;
    notifyListeners();
  }

  void show(LatLon p, {double? zoom}) {
    final z = zoom ?? _zoom, w = 256 * math.pow(2, z);
    look(project(p.lat, p.lon).translate(0, coveredBelow / 2 / w), z);
  }

  void zoomAt(Offset screen, double delta) {
    final before = fromScreen(screen);
    look(_mid, _zoom + delta);
    final after = fromScreen(screen);
    look(_mid + (before - after), _zoom);
  }

  (double, double) get halfKm {
    final perPx = 40075 * math.cos(centre.lat * math.pi / 180) / world;
    return (size.width / 2 * perPx, size.height / 2 * perPx);
  }
}

class MapView extends StatefulWidget {
  final MapCamera camera;
  final Aircraft? selected;
  final ValueChanged<Aircraft>? onPlane;
  final ValueChanged<Airport>? onAirport;
  final VoidCallback? onEmpty, onMoved;
  final bool onlySelected;
  const MapView(this.camera,
      {super.key,
      this.selected,
      this.onPlane,
      this.onAirport,
      this.onEmpty,
      this.onMoved,
      this.onlySelected = false});

  @override
  State<MapView> createState() => _MapViewState();
}

class _MapViewState extends State<MapView> with SingleTickerProviderStateMixin {
  late final Ticker _tick;
  final _frame = ValueNotifier<int>(0);
  Offset _anchor = Offset.zero;
  double _zoom0 = 0;

  /// Large and small drawings of every outline, for the current theme.
  Sprites? _big, _small;
  String _made = '';

  Future<void> _draw(Pal p, double dpr) async {
    final key = '${p.sea}|$dpr';
    if (key == _made) return;
    _made = key;
    final halo = p.brightness == Brightness.dark ? p.sea : null;
    final big = await Sprites.make(offline.shapes, dpr * 1.1, halo);
    final small = await Sprites.make(offline.shapes, dpr * .55, null);
    if (!mounted || _made != key) {
      big.dispose();
      small.dispose();
      return;
    }
    final old = [_big, _small];
    setState(() {
      _big = big;
      _small = small;
    });
    // The old pictures may still be on screen for one more frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final o in old) {
        o?.dispose();
      }
    });
  }

  @override
  void initState() {
    super.initState();
    // Ten pictures a second is smooth for planes and easy on the battery.
    _tick = createTicker((t) {
      final f = t.inMilliseconds ~/ 100;
      if (f != _frame.value) _frame.value = f;
    })..start();
  }

  @override
  void dispose() {
    _tick.dispose();
    _frame.dispose();
    _big?.dispose();
    _small?.dispose();
    super.dispose();
  }

  void _tap(Offset p) {
    final cam = widget.camera, now = DateTime.now();
    Aircraft? best;
    var near = 30.0;
    for (final a in live.planes.values) {
      if (a != widget.selected && !filter.shows(a)) continue;
      final q = a.atTime(now);
      final d = (cam.toScreen(project(q.lat, q.lon)) - p).distance;
      if (d < near) {
        near = d;
        best = a;
      }
    }
    if (best != null && widget.onPlane != null) return widget.onPlane!(best);
    Airport? port;
    near = 26;
    for (final a in offline.airports) {
      if (!BasePainter.showsAirport(a, cam.zoom)) continue;
      final d = (cam.toScreen(a.pos) - p).distance;
      if (d < near) {
        near = d;
        port = a;
      }
    }
    if (port != null && widget.onAirport != null) return widget.onAirport!(port);
    widget.onEmpty?.call();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (_, b) {
        final cam = widget.camera;
        cam.size = b.biggest;
        if (!widget.onlySelected) _draw(pal, MediaQuery.devicePixelRatioOf(context));
        final ratio = MediaQuery.textScalerOf(context).scale(1);
        return Listener(
            onPointerSignal: (e) {
              if (e is PointerScrollEvent) {
                cam.zoomAt(e.localPosition, -e.scrollDelta.dy / 240);
                widget.onMoved?.call();
              }
            },
            child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (d) => _tap(d.localPosition),
                onDoubleTapDown: (d) => cam.zoomAt(d.localPosition, 1),
                onDoubleTap: () => widget.onMoved?.call(),
                onScaleStart: (d) {
                  cam.moving = true;
                  _anchor = cam.fromScreen(d.localFocalPoint);
                  _zoom0 = cam.zoom;
                },
                onScaleUpdate: (d) {
                  cam.look(cam.mid, _zoom0 + math.log(d.scale) / math.ln2);
                  final now = cam.fromScreen(d.localFocalPoint);
                  cam.look(cam.mid + (_anchor - now), cam.zoom);
                },
                onScaleEnd: (_) {
                  cam.settle();
                  widget.onMoved?.call();
                },
                child: ClipRect(
                    child: Stack(fit: StackFit.expand, children: [
                  RepaintBoundary(child: CustomPaint(painter: BasePainter(cam, pal, ratio))),
                  RepaintBoundary(
                      child: CustomPaint(
                          painter: PlanesPainter(cam, pal, widget.selected,
                              widget.onlySelected, ratio, _big, _small, Listenable.merge([cam, _frame, filter])))),
                ]))));
      });
}

final Map<String, TextPainter> _texts = {};
TextPainter _label(String s, TextStyle st, double ratio) {
  final k = '$s|${st.fontSize}|${st.color}|${st.fontFamily}|$ratio';
  if (_texts.length > 1500) _texts.clear();
  return _texts[k] ??= TextPainter(
      text: TextSpan(text: s, style: st),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.linear(ratio.clamp(1, 1.4)))
    ..layout();
}

class BasePainter extends CustomPainter {
  final MapCamera cam;
  final Pal p;
  final double ratio;
  BasePainter(this.cam, this.p, this.ratio) : super(repaint: cam);

  static bool showsAirport(Airport a, double z) =>
      a.size == 3 ? z >= 5 : a.size == 2 ? z >= 7.5 : z >= 9;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = p.sea);
    final z = cam.zoom, w = cam.world;
    final tier = offline.tiers[z < 3.2 ? 0 : z < (cam.moving ? 8 : 6.2) ? 1 : 2];
    final n = tier.n;
    final a = cam.fromScreen(Offset.zero), b = cam.fromScreen(size.bottomRight(Offset.zero));
    final i0 = (a.dx * n).floor(), i1 = (b.dx * n).floor();
    final j0 = (a.dy * n).floor().clamp(0, n - 1), j1 = (b.dy * n).floor().clamp(0, n - 1);
    final s = w / n / MapTier.unit;
    final paints = [
      Paint()..color = p.land,
      Paint()..color = p.sea,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1 / s
        ..color = p.shore,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .9 / s
        ..color = p.line,
    ];
    for (var kind = 0; kind < 4; kind++) {
      for (var j = j0; j <= j1; j++) {
        for (var i = i0; i <= i1; i++) {
          final path = tier.cell(((i % n) + n) % n, j, kind);
          if (path == null) continue;
          canvas.save();
          canvas.translate(size.width / 2 + (i / n - cam.mid.dx) * w,
              size.height / 2 + (j / n - cam.mid.dy) * w);
          canvas.scale(s);
          canvas.drawPath(path, paints[kind]);
          canvas.restore();
        }
      }
    }
    _names(canvas, size, z);
  }

  void _names(Canvas canvas, Size size, double z) {
    final taken = <Rect>[];
    final area = (Offset.zero & size).inflate(20);
    bool free(Rect r) {
      for (final t in taken) {
        if (t.overlaps(r)) return false;
      }
      taken.add(r);
      return true;
    }

    final dot = Paint()..color = p.accent;
    final code = TextStyle(fontFamily: 'B612', fontSize: z >= 9 ? 13 : 11, color: p.muted);
    if (z >= 5) {
      for (final a in offline.airports) {
        if (!showsAirport(a, z)) continue;
        final c = cam.toScreen(a.pos);
        if (!area.contains(c)) continue;
        if (z >= 10.5) _runways(canvas, a, z);
        final t = _label(a.code, code, ratio);
        if (free(Rect.fromLTWH(c.dx - 4, c.dy - 8, t.width + 14, 18))) {
          canvas.drawCircle(c, 2.6, dot);
          t.paint(canvas, c + Offset(7, -t.height / 2));
        }
      }
    }
    final most = z < 3 ? 0 : z < 4 ? 1 : z < 5 ? 2 : z < 6 ? 4 : z < 7 ? 6 : 10;
    final city = TextStyle(
        fontFamily: 'Hanken',
        fontSize: 12.5,
        color: p.muted.withValues(alpha: .8),
        fontVariations: const [FontVariation('wght', 500)]);
    for (final q in offline.places) {
      if (q.rank > most) break;
      final c = cam.toScreen(q.pos);
      if (!area.contains(c)) continue;
      final t = _label(q.name, city, ratio);
      final r = Rect.fromLTWH(c.dx - t.width / 2 - 3, c.dy + 6, t.width + 6, t.height);
      if (free(r)) t.paint(canvas, Offset(c.dx - t.width / 2, c.dy + 6));
    }
  }

  void _runways(Canvas canvas, Airport a, double z) {
    final perPx = 40075000 * math.cos(a.lat * math.pi / 180) / cam.world;
    for (final r in a.runways) {
      if (r.from == null || r.to == null) continue;
      canvas.drawLine(
          cam.toScreen(project(r.from!.lat, r.from!.lon)),
          cam.toScreen(project(r.to!.lat, r.to!.lon)),
          Paint()
            ..color = p.edge
            ..strokeWidth = math.max(2.2, r.widthM / perPx));
    }
  }

  @override
  bool shouldRepaint(BasePainter o) => o.p != p || o.cam != cam || o.ratio != ratio;
}

class PlanesPainter extends CustomPainter {
  final MapCamera cam;
  final Pal p;
  final Aircraft? selected;
  final bool only;
  final double ratio;
  final Sprites? big, small;
  PlanesPainter(this.cam, this.p, this.selected, this.only, this.ratio, this.big,
      this.small, Listenable again)
      : super(repaint: again);

  void _line(Canvas canvas, List<Offset> pts, Paint paint, {bool dotted = false}) {
    if (pts.length < 2) return;
    final shift = -(pts.first.dx - cam.mid.dx).roundToDouble();
    final path = Path();
    for (final (i, q) in pts.indexed) {
      final s = cam.toScreenRaw(q, shift);
      i == 0 ? path.moveTo(s.dx, s.dy) : path.lineTo(s.dx, s.dy);
    }
    if (!dotted) {
      canvas.drawPath(path, paint);
      return;
    }
    final area = (Offset.zero & cam.size).inflate(10);
    for (final m in path.computeMetrics()) {
      final step = math.max(8.0, m.length / 1200);
      for (var d = 0.0; d < m.length; d += step) {
        final o = m.getTangentForOffset(d)?.position;
        if (o != null && area.contains(o)) canvas.drawCircle(o, 1.4, paint);
      }
    }
  }

  @override
  void paint(Canvas canvas, Size size) {
    final now = DateTime.now(), z = cam.zoom, sel = selected;
    final area = (Offset.zero & size).inflate(40);
    if (sel != null) {
      final here = sel.atTime(now);
      final solid = Paint()
        ..color = p.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final r = live.routeOf(sel);
      if (r != null) {
        _line(canvas, greatCircle(r.from.at, sel.trail.isEmpty ? here : sel.trail.first),
            Paint()
              ..color = p.accent.withValues(alpha: .55)
              ..style = PaintingStyle.stroke
              ..strokeWidth = 2.2);
        _line(canvas, greatCircle(here, r.to.at), Paint()..color = p.accent, dotted: true);
        for (final a in [r.from, r.to]) {
          final c = cam.toScreen(a.pos);
          canvas.drawCircle(c, 5, Paint()..color = p.sea);
          canvas.drawCircle(c, 5, Paint()
            ..color = p.accent
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5);
        }
      }
      if (sel.trail.isNotEmpty) {
        final pts = <Offset>[];
        for (final t in [...sel.trail, here]) {
          var q = project(t.lat, t.lon);
          if (pts.isNotEmpty) q = q.translate(-(q.dx - pts.last.dx).roundToDouble(), 0);
          pts.add(q);
        }
        _line(canvas, pts, solid);
      }
    }
    final k = z < 4 ? .42 : z < 5 ? .52 : z < 6 ? .68 : z < 7.5 ? .86 : 1.0;
    final fill = Paint()..color = p.ink;
    final ground = Paint()..color = p.muted;
    final alarm = Paint()..color = const Color(0xFFFF8A5C);
    final halo = Paint()
      ..color = p.sea
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    final shown = <(Aircraft, Offset)>[];
    if (!only) {
      for (final a in live.planes.values) {
        if (a == sel || !filter.shows(a)) continue;
        if (a.onGround && z < 9) continue;
        final q = a.atTime(now);
        final c = cam.toScreen(project(q.lat, q.lon));
        if (area.contains(c)) shown.add((a, c));
      }
    }
    void plane(Aircraft a, Offset c, double scale, Paint paint) {
      final s = offline.shapeFor(a.type, a.category);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate((a.track ?? 0) * math.pi / 180);
      canvas.scale(scale);
      if (z >= 5.5) {
        halo.strokeWidth = 1.6 / scale;
        canvas.drawPath(s.path, halo);
      }
      canvas.drawPath(s.path, paint);
      canvas.restore();
    }

    final onDark = p.brightness == Brightness.dark;
    Color colorOf(Aircraft a) => a.emergency != null
        ? alarm.color
        : a.onGround
            ? ground.color
            : (store.liveries ? planeColor(a.callsign, onDark: onDark) : null) ??
                fill.color;
    final sheet = k < .6 ? small : big;
    if (sheet != null) {
      sheet.draw(canvas, [
        for (final (a, c) in shown)
          Stamp(offline.shapeFor(a.type, a.category).id, c,
              (a.track ?? 0) * math.pi / 180, k, colorOf(a).toARGB32())
      ]);
    } else {
      for (final (a, c) in shown) {
        plane(a, c, k, Paint()..color = colorOf(a));
      }
    }
    if (shown.length < 60 && z >= 6 && store.labels.isNotEmpty) {
      final st = TextStyle(fontFamily: 'B612', fontSize: 11, color: p.ink);
      final taken = <Rect>[];
      for (final (a, c) in shown) {
        final s = labelFor(a);
        if (s.isEmpty) continue;
        final t = _label(s, st, ratio);
        final o = c + Offset(-t.width / 2, 17 * k);
        final r = o & t.size;
        if (taken.any(r.overlaps)) continue;
        taken.add(r);
        t.paint(canvas, o);
      }
    }
    if (sel != null) {
      final q = sel.atTime(now);
      final c = cam.toScreen(project(q.lat, q.lon));
      plane(sel, c, math.max(k, .9) * 1.25, sel.emergency != null ? alarm : (Paint()..color = p.accent));
      final name = sel.callsign.isEmpty ? sel.reg : offline.flightLabel(sel.callsign);
      if (name.isNotEmpty && !only) {
        final t = _label(name,
            TextStyle(fontFamily: 'B612', fontWeight: FontWeight.w700, fontSize: 13, color: p.onAccent),
            ratio);
        final r = Rect.fromLTWH(c.dx + 20, c.dy - 34, t.width + 18, t.height + 8);
        canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(8)),
            Paint()..color = p.accent);
        t.paint(canvas, r.topLeft + const Offset(9, 4));
      }
    }
  }

  static String labelFor(Aircraft a) {
    final l = store.labels, r = live.routeOf(a);
    return [
      if (l.contains('Flight'))
        a.callsign.isEmpty ? a.reg : offline.flightLabel(a.callsign),
      if (l.contains('Airline')) offline.airlineOf(a.callsign)?.name ?? '',
      if (l.contains('Route') && r != null) '${r.from.code}-${r.to.code}',
      if (l.contains('Aircraft')) a.type,
      if (l.contains('Altitude')) altText(a.altFt),
      if (l.contains('Speed')) speedText(a.speedKt),
    ].where((s) => s.isNotEmpty).join(' ');
  }

  @override
  bool shouldRepaint(PlanesPainter o) => true;
}
