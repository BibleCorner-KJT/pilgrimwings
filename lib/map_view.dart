// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;
import 'dart:ui' show PictureRecorder, PointMode;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'i18n.dart';
import 'app.dart';
import 'geo.dart';
import 'globe.dart';
import 'facts.dart';
import 'ground.dart';
import 'islands.dart';
import 'live.dart';
import 'looks.dart';
import 'me.dart';
import 'metro_layer.dart';
import 'mine.dart';
import 'offline.dart';
import 'pilgrim.dart';
import 'churches.dart';
import 'radio.dart';
import 'rivers.dart';
import 'replay.dart';
import 'ruler.dart';
import 'screens/churches.dart' show ChurchScreen;
import 'screens/map_screen.dart' show bigCamera;
import 'screens/onboard.dart' show OnboardScreen;
import 'screens/pilgrim.dart';
import 'screens/spot.dart';
import 'screens/aloft.dart' show MyFix;
import 'speed.dart';
import 'sprites.dart';
import 'store.dart' show Trip;
import 'way.dart';
import 'world.dart';

/// Raised when something on the map itself changed: weather that came in, an
/// airport map that was read, or the edge of the night that moved on.
final mapRedraw = ValueNotifier<int>(0);

/// Something to point out on the map: a gate, a lounge, or where you are.
class MapPin {
  final Offset pos;
  final String label;
  final IconData icon;

  /// Set for a moving pin, which then points that way.
  final double? heading;

  /// Its own colour, for a kind of place inside an airport.
  final Color? colour;
  const MapPin(this.pos, this.label, this.icon, {this.heading, this.colour});
}

class MapExtra {
  final List<MapPin> pins;
  final List<List<Offset>> lines;

  /// Lines of dots: what is only guessed.
  final List<List<Offset>> guess;

  /// Small dots without a name, for airports of past flights.
  final List<Offset> dots;
  /// Small dots with a name, for the stops of a journey.
  final List<(Offset, String)> named;
  const MapExtra(this.pins, {this.lines = const [], this.guess = const [], this.dots = const [], this.named = const []});
}

/// What is pointed out on the main map.
final mapExtra = ValueNotifier<MapExtra?>(null);

class MapCamera extends ChangeNotifier {
  Offset _mid;
  double _zoom;
  Size size = const Size(390, 700);

  /// Space at the bottom covered by a card, so things centre above it.
  double coveredBelow = 0;
  /// True while a finger moves the map: a simpler outline of the world is
  /// drawn then, and the detailed one as soon as it stops.
  bool moving = false;

  /// The pictures that are drawn now and where, so that they can be touched.
  List<(Spot, Offset)> spots = [];
  static const minZoom = 1.2, maxZoom = 18.5;

  /// For drawing a part of the flat map, without any limits.
  MapCamera._at(this._mid, this._zoom, this.size);

  MapCamera(LatLon at, double zoom)
      : _mid = project(at.lat, at.lon),
        _zoom = zoom;

  Offset get mid => _mid;
  double get zoom => _zoom;
  double get world => 256 * math.pow(2, _zoom).toDouble();
  LatLon get centre => unproject(_mid);

  /// The Earth as a ball instead of a flat map. The same map: close up both are alike.
  bool _globe = false;
  bool get globe => _globe;
  set globe(bool on) {
    if (on == _globe) return;
    _globe = on;
    look(_mid, _zoom);
  }

  Round? _round;

  /// The ball as it is seen now; null on the flat map and close up.
  Round? get round {
    if (!_globe || _zoom >= Round.done) return null;
    final r = _round;
    if (r != null && r.mid == _mid && r.zoom == _zoom && r.size == size) return r;
    return _round = Round(_mid, world, _zoom, size);
  }

  /// Turns the ball under the finger.
  void spin(Offset by) {
    final r = round;
    if (r == null) return look(_mid - by / world, _zoom);
    final c = centre, k = 180 / math.pi / r.radius;
    final la = (c.lat + by.dy * k).clamp(-84.0, 84.0);
    final cos = math.max(.25, math.cos(c.lat * math.pi / 180));
    look(project(la, wrapLon(c.lon - by.dx * k / cos)), _zoom);
  }

  Offset toScreen(Offset p) {
    if (round case final r?) return r.toScreen(p);
    var dx = p.dx - _mid.dx;
    dx -= dx.roundToDouble();
    return Offset(size.width / 2 + dx * world, size.height / 2 + (p.dy - _mid.dy) * world);
  }

  /// Like [toScreen] but keeps a line in one piece across the date line.
  Offset toScreenRaw(Offset p, double shift) => round?.toScreen(p) ?? Offset(
      size.width / 2 + (p.dx + shift - _mid.dx) * world,
      size.height / 2 + (p.dy - _mid.dy) * world);

  /// A line of places, ready to draw.
  Path trace(List<Offset> pts) {
    if (round case final r?) return r.trace(pts);
    final shift = -(pts[pts.length ~/ 2].dx - mid.dx).roundToDouble(), path = Path();
    for (final (i, q) in pts.indexed) {
      final s = toScreenRaw(q, shift);
      i == 0 ? path.moveTo(s.dx, s.dy) : path.lineTo(s.dx, s.dy);
    }
    return path;
  }

  Offset fromScreen(Offset s) => round?.fromScreen(s) ?? Offset(_mid.dx + (s.dx - size.width / 2) / world,
      _mid.dy + (s.dy - size.height / 2) / world);

  void look(Offset mid, double zoom) {
    // The whole ball fits on the screen with a little air around it.
    final lowest = _globe ? math.log(size.shortestSide * .36 * 2 * math.pi / 256) / math.ln2 : math.max(minZoom, math.log(size.height / 256) / math.ln2);
    _zoom = zoom.clamp(lowest, maxZoom);
    if (_globe && _zoom < Round.done) {
      _mid = Offset(mid.dx - mid.dx.floorToDouble(), mid.dy.clamp(.03, .97));
      notifyListeners();
      return;
    }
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
    if (_globe && z < Round.done) {
      look(project(p.lat, p.lon), z);
      if (coveredBelow > 0) spin(Offset(0, -coveredBelow / 2));
      return;
    }
    look(project(p.lat, p.lon).translate(0, coveredBelow / 2 / w), z);
  }

  /// Shows all of [pts], which may run past the date line.
  void fit(List<Offset> pts, {double closest = 10, double side = 60}) {
    if (pts.isEmpty) return;
    var box = Rect.fromPoints(pts.first, pts.first);
    for (final p in pts) {
      box = box.expandToInclude(Rect.fromPoints(p, p));
    }
    var z = closest;
    final h = size.height - coveredBelow;
    if (_globe) {
      final at = unproject(box.center), far = pts.map((p) => distanceKm(at, unproject(p))).reduce(math.max) / earthKm;
      final room = math.max(40, math.min(size.width / 2 - side, h / 2 - side * 1.2));
      // Up to a quarter of the way round, everything fits on one side.
      final r = room / math.sin(math.min(far + .02, math.pi / 2));
      look(box.center, math.min(closest, math.log(r * 2 * math.pi / 256) / math.ln2));
      if (coveredBelow > 0) spin(Offset(0, -coveredBelow / 2));
      return;
    }
    while (z > minZoom) {
      final w = 256 * math.pow(2, z);
      if (box.width * w < size.width - side * 2 && box.height * w < h - side * 2.4) break;
      z -= .1;
    }
    look(box.center.translate(0, coveredBelow / 2 / (256 * math.pow(2, z))), z);
  }

  void zoomAt(Offset screen, double delta) {
    final before = fromScreen(screen);
    look(_mid, _zoom + delta);
    // Around the ball there is no place to hold on to.
    if (round case final r? when (screen - size.center(Offset.zero)).distance > r.radius * .8) return;
    final after = fromScreen(screen);
    look(_mid + (before - after), _zoom);
  }

  (double, double) get halfKm {
    if (round case final r?) {
      double half(double px) => (px >= r.radius ? math.pi / 2 : math.asin(px / r.radius)) * earthKm;
      return (half(size.width / 2), half(size.height / 2));
    }
    final perPx = 40075 * math.cos(centre.lat * math.pi / 180) / world;
    return (size.width / 2 * perPx, size.height / 2 * perPx);
  }
}

class MapView extends StatefulWidget {
  final MapCamera camera;
  final Aircraft? selected;
  final ValueChanged<Aircraft>? onPlane;
  final ValueChanged<Airport>? onAirport;
  final void Function(Airport, String)? onGate;
  final ValueNotifier<MapExtra?>? extra;
  final VoidCallback? onEmpty, onMoved, onDragged;

  /// Keeps the selected plane in the middle.
  final bool follow;
  final bool onlySelected;
  const MapView(this.camera,
      {super.key,
      this.selected,
      this.onPlane,
      this.onAirport,
      this.onGate,
      this.extra,
      this.onEmpty,
      this.onMoved,
      this.onDragged,
      this.follow = false,
      this.onlySelected = false});

  @override
  State<MapView> createState() => _MapViewState();
}

class _MapViewState extends State<MapView> with SingleTickerProviderStateMixin {
  late final Ticker _tick;
  final _frame = ValueNotifier<int>(0);
  Offset _anchor = Offset.zero, _last = Offset.zero;
  double _zoom0 = 0;

  /// One-handed zoom: tap, then touch again and slide up or down.
  Offset? _quick;
  bool _slid = false, _wasQuick = false;
  final Map<int, Offset> _down2 = {};
  int get _fingers => _down2.length;

  /// Two fingers: the place between them and how far apart they were.
  (Offset, double)? _pinch;
  Offset _downAt = Offset.zero, _lastTap = Offset.zero;
  DateTime _down = DateTime(2000), _tapped = DateTime(2000);
  int _nightMin = 0;

  /// Large and small drawings of every outline, for the current theme.
  Sprites? _big, _small;
  String _made = '';

  Future<void> _draw(Pal p, double dpr) async {
    // Numbers, not the colour itself: finished builds print every colour alike.
    final key = '${p.sea.toARGB32()}|$dpr';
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
      // Close up, where the eye sees every step, it is thirty; far away five.
      final near = widget.camera.zoom, f = t.inMilliseconds ~/ (near >= 9 ? 33 : near < 4.5 ? 200 : 100);
      if (f == _frame.value) return;
      _frame.value = f;
      final sel = widget.selected, cam = widget.camera;
      if (widget.follow && sel != null && _fingers == 0) {
        final p = sel.atTime(DateTime.now());
        final c = cam.toScreen(project(p.lat, p.lon));
        final to = Offset(cam.size.width / 2, (cam.size.height - cam.coveredBelow) / 2);
        if ((c - to).distance > 2) cam.show(p);
      }
      if (t.inMinutes ~/ 2 != _nightMin) {
        _nightMin = t.inMinutes ~/ 2;
        if (!widget.onlySelected) mapRedraw.value++;
      }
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
    // While one measures, a tap is a place for the ruler.
    if (ruler.value case final l? when identical(cam, bigCamera)) {
      if (cam.round case final r? when r.flat == 0 && (p - cam.size.center(Offset.zero)).distance > r.radius) return;
      ruler.value = [...l, rulerMark(unproject(cam.fromScreen(p)), (q) => (cam.toScreen(q) - p).distance, (a) => BasePainter.showsAirport(a, cam.zoom))];
      return;
    }
    Aircraft? best;
    var near = 30.0;
    for (final a in live.planes.values) {
      if (a != widget.selected && !filter.shows(a) && Mine.of(a) == null) continue;
      final q = a.atTime(now);
      final d = (cam.toScreen(project(q.lat, q.lon)) - p).distance;
      if (d < near) {
        near = d;
        best = a;
      }
    }
    if (best == null && identical(cam, bigCamera)) {
      for (final (t, h) in Mine.ghosts) {
        if ((cam.toScreen(project(h.at.lat, h.at.lon)) - p).distance < 34) return go(OnboardScreen(trip: t));
      }
    }
    if (best != null && widget.onPlane != null) return widget.onPlane!(best);
    if (cam.zoom >= 14.6 && widget.onEmpty != null && _tapInside(p)) return;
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
    if (!widget.onlySelected && widget.onEmpty != null) {
      if (cam.zoom >= 9 && store.layers.contains('churches')) {
        for (final h in Churches.around(cam.centre, () {})) {
          if ((cam.toScreen(h.pos) - p).distance < 16) {
            go(ChurchScreen(h));
            return;
          }
        }
      }
      for (final h in pilgrim.shown(store.layers, store.holy)) {
        if (BasePainter.showsHoly(h, cam.zoom) &&
            (cam.toScreen(h.pos) - const Offset(0, 13) - p).distance < 24) {
          go(HolyScreen(h));
          return;
        }
      }
    }
    if (!widget.onlySelected) {
      Spot? spot;
      near = 26;
      for (final (q, at) in cam.spots) {
        final d = (at - p).distance;
        if (d < near) {
          near = d;
          spot = q;
        }
      }
      if (spot != null) return showSpot(context, spot);
    }
    widget.onEmpty?.call();
  }

  /// A gate or a place inside an airport.
  bool _tapInside(Offset p) {
    final cam = widget.camera;
    for (final a in offline.airports) {
      if (a.size < 2 || !world.mapped.contains(a.icao)) continue;
      if ((cam.toScreen(a.pos) - p).distance > cam.world * 2e-4) continue;
      final m = world.airMap(a.icao, () {});
      if (m == null) continue;
      var near = 20.0;
      GroundPlace? place;
      for (final q in m.places) {
        if (!showsKind(q.kind, cam.zoom)) continue;
        final d = (cam.toScreen(q.pos) - p).distance;
        if (d < near) {
          near = d;
          place = q;
        }
      }
      String? gate;
      for (final (s, at) in m.gates) {
        final d = (cam.toScreen(at) - p).distance;
        if (d < near) {
          near = d;
          gate = s;
        }
      }
      if (gate != null && widget.onGate != null) {
        widget.onGate!(a, gate);
        return true;
      }
      if (place != null) {
        say(place.label);
        return true;
      }
    }
    return false;
  }

  (Offset, double) get _two {
    final l = _down2.values.take(2).toList();
    return ((l[0] + l[1]) / 2, math.max(20, (l[0] - l[1]).distance));
  }

  void _pinchStart() {
    final (mid, span) = _two;
    _last = mid;
    _pinch = (widget.camera.fromScreen(mid), span);
    _zoom0 = widget.camera.zoom;
  }

  void _pointerDown(PointerDownEvent e) {
    _down2[e.pointer] = e.localPosition;
    if (_fingers == 2) _pinchStart();
    final now = DateTime.now();
    _wasQuick = false;
    if (_fingers == 1 &&
        now.difference(_tapped).inMilliseconds < 320 &&
        (e.localPosition - _lastTap).distance < 60) {
      _quick = e.localPosition;
      _wasQuick = true;
      _slid = false;
      _zoom0 = widget.camera.zoom;
      _anchor = widget.camera.fromScreen(e.localPosition);
    } else {
      _quick = null;
    }
    _down = now;
    _downAt = e.localPosition;
  }

  void _pointerMove(PointerMoveEvent e) {
    if (!_down2.containsKey(e.pointer)) return;
    _down2[e.pointer] = e.localPosition;
    // Read from the fingers themselves, so it also works on a map inside a
    // page that can be scrolled.
    if (_fingers >= 2 && _pinch != null) {
      final cam = widget.camera..moving = true;
      final (mid, span) = _two;
      cam.look(cam.mid, _zoom0 + math.log(span / _pinch!.$2) / math.ln2);
      if (cam.round != null) {
        if (!widget.follow) cam.spin(mid - _last);
        _last = mid;
        _pinch = (cam.fromScreen(mid), _pinch!.$2);
        return;
      }
      if (!widget.follow) cam.look(cam.mid + (_pinch!.$1 - cam.fromScreen(mid)), cam.zoom);
      return;
    }
    final q = _quick;
    if (q == null || _fingers != 1) return;
    final dy = e.localPosition.dy - q.dy;
    if (dy.abs() > 6) _slid = true;
    if (!_slid) return;
    final cam = widget.camera..moving = true;
    // Down is closer, up is further away; the touched place stays put.
    cam.look(cam.mid, _zoom0 + dy / 110);
    if (!widget.follow && cam.round == null) cam.look(cam.mid + (_anchor - cam.fromScreen(q)), cam.zoom);
  }

  void _pointerUp(PointerEvent e) {
    _down2.remove(e.pointer);
    if (_pinch != null) {
      _wasPinch = _fingers > 0;
      if (_fingers >= 2) {
        _pinchStart();
      } else {
        _pinch = null;
        if (_fingers == 0) _moveEnd();
      }
      return;
    }
    if (_wasPinch && _fingers == 0) {
      _wasPinch = false;
      return _moveEnd();
    }
    final now = DateTime.now();
    if (_quick != null && _fingers == 0) {
      if (!_slid && e is PointerUpEvent) widget.camera.zoomAt(_quick!, 1);
      _quick = null;
      _tapped = DateTime(2000);
      widget.camera.settle();
      widget.onMoved?.call();
    } else if (e is PointerUpEvent &&
        now.difference(_down).inMilliseconds < 250 &&
        (e.localPosition - _downAt).distance < 12) {
      _tapped = now;
      _lastTap = e.localPosition;
    }
  }

  bool _wasPinch = false;
  void _moveEnd() {
    widget.camera.settle();
    widget.onMoved?.call();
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
            onPointerDown: _pointerDown,
            onPointerMove: _pointerMove,
            onPointerUp: _pointerUp,
            onPointerCancel: _pointerUp,
            child: RawGestureDetector(
                behavior: HitTestBehavior.opaque,
                gestures: {
                  TapGestureRecognizer: GestureRecognizerFactoryWithHandlers<TapGestureRecognizer>(
                      TapGestureRecognizer.new, (r) => r.onTapUp = (d) {
                            if (!_wasQuick) _tap(d.localPosition);
                          }),
                  _MapDrag: GestureRecognizerFactoryWithHandlers<_MapDrag>(
                      _MapDrag.new,
                      (r) => r
                        ..onStart = (d) {
                          if (_wasQuick || _pinch != null) return;
                          widget.onDragged?.call();
                          cam.moving = true;
                          _zoom0 = cam.zoom;
                          _last = d.localFocalPoint;
                          _anchor = cam.fromScreen(d.localFocalPoint);
                        }
                        ..onUpdate = (d) {
                          if (_wasQuick || _pinch != null) return;
                          // The touchpad of a computer has no fingers to look at.
                          if (_down2.isEmpty) cam.look(cam.mid, _zoom0 + math.log(d.scale) / math.ln2);
                          if (_fingers > 1) return;
                          if (cam.round != null) {
                            cam.spin(d.localFocalPoint - _last);
                            _last = d.localFocalPoint;
                            // Should the ball become flat now, it goes on from here.
                            _anchor = cam.fromScreen(_last);
                            return;
                          }
                          cam.look(cam.mid + (_anchor - cam.fromScreen(d.localFocalPoint)), cam.zoom);
                        }
                        ..onEnd = (_) {
                          if (!_wasQuick && _pinch == null) _moveEnd();
                        }),
                },
                child: ClipRect(
                    child: Stack(fit: StackFit.expand, children: [
                  RepaintBoundary(child: CustomPaint(
                          painter: BasePainter(cam, pal, ratio, plain: widget.onlySelected, extra: widget.extra))),
                  RepaintBoundary(
                      child: CustomPaint(
                          painter: PlanesPainter(cam, pal, widget.selected,
                              widget.onlySelected, ratio, _big, _small, Listenable.merge([cam, _frame, filter, replay])))),
                ]))));
      });
}

/// Takes the fingers at once when there are two, before a page around the map
/// starts to scroll.
class _MapDrag extends ScaleGestureRecognizer {
  int _n = 0;
  @override
  void addAllowedPointer(PointerDownEvent event) {
    super.addAllowedPointer(event);
    if (++_n >= 2) resolve(GestureDisposition.accepted);
  }

  @override
  void didStopTrackingLastPointer(int pointer) {
    _n = 0;
    super.didStopTrackingLastPointer(pointer);
  }
}

final Map<String, TextPainter> _texts = {};
TextPainter _label(String s, TextStyle st, double ratio) {
  final k = '$s|${st.fontSize}|${st.color?.toARGB32()}|${st.fontFamily}|'
      '${st.fontWeight?.value}|${st.fontVariations?.first.value}|${st.fontStyle?.index}|$ratio';
  if (_texts.length > 1500) _texts.clear();
  return _texts[k] ??= TextPainter(
      text: TextSpan(text: s, style: st),
      textDirection: TextDirection.ltr,
      textScaler: TextScaler.linear(ratio.clamp(1, 1.4)))
    ..layout();
}

/// An icon as something that can be painted on the map.
TextPainter _glyph(IconData i, double size, Color c) => _label(String.fromCharCode(i.codePoint),
    TextStyle(fontFamily: i.fontFamily, fontSize: size, color: c, height: 1), 1);

/// Whether this kind of place is drawn now: all from close by, or only what
/// was asked for, and then from farther away.
bool showsKind(String kind, double z) =>
    groundOnly.value.isEmpty ? z >= groundKinds[kind]!.$3 : z >= 13.4 && groundOnly.value.contains(kind);

class BasePainter extends CustomPainter {
  final MapCamera cam;
  final Pal p;
  final double ratio;
  final ValueNotifier<MapExtra?>? extra;
  BasePainter(this.cam, this.p, this.ratio, {this.plain = false, this.extra})
      : super(repaint: Listenable.merge([cam, mapRedraw, extra, groundOnly, ruler]));

  /// The small map of one flight: no symbols, night or weather.
  final bool plain;

  static bool isHub(Airport a) => store.layers.contains('hubs') && world.hubs.contains(a.icao);
  static bool showsLandmark(Spot s, double z) => z >= (s.rank == 1 ? 3.2 : 5);

  /// How the map calls an airport: by its code, or by the name of its island.
  static String nameOnMap(Airport a, double z) => switch (islands[a.iata]) {
        final n? => z < 9 ? n : '$n  ${a.code}',
        _ => a.code,
      };

  /// The main airport of every capital, which then carries its star.
  static final Map<Airport, Place> _capitals = () {
    final out = <Airport, Place>{};
    for (final q in offline.places) {
      // These have no airport of their own close by, so their star stands alone.
      if (!q.capital || const {'Jerusalem', 'Nicosia', 'Monaco', 'San Marino', 'Vaduz', 'Vatican City', 'Andorra'}.contains(q.name)) continue;
      final at = unproject(q.pos);
      Airport? best;
      var cost = double.infinity;
      for (final a in offline.airports) {
        // Marka is the small airport of Amman.
        if (a.size < 2 || (a.lat - at.lat).abs() > .7 || a.iata == 'ADJ') continue;
        final d = distanceKm(a.at, at);
        if (d > 65) continue;
        final x = d + (world.hubs.contains(a.icao) ? 0 : 100) + (3 - a.size) * 200;
        if (x < cost) {
          cost = x;
          best = a;
        }
      }
      // Rome comes before the Vatican, which has no airport of its own.
      if (best != null) out.putIfAbsent(best, () => q);
    }
    return out;
  }();
  static Place? capitalOf(Airport a) => _capitals[a];
  static final List<Place> _allCapitals = [for (final q in offline.places) if (q.capital) q];
  static double _starSize(double z) => z < 2.2 ? 3.8 : z < 3 ? 5 : z < 4 ? 6.4 : 8;

  static final Path _starShape = () {
    final p = Path();
    for (var i = 0; i < 10; i++) {
      final o = Offset.fromDirection(-math.pi / 2 + i * math.pi / 5, i.isEven ? 1 : .46);
      i == 0 ? p.moveTo(o.dx, o.dy) : p.lineTo(o.dx, o.dy);
    }
    return p..close();
  }();

  /// The star of a capital city.
  void _star(Canvas canvas, Offset c, double r) {
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.scale(r);
    canvas.drawPath(_starShape, Paint()..style = PaintingStyle.stroke..strokeWidth = 4.4 / r..strokeJoin = StrokeJoin.round..color = p.sea);
    canvas.drawPath(_starShape, Paint()..color = p.brightness == Brightness.dark ? const Color(0xFFFFD257) : const Color(0xFFB4540A));
    canvas.restore();
  }

  TextStyle get _capitalStyle => TextStyle(fontFamily: wordFont, fontSize: 13.5, color: p.ink, fontVariations: const [FontVariation('wght', 750)]);
  static bool showsHoly(Holy h, double z) => z >= const [0, 4, 5.2, 6.4, 7.6][h.rank];
  static bool showsAirport(Airport a, double z) =>
      isHub(a) ? z >= 3.2 : a.size == 3 ? z >= 5 : a.size == 2 ? z >= 7.5 : z >= 9;

  @override
  void paint(Canvas canvas, Size size) {
    final z = cam.zoom;
    if (cam.round case final r?) {
      _ball(canvas, size, r);
    } else {
      _flat(canvas, size);
    }
    if (p.fills != null && z < 9.5) _scenery(canvas, size, z);
    if (p.lights != null) _lights(canvas, size, z);
    if (!plain && z < 10 && store.layers.contains('night')) _night(canvas, size);
    _names(canvas, size, z);
    if (extra?.value case final e?) _extra(canvas, size, e);
    if (ruler.value case final l? when identical(cam, bigCamera)) _ruler(canvas, size, l);
  }

  /// The ruler: the shortest way, a tick every thousand kilometres, and how
  /// far it is.
  void _ruler(Canvas canvas, Size size, List<Mark> l) {
    final area = (Offset.zero & size).inflate(30);
    Paint pen(Color c, double w) => Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = w
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round;
    final words = <(Offset, String, bool)>[];
    for (var i = 1; i < l.length; i++) {
      final km = distanceKm(l[i - 1].$1, l[i].$1);
      if (km < .01) continue;
      final pts = greatCircle(l[i - 1].$1, l[i].$1, steps: (km / 60).round().clamp(24, 240)), path = cam.trace(pts);
      canvas.drawPath(path, pen(p.surface.withValues(alpha: .85), 7));
      canvas.drawPath(path, pen(p.accent, 3.4));
      for (var k = 1000.0; k < km; k += 1000) {
        final x = k / km * (pts.length - 1), j = math.min(x.floor(), pts.length - 2);
        final a = cam.toScreen(pts[j]), b = cam.toScreen(pts[j + 1]);
        if (!area.contains(a) || !area.contains(b) || a == b) continue;
        final at = Offset.lerp(a, b, x - j)!, n = Offset.fromDirection((b - a).direction + math.pi / 2, 5);
        canvas.drawLine(at - n, at + n, pen(p.accent, 2));
      }
      // In the middle, or where the line can be seen.
      for (final f in const [.5, .4, .6, .3, .7, .2, .8]) {
        final c = cam.toScreen(pts[(f * (pts.length - 1)).round()]);
        if (!area.deflate(70).contains(c)) continue;
        words.add((c, kmText(km), true));
        break;
      }
    }
    for (final (at, name) in l) {
      final c = cam.toScreen(project(at.lat, at.lon));
      if (!area.contains(c)) continue;
      canvas.drawCircle(c, 8, Paint()..color = p.surface);
      canvas.drawCircle(c, 5.6, Paint()..color = p.accent);
      if (name.isNotEmpty) words.add((c + const Offset(0, 24), name, false));
    }
    for (final (c, s, strong) in words) {
      final t = _label(s, TextStyle(fontFamily: strong ? 'B612' : wordFont, fontFamilyFallback: const ['Hanken', 'NotoArabic', 'NotoSans'], fontSize: 14, color: strong ? p.onAccent : p.ink,
          fontWeight: strong ? FontWeight.w700 : null, fontVariations: strong ? null : const [FontVariation('wght', 700)]), ratio);
      final r = Rect.fromCenter(center: c, width: t.width + 14, height: t.height + 6);
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(8)), Paint()..color = strong ? p.accent : p.surface.withValues(alpha: .88));
      t.paint(canvas, r.topLeft + const Offset(7, 3));
    }
  }

  // --- The ball -------------------------------------------------------------

  static Skin? _whole, _part;
  static DateTime _peeled = DateTime(2000);

  String get _skinKey => '${p.sea.toARGB32()}|${p.land.toARGB32()}|${p.line.toARGB32()}|${p.fills?.first.toARGB32()}|${store.layers.contains('rivers')}|${Rivers.ready(() => mapRedraw.value++) != null}';

  /// A picture of a part of the flat map; [most] pixels at most on a side.
  Skin _peel(Rect box, double zoom, int most) {
    final w = 256 * math.pow(2, zoom).toDouble(), size = Size(box.width * w, box.height * w);
    final k = math.min(2.0, most / size.longestSide);
    final flat = MapCamera._at(box.center, zoom, size);
    final rec = PictureRecorder(), c = Canvas(rec);
    c.scale(k);
    BasePainter(flat, p, ratio, plain: true)._flat(c, size);
    // The flat map ends before the South Pole, but the land does not.
    final south = (project(-84.4, 0).dy - box.top) * w;
    if (south < size.height) c.drawRect(Rect.fromLTRB(0, south, size.width, size.height), Paint()..color = p.fills?[3] ?? p.land);
    final pic = rec.endRecording(), im = pic.toImageSync(math.max(1, (size.width * k).round()), math.max(1, (size.height * k).round()));
    pic.dispose();
    return Skin(im, box, _skinKey, zoom);
  }

  void _keepSkin(Skin? old) {
    // It may still be on the screen for one more frame.
    if (old != null) WidgetsBinding.instance.addPostFrameCallback((_) => old.image.dispose());
  }

  void _ball(Canvas canvas, Size size, Round r) {
    final dark = p.brightness == Brightness.dark, all = Offset.zero & size, c = size.center(Offset.zero);
    if (r.flat < 1 && r.radius < size.longestSide) {
      // Around the Earth: the calm of the page, and the light of the air.
      canvas.drawRect(all, Paint()..color = Color.lerp(p.surface, dark ? Colors.black : p.sea, dark ? .5 : .12)!);
      if (dark) {
        for (var i = 0; i < 90; i++) {
          final x = (i * 7919 % 1000) / 1000 * size.width, y = (i * 6271 % 997) / 997 * size.height;
          canvas.drawCircle(Offset(x, y), i % 7 == 0 ? 1.1 : .6, Paint()..color = Colors.white.withValues(alpha: .25 + i % 5 * .1));
        }
      }
      final glow = dark ? const Color(0xFF6FB6FF) : const Color(0xFF4A8FCC);
      canvas.drawCircle(c, r.radius * 1.12, Paint()
            ..shader = RadialGradient(colors: [glow.withValues(alpha: dark ? .55 : .4), glow.withValues(alpha: 0)], stops: const [.88, 1]).createShader(Rect.fromCircle(center: c, radius: r.radius * 1.12)));
      canvas.drawCircle(c, r.radius, Paint()..color = p.sea);
    } else {
      canvas.drawRect(all, Paint()..color = p.sea);
    }
    final m = r.mesh;
    if (m.box.isEmpty) return;
    if (_whole?.key != _skinKey) {
      final old = _whole;
      _whole = _peel(const Rect.fromLTWH(0, 0, 1, 1), 3, 2048);
      _keepSkin(old);
    }
    _whole!.lay(canvas, m, all: true);
    if (cam.zoom > 2.9) {
      final need = m.box, was = _part, now = DateTime.now();
      final z = cam.zoom + math.log(r.radius * 2 * math.pi / cam.world) / math.ln2;
      final short = was == null || was.key != _skinKey || (was.zoom - z).abs() > .55 ||
          need.left < was.box.left || need.right > was.box.right || need.top < was.box.top || need.bottom > was.box.bottom;
      // While a finger moves the ball, the larger picture below fills the gaps.
      if (short && (!cam.moving || was?.key != _skinKey || now.difference(_peeled).inMilliseconds > 220)) {
        _peeled = now;
        final box = Rect.fromLTRB(need.left - need.width * .12, math.max(0, need.top - need.height * .12), need.right + need.width * .12, math.min(1, need.bottom + need.height * .12));
        _part = _peel(box, z, 2048);
        _keepSkin(was);
      }
      _part!.lay(canvas, m, all: false);
    }
    if (r.radius < size.longestSide && r.flat == 0) {
      // A soft shade towards the rim makes it round.
      canvas.drawCircle(c, r.radius + .4, Paint()
            ..shader = RadialGradient(colors: [Colors.transparent, (dark ? Colors.black : const Color(0xFF10324F)).withValues(alpha: dark ? .32 : .24)], stops: const [.62, 1])
                .createShader(Rect.fromCircle(center: c, radius: r.radius)));
    }
  }

  // --- The flat map ---------------------------------------------------------

  /// Land, water, borders and rivers.
  void _flat(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = p.sea);
    final z = cam.zoom, w = cam.world;
    final tierNo = z < 3.2 ? 0 : z < (cam.moving ? 8 : 6.2) ? 1 : 2;
    final tier = offline.tiers[tierNo];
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
      if (kind == 1 && p.fills != null) _countries(canvas, size, n, i0, i1, j0, j1, tierNo);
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
    if (store.layers.contains('rivers')) _rivers(canvas, size, z);
  }

  Color get _water => Color.lerp(p.sea, const Color(0xFF3F8FD6), p.brightness == Brightness.dark ? .78 : .55)!;

  /// The great rivers: the largest from far away, the others when one comes closer.
  void _rivers(Canvas canvas, Size size, double z) {
    final l = Rivers.ready(() => mapRedraw.value++);
    if (l == null) return;
    final w = cam.world, area = (Offset.zero & size).inflate(6);
    for (final r in l) {
      if (z < r.from || cam.moving && r.rank > 5) continue;
      final shift = -(r.box.center.dx - cam.mid.dx).roundToDouble();
      final a = cam.toScreenRaw(r.box.topLeft, shift), b = cam.toScreenRaw(r.box.bottomRight, shift);
      if (!Rect.fromPoints(a, b).inflate(1).overlaps(area)) continue;
      final k = w / River.unit, o = cam.toScreenRaw(Offset.zero, shift);
      canvas.save();
      canvas.translate(o.dx, o.dy);
      canvas.scale(k);
      canvas.drawPath(
          r.path,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round
            ..strokeWidth = ((z - r.from) * .35 + (r.rank < 3 ? 1.3 : .9)).clamp(.8, r.rank < 3 ? 3.4 : 2.4) / k
            ..color = _water);
      canvas.restore();
    }
  }

  /// The great lakes by their names, on the water.
  void _lakeNames(Canvas canvas, Size size, double z, bool Function(Rect) free) {
    if (!store.layers.contains('rivers') || Rivers.ready(() => mapRedraw.value++) == null) return;
    final area = Offset.zero & size;
    for (final l in Lake.all) {
      if (z < l.from) continue;
      final c = cam.toScreen(l.pos);
      if (!area.contains(c)) continue;
      final t = _label(l.name, TextStyle(fontFamily: wordFont, fontFamilyFallback: const ['Hanken', 'NotoArabic', 'NotoSans'], fontSize: 12.5, fontStyle: FontStyle.italic, color: Color.lerp(_water, p.ink, .35), fontVariations: const [FontVariation('wght', 700)]), ratio);
      // In the middle, or a little above or below when a city stands there.
      for (final y in const [0.0, 16.0, -16.0, 30.0]) {
        final o = c - Offset(t.width / 2, t.height / 2 - y);
        if (!free(o & t.size)) continue;
        t.paint(canvas, o);
        break;
      }
    }
  }

  /// The name of a river, once, where it is longest on the screen.
  void _riverNames(Canvas canvas, Size size, double z, bool Function(Rect) free) {
    if (!store.layers.contains('rivers') || z < 3.8) return;
    final l = Rivers.ready(() => mapRedraw.value++), done = <String>{};
    if (l == null) return;
    final area = Offset.zero & size;
    for (final r in l) {
      if (z < r.from + (r.known ? .9 : 2.2) || done.contains(r.name)) continue;
      final shift = -(r.box.center.dx - cam.mid.dx).roundToDouble();
      if (cam.round == null && !Rect.fromPoints(cam.toScreenRaw(r.box.topLeft, shift), cam.toScreenRaw(r.box.bottomRight, shift)).inflate(1).overlaps(area)) continue;
      final inside = [
        for (final q in r.pieces)
          for (final o in q)
            if (cam.toScreenRaw(o, shift) case final c when area.deflate(40).contains(c)) c
      ];
      if (inside.length < 3) continue;
      final t = _label(r.name, TextStyle(fontFamily: wordFont, fontFamilyFallback: const ['Hanken', 'NotoArabic', 'NotoSans'], fontSize: 12, fontStyle: FontStyle.italic, color: _water, fontVariations: const [FontVariation('wght', 650)]), ratio);
      for (final at in const [.5, .35, .65, .2, .8]) {
        final o = inside[(inside.length * at).floor()] + const Offset(6, -7);
        if (!free(o & t.size)) continue;
        t.paint(canvas, o);
        done.add(r.name);
        break;
      }
    }
  }

  /// Orthodox churches of the directory, when one looks closely.
  void _churches(Canvas canvas, Rect area, double z, bool Function(Rect) free) {
    if (z < 9 || !store.layers.contains('churches')) return;
    final small = z < 11, named = <(Church, Offset)>[];
    var n = 0;
    for (final h in Churches.around(cam.centre, () => mapRedraw.value++)) {
      final c = cam.toScreen(h.pos);
      if (!area.contains(c) || !free(Rect.fromCircle(center: c, radius: small ? 9 : 12)) || ++n > 140) continue;
      canvas.drawCircle(c, small ? 7 : 9, Paint()..color = const Color(0xFF7A1F2B));
      paintCross(canvas, c, small ? 10 : 13, const Color(0xFFF6D98A));
      if (z >= 12.5 && (h.name.isNotEmpty || h.english.isNotEmpty)) named.add((h, c));
    }
    // The names last, where the crosses leave room.
    for (final (h, c) in named) {
      final t = _label(h.title, TextStyle(fontFamily: wordFont, fontFamilyFallback: const ['Hanken', 'NotoArabic', 'NotoSans'], fontSize: 12, color: p.ink, fontVariations: const [FontVariation('wght', 650)]), ratio);
      final o = c + Offset(-t.width / 2, 11);
      if (free(o & t.size)) t.paint(canvas, o);
    }
  }

  /// Cities as warm lights: a wide glow, a closer one and a bright middle.
  void _lights(Canvas canvas, Size size, double z) {
    final area = (Offset.zero & size).inflate(30);
    final big = <Offset>[], small = <Offset>[];
    for (final q in offline.places) {
      final c = cam.toScreen(q.pos);
      if (area.contains(c)) (q.rank < 4 ? big : small).add(c);
    }
    final k = (.55 + (z - 2) * .22).clamp(.5, 2.4);
    for (final (l, s) in [(small, 1.0), (big, 2.0)]) {
      for (final (w, a) in const [(16.0, .09), (8.0, .2), (2.4, .95)]) {
        canvas.drawPoints(
            PointMode.points,
            l,
            Paint()
              ..color = p.lights!.withValues(alpha: a)
              ..strokeCap = StrokeCap.round
              ..strokeWidth = w * k * (w < 2 ? math.sqrt(s) : s));
      }
    }
  }

  void _extra(Canvas canvas, Size size, MapExtra e) {
    final area = (Offset.zero & size).inflate(60);
    final under = Paint()
      ..color = p.surface.withValues(alpha: .7)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round;
    final over = Paint()
      ..color = p.accent
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round;
    for (final l in e.lines) {
      if (l.length < 2) continue;
      final path = cam.trace(l);
      canvas.drawPath(path, under);
      canvas.drawPath(path, over);
    }
    for (final l in e.guess) {
      if (l.length < 2) continue;
      for (final m in cam.trace(l).computeMetrics()) {
        final step = math.max(9.0, m.length / 1200);
        for (var d = 0.0; d < m.length; d += step) {
          final o = m.getTangentForOffset(d)?.position;
          if (o == null || !area.contains(o)) continue;
          canvas.drawCircle(o, 2.6, Paint()..color = p.surface.withValues(alpha: .7));
          canvas.drawCircle(o, 1.6, Paint()..color = p.accent);
        }
      }
    }
    for (final d in e.dots) {
      final c = cam.toScreen(d);
      canvas.drawCircle(c, 4.4, Paint()..color = p.surface);
      canvas.drawCircle(c, 3.2, Paint()..color = p.accent);
    }
    final names = <Rect>[];
    for (final (at, s) in e.named) {
      final c = cam.toScreen(at);
      if (!area.contains(c)) continue;
      canvas.drawCircle(c, 7, Paint()..color = p.surface);
      canvas.drawCircle(c, 5, Paint()..color = p.accent);
      final t = _label(s, TextStyle(fontFamily: wordFont, fontSize: 14, color: p.ink,
          fontVariations: const [FontVariation('wght', 700)]), ratio);
      // Below the dot, or above or beside it when that place is taken.
      for (final o in [
        Offset(-t.width / 2, 11), Offset(-t.width / 2, -13 - t.height), Offset(12, -t.height / 2),
        Offset(-12 - t.width, -t.height / 2),
      ]) {
        final r = ((c + o) & t.size).inflate(3);
        if (names.any((x) => x.overlaps(r))) continue;
        names.add(r);
        canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(6)),
            Paint()..color = p.surface.withValues(alpha: .86));
        t.paint(canvas, c + o);
        break;
      }
    }
    for (final q in e.pins) {
      final c = cam.toScreen(q.pos);
      if (!area.contains(c)) continue;
      canvas.drawCircle(c, 21, Paint()..color = p.surface);
      canvas.drawCircle(c, 18, Paint()..color = q.colour ?? p.accent);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate((q.heading ?? 0) * math.pi / 180);
      final g = _glyph(q.icon, 23, q.colour == null ? p.onAccent : Colors.white);
      g.paint(canvas, Offset(-g.width / 2, -g.height / 2));
      canvas.restore();
      if (q.label.isEmpty) continue;
      final t = _label(q.label, TextStyle(fontFamily: wordFont, fontSize: 15, color: p.ink,
          fontVariations: const [FontVariation('wght', 700)]), ratio);
      final r = Rect.fromCenter(center: c + Offset(0, 36 + t.height / 2 - 8), width: t.width + 18, height: t.height + 8);
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(9)), Paint()..color = p.surface);
      t.paint(canvas, r.center - Offset(t.width / 2, t.height / 2));
    }
  }

  void _countries(Canvas canvas, Size size, int n, int i0, int i1, int j0, int j1, int t) {
    final tier = offline.fills[t], w = cam.world, s = w / n / MapTier.unit;
    for (var kind = 0; kind < 7; kind++) {
      final paint = Paint()..color = p.fills![kind];
      for (var j = j0; j <= j1; j++) {
        for (var i = i0; i <= i1; i++) {
          final path = tier.cell(((i % n) + n) % n, j, kind);
          if (path == null) continue;
          canvas.save();
          canvas.translate(size.width / 2 + (i / n - cam.mid.dx) * w,
              size.height / 2 + (j / n - cam.mid.dy) * w);
          canvas.scale(s);
          canvas.drawPath(path, paint);
          canvas.restore();
        }
      }
    }
  }

  /// Small hills, peaks, dunes and trees where they really are.
  void _scenery(Canvas canvas, Size size, double z) {
    final area = (Offset.zero & size).inflate(16);
    final most = z - 3.1, s = (14 + (z - 3) * 2.4).clamp(13.0, 26.0) * (ratio > 1.2 ? 1.1 : 1);
    if (most < 0) return;
    final list = <(int, Offset, double)>[];
    for (final q in world.scenery) {
      if (q.rank > most) continue;
      final c = cam.toScreen(q.pos);
      if (area.contains(c)) list.add((q.icon, c, s));
    }
    world.draw(canvas, list);
  }

  void _night(Canvas canvas, Size size) {
    final sun = sunAt(DateTime.now());
    if (cam.round case final r?) {
      final dark = p.brightness == Brightness.dark, c = dark ? const Color(0xFF000814) : const Color(0xFF142A55), deep = dark ? .3 : .2;
      final v = r.mesh.shaded((q) {
        // From the last light to full night, as far as twilight reaches.
        final h = 90 - distanceKm(unproject(q), sun) / 111.195;
        return c.withValues(alpha: deep * (-h / 12).clamp(0.0, 1.0));
      });
      canvas.drawVertices(v, BlendMode.dst, Paint());
      v.dispose();
      return;
    }
    final dec = (sun.lat.abs() < .1 ? .1 : sun.lat) * math.pi / 180;
    final path = Path();
    final edge = dec > 0 ? size.height + 80 : -80.0;
    path.moveTo(-60, edge);
    for (var x = -60.0; x <= size.width + 60; x += 10) {
      final lon = (cam.mid.dx + (x - size.width / 2) / cam.world) * 360 - 180;
      final h = (lon - sun.lon) * math.pi / 180;
      final lat = math.atan(-math.cos(h) * math.cos(dec) / math.sin(dec)) * 180 / math.pi;
      final y = size.height / 2 + (project(lat, 0).dy - cam.mid.dy) * cam.world;
      path.lineTo(x, y.clamp(-80, size.height + 80));
    }
    path
      ..lineTo(size.width + 60, edge)
      ..close();
    canvas.drawPath(
        path,
        Paint()
          ..color = p.brightness == Brightness.dark
              ? const Color(0x59000814)
              : const Color(0x24142A55)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 12));
  }

  /// Terminals, taxiways and gates, from OpenStreetMap.
  bool _ground(Canvas canvas, Airport a, double z) {
    final m = world.airMap(a.icao, () => mapRedraw.value++);
    if (m == null) return false;
    final perPx = 40075000 * math.cos(a.lat * math.pi / 180) / cam.world;
    final o = cam.toScreen(m.origin), k = cam.world / AirMap.unit;
    canvas.save();
    canvas.translate(o.dx, o.dy);
    canvas.scale(k);
    canvas.drawPath(m.apron, Paint()..color = p.edge.withValues(alpha: .28));
    canvas.drawPath(
        m.taxi,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round
          ..color = p.edge.withValues(alpha: .5)
          ..strokeWidth = math.max(1.2, 20 / perPx) / k);
    canvas.drawPath(m.terminal, Paint()..color = p.accent.withValues(alpha: .38));
    canvas.drawPath(
        m.terminal,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = p.accent
          ..strokeWidth = 1.2 / k);
    canvas.restore();
    return true;
  }

  void _groundNames(Canvas canvas, Airport a, double z, bool Function(Rect) free) {
    final m = world.airMap(a.icao, () {});
    if (m == null || z < 12.6) return;
    final area = Offset.zero & cam.size;
    final big = TextStyle(fontFamily: wordFont, fontSize: 13, color: p.ink,
        fontVariations: const [FontVariation('wght', 700)]);
    final small = TextStyle(fontFamily: 'B612', fontSize: 11, color: p.ink);
    void put(String s, Offset at, TextStyle st, {bool dot = false}) {
      final c = cam.toScreen(at);
      if (!area.contains(c)) return;
      final t = _label(s, st, ratio);
      final o = dot ? c + Offset(5, -t.height / 2) : c - Offset(t.width / 2, t.height / 2);
      if (!free((o & t.size).inflate(1))) return;
      if (dot) canvas.drawCircle(c, 2.4, Paint()..color = p.accent);
      t.paint(canvas, o);
    }

    for (final (s, at) in m.terminals) {
      put(s, at, big);
    }
    // What somebody asked for comes before the gates.
    if (groundOnly.value.isNotEmpty) _signs(canvas, m, z, area, free, small);
    if (z >= 14.6) {
      for (final (s, at) in m.gates) {
        put(s, at, small, dot: true);
      }
    }
    if (groundOnly.value.isEmpty && z >= 14) _signs(canvas, m, z, area, free, small);
    if (z >= 14) {
      for (final (s, at) in m.taxiways) {
        put(s, at, small.copyWith(color: p.muted));
      }
    }
  }

  /// Coloured signs for toilets, exits and all that is inside an airport.
  void _signs(Canvas canvas, AirMap m, double z, Rect area, bool Function(Rect) free, TextStyle small) {
    final asked = groundOnly.value.isNotEmpty;
    final d = z < 15.4 ? (asked ? 20.0 : 17.0) : z < 16.4 ? 20.0 : 24.0;
    for (final e in groundKinds.entries) {
      if (!showsKind(e.key, z)) continue;
      final fill = Paint()..color = groundColours[e.key]!, rim = Paint()..color = Colors.white;
      for (final q in m.places) {
        if (q.kind != e.key) continue;
        final c = cam.toScreen(q.pos);
        if (!area.contains(c) || !free(Rect.fromCircle(center: c, radius: d / 2))) continue;
        if (squareSigns.contains(e.key)) {
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCircle(center: c, radius: d / 2 + 1.2), const Radius.circular(6)), rim);
          canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCircle(center: c, radius: d / 2), const Radius.circular(5)), fill);
        } else {
          canvas.drawCircle(c, d / 2 + 1.2, rim);
          canvas.drawCircle(c, d / 2, fill);
        }
        final g = _glyph(e.value.$2, d * .7, Colors.white);
        g.paint(canvas, c - Offset(g.width / 2, g.height / 2));
        if (z < 16.6 || q.name.isEmpty) continue;
        final t = _label(q.name, small.copyWith(fontFamily: wordFont, fontSize: 12), ratio);
        final o = c + Offset(-t.width / 2, d / 2 + 2);
        if (free(o & t.size)) t.paint(canvas, o);
      }
    }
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
    final icons = <(int, Offset, double)>[];
    cam.spots = [];
    // The capitals keep their place, whatever stands beside them.
    final held = <Airport>{}, named = <Place>{};
    bool name(Place q, Offset c, double y) {
      final t = _label(q.name, _capitalStyle, ratio), r = Rect.fromLTWH(c.dx - t.width / 2, c.dy + y, t.width, t.height);
      if (taken.any(r.overlaps)) return false;
      taken.add(r);
      return named.add(q);
    }

    if (!plain && z >= 4.4) {
      final holy = offline.places.where((q) => q.name == 'Jerusalem').firstOrNull;
      if (holy != null && z >= 5.4) {
        final c = cam.toScreen(holy.pos);
        if (area.contains(c)) {
          taken.add(Rect.fromCircle(center: c, radius: 8));
          name(holy, c, 9);
        }
      }
      for (final a in _capitals.keys) {
        if (!showsAirport(a, z)) continue;
        final c = cam.toScreen(a.pos);
        if (area.contains(c)) {
          held.add(a);
          taken.add(Rect.fromLTWH(c.dx - 9, c.dy - 9, 50, 18));
          if (z >= 5 && (cam.toScreen(capitalOf(a)!.pos) - c).distance < 24) name(capitalOf(a)!, c, 11);
        }
      }
    }
    // Every capital in sight has its star, at any zoom. Its place is taken
    // before landmarks and animals; the name waits for room.
    if (!plain) {
      for (final q in _allCapitals) {
        final c = cam.toScreen(q.pos);
        if (!area.contains(c) || held.any((a) => capitalOf(a) == q && (cam.toScreen(a.pos) - c).distance < 24)) continue;
        taken.add(Rect.fromCircle(center: c, radius: _starSize(z)));
        if (z >= 3.4 && q.rank <= (z < 4 ? 2 : 4) && !named.contains(q)) name(q, c, _starSize(z) + 1);
      }
    }
    if (!plain) _metro(canvas, area, z);
    if (!plain) _lakeNames(canvas, size, z, free);
    if (!plain) _landmarks(canvas, area, z, free, icons);
    if (!plain) _churches(canvas, area, z, free);
    if (!plain) _riverNames(canvas, size, z, free);
    final code = TextStyle(fontFamily: 'B612', fontSize: z >= 9 ? 13 : 11, color: p.muted);
    var osm = false;
    if (z >= 11) {
      for (final a in offline.airports) {
        if (a.size < 2 || !world.mapped.contains(a.icao)) continue;
        if (!area.inflate(cam.world * 1.5e-4).contains(cam.toScreen(a.pos))) continue;
        osm = _ground(canvas, a, z) || osm;
        _runways(canvas, a, z);
        _groundNames(canvas, a, z, free);
      }
    }
    final starred = <Place>{};
    if (z >= 3) {
      final byHub = z < 5
          ? [for (final h in world.hubs) if (offline.airport(h) case final a?) a]
          : [...offline.airports.where(isHub), ...offline.airports.where((a) => !isHub(a))];
      for (final a in byHub) {
        if (!showsAirport(a, z)) continue;
        final c = cam.toScreen(a.pos);
        if (!area.contains(c)) continue;
        if (z >= 10.5 && !world.mapped.contains(a.icao)) _runways(canvas, a, z);
        final hub = isHub(a);
        final wx = !plain && store.layers.contains('weather') ? live.knownWeather(a) : null;
        final said = nameOnMap(a, z), plainCode = said == a.code;
        final style = plainCode ? code : TextStyle(fontFamily: wordFont, fontSize: 12.5, color: p.muted, fontVariations: const [FontVariation('wght', 650)]);
        final t = _label(
            wx?.tempC == null
                ? said
                : '$said  ${tempText(wx!.tempC!)}',
            hub ? style.copyWith(color: p.ink, fontWeight: FontWeight.w700) : style,
            ratio);
        // Close to its capital an airport carries the star, not a circle.
        final cap = plain ? null : capitalOf(a);
        final star = cap != null && (cam.toScreen(cap.pos) - c).distance < 24;
        if (held.contains(a) || free(Rect.fromLTWH(c.dx - 4, c.dy - 8, t.width + 14, 18))) {
          if (star) {
            starred.add(cap);
            _star(canvas, c, hub ? 9 : 8);
            final n = _label(cap.name, _capitalStyle, ratio), o = c + Offset(-n.width / 2, 11);
            if (named.contains(cap) || free(o & n.size)) n.paint(canvas, o);
          } else {
            canvas.drawCircle(c, hub ? 4 : 2.6, dot);
          }
          if (hub && !star) {
            canvas.drawCircle(
                c,
                6.6,
                Paint()
                  ..color = p.accent.withValues(alpha: .7)
                  ..style = PaintingStyle.stroke
                  ..strokeWidth = 1.6);
          }
          t.paint(canvas, c + Offset(hub ? 10 : 7, -t.height / 2));
          if (wx != null) {
            icons.add((world.icon(wx.icon), c + const Offset(0, -17), 24));
            taken.add(Rect.fromCenter(center: c + const Offset(0, -17), width: 24, height: 24));
          }
        }
      }
    }
    final most = z < 3 ? 0 : z < 4 ? 1 : z < 5 ? 2 : z < 6 ? 4 : z < 7 ? 6 : 10;
    final city = TextStyle(
        fontFamily: wordFont,
        fontSize: 12.5,
        color: p.muted.withValues(alpha: .8),
        fontVariations: const [FontVariation('wght', 500)]);
    // Capitals first, with a star and a bold name; then the other cities,
    // with a small circle.
    for (final capitals in const [true, false]) {
      if (plain && capitals) continue;
      for (final q in offline.places) {
        if (!capitals && q.rank > most) break;
        if ((q.capital && !plain) != capitals || starred.contains(q)) continue;
        final c = cam.toScreen(q.pos);
        if (!area.contains(c)) continue;
        final t = _label(q.name, capitals ? _capitalStyle : city, ratio), y = 5.0;
        final r = Rect.fromLTRB(c.dx - t.width / 2 - 3, c.dy - 3, c.dx + t.width / 2 + 3, c.dy + y + t.height);
        if (capitals) {
          _star(canvas, c, _starSize(z));
          final o = Offset(c.dx - t.width / 2, c.dy + _starSize(z) + 1);
          if (named.contains(q) || q.rank <= most + 2 && free(o & t.size)) t.paint(canvas, o);
          continue;
        }
        if (!free(r)) continue;
        t.paint(canvas, Offset(c.dx - t.width / 2, c.dy + y));
        canvas.drawCircle(c, 2.6, Paint()..color = p.sea);
        canvas.drawCircle(c, 2.6, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.5..color = p.muted);
      }
    }
    if (!plain && store.layers.contains('wildlife') && z >= 3.3 && z < 10.5) {
      for (final s in world.wildlife) {
        final c = cam.toScreen(s.pos);
        if (area.contains(c) && free(Rect.fromCenter(center: c, width: 30, height: 30))) {
          icons.add((s.icon, c, 27));
          cam.spots.add((s, c));
        }
      }
    }
    world.draw(canvas, icons);
    if (osm) {
      final t = _label(tr('Airport map © OpenStreetMap contributors'),
          TextStyle(fontFamily: wordFont, fontSize: 11, color: p.muted), 1);
      t.paint(canvas, Offset(10, size.height - cam.coveredBelow - t.height - 6));
    }
  }

  /// Landmarks, then the names of countries, their symbols, and the large
  /// mountain ranges and deserts.
  /// Radio beacons: a ring with six corners for a VOR, a dot in a ring for an
  /// NDB, each with its letters and its frequency.
  void _radio(Canvas canvas, Rect area, double z, bool Function(Rect) free) {
    if (z < 6) return;
    final l = AirRadio.ready(() => mapRedraw.value++);
    if (l == null) return;
    const blue = Color(0xFF3F8FD2), brown = Color(0xFFB07B3A);
    for (final b in l.beacons) {
      if (b.kind == 2 && z < 7.5 || b.kind == 1 && z < 7) continue;
      final c = cam.toScreen(b.pos);
      if (!area.contains(c) || !free(Rect.fromCircle(center: c, radius: 7))) continue;
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6
        ..color = b.kind == 2 ? brown : blue;
      if (b.kind == 2) {
        canvas.drawCircle(c, 5, line);
      } else {
        canvas.drawPath(Path()..addPolygon([for (var i = 0; i < 6; i++) c + Offset.fromDirection(math.pi / 3 * i, 6.5)], true), line);
      }
      canvas.drawCircle(c, 1.7, Paint()..color = line.color);
      final t = _label(z < 7 ? b.ident : '${b.ident}\n${b.freq}', TextStyle(fontFamily: 'B612', fontSize: 10.5, color: line.color, height: 1.15), ratio);
      final o = c + Offset(9, -t.height / 2);
      if (free(o & t.size)) t.paint(canvas, o);
    }
  }

  /// The train lines of a great city, when the map is close to it.
  void _metro(Canvas canvas, Rect area, double z) {
    if (z < 9.2 || !store.layers.contains('metro')) return;
    final m = MetroLayer.at(cam.centre, () => mapRedraw.value++);
    if (m == null) return;
    final w = ((z - 8) * 1.1).clamp(1.6, 5.0);
    final pts = [for (final s in m.spots) cam.toScreen(s)];
    m.segments.forEach((s, l) {
      final a = pts[s.$1], b = pts[s.$2];
      if (!area.overlaps(Rect.fromPoints(a, b).inflate(1))) return;
      final d = b - a, n = d.distance < .1 ? Offset.zero : Offset(-d.dy, d.dx) / d.distance;
      for (final (i, c) in l.indexed) {
        final o = n * ((i - (l.length - 1) / 2) * w);
        canvas.drawLine(a + o, b + o, Paint()..color = Color(c)..strokeWidth = w..strokeCap = StrokeCap.round);
      }
    });
    if (z < 11) return;
    for (final (i, c) in pts.indexed) {
      if (!area.contains(c)) continue;
      canvas.drawCircle(c, 3.6, Paint()..color = p.ink);
      canvas.drawCircle(c, 2.1, Paint()..color = p.surface);
      if (z < 12.6) continue;
      final t = _label(m.names[i], TextStyle(fontFamily: wordFont, fontSize: 11.5, color: p.ink, fontVariations: const [FontVariation('wght', 650)]), ratio);
      t.paint(canvas, c + Offset(-t.width / 2, 6));
    }
  }

  void _landmarks(Canvas canvas, Rect area, double z, bool Function(Rect) free,
      List<(int, Offset, double)> icons) {
    {
      for (final h in pilgrim.shown(store.layers, store.holy)) {
        if (!showsHoly(h, z)) continue;
        final c = cam.toScreen(h.pos) - const Offset(0, 13);
        if (!area.contains(c) || !free(Rect.fromCircle(center: c, radius: 12))) continue;
        canvas.drawCircle(c, 12.5, Paint()..color = const Color(0xFFFFFFFF));
        canvas.drawCircle(c, 11, Paint()..color = Color(h.latin ? 0xFF1F4E79 : 0xFF7A1F2B));
        paintCross(canvas, c, 16, const Color(0xFFF6D98A), latin: h.latin);
        if (z < 6.6 + h.rank * .5) continue;
        final t = _label(h.title.split(RegExp('[,،]')).first, TextStyle(fontFamily: wordFont, fontSize: 12.5, color: p.ink,
            fontVariations: const [FontVariation('wght', 700)]), ratio);
        final o = c + Offset(-t.width / 2, 14);
        if (free(o & t.size)) t.paint(canvas, o);
      }
    }
    if (store.layers.contains('landmarks')) {
      final s = (30 + (z - 3.2) * 6.5).clamp(30.0, 60.0);
      for (final q in world.landmarks) {
        if (!showsLandmark(q, z)) continue;
        // A little beside the spot, so the airport or city stays readable.
        final at = cam.toScreen(q.pos);
        if (!area.contains(at)) continue;
        // Above it, or where there is room: a wonder is never left out for a code.
        Offset? room;
        for (final o in const [Offset(0, -.8), Offset(-.9, -.1), Offset(.9, -.1), Offset(0, .85), Offset(-.75, -.75), Offset(.75, -.75)]) {
          if (!free(Rect.fromCenter(center: at + o * s, width: s, height: s))) continue;
          room = at + o * s;
          break;
        }
        if (room == null) continue;
        final c = room;
        icons.add((q.icon, c, s));
        cam.spots.add((q, c));
        // Beside the star of Jerusalem there is no room for a second name.
        if (z < 5.2 || z < 8 && q.name == 'Church of the Holy Sepulchre') continue;
        final f = Facts.now(() => mapRedraw.value++);
        final t = _label(spotName(q, f), TextStyle(fontFamily: wordFont, fontSize: 12.5, color: p.ink, fontVariations: const [FontVariation('wght', 650)]), ratio);
        final o = c + Offset(-t.width / 2, s / 2 + 1);
        if (free(o & t.size)) t.paint(canvas, o);
      }
    }
    if (store.layers.contains('radio')) _radio(canvas, area, z, free);
    if (z < 2.4 || z > 7) return;
    final land = TextStyle(fontFamily: wordFont, fontSize: z < 4 ? 12 : 14,
        letterSpacing: .6, color: p.muted,
        fontVariations: const [FontVariation('wght', 700)]);
    final most = z < 3 ? 2 : z < 4 ? 3 : z < 5 ? 4 : z < 6.6 ? 5 : 7;
    final where = <String, Offset>{};
    for (final q in world.countries) {
      if (q.rank > most) break;
      final c = cam.toScreen(q.pos);
      if (!area.contains(c)) continue;
      final t = _label(q.name, land, ratio);
      if (!free(Rect.fromCenter(center: c, width: t.width + 6, height: t.height))) continue;
      t.paint(canvas, c - Offset(t.width / 2, t.height / 2));
      where[q.name] = c + Offset(0, t.height / 2 + 14);
    }
    if (store.layers.contains('emblems')) {
      for (final q in world.emblems) {
        final c = where[q.name] ?? (z >= 5 ? cam.toScreen(q.pos) + const Offset(0, 22) : null);
        if (c == null || !area.contains(c)) continue;
        if (free(Rect.fromCenter(center: c, width: 28, height: 28))) {
          icons.add((q.icon, c, 26));
          cam.spots.add((q, c));
        }
      }
    }
    if (p.fills == null || z < 3.6) return;
    final far = TextStyle(fontFamily: wordFont, fontSize: 12, fontStyle: FontStyle.italic,
        color: p.muted, fontVariations: const [FontVariation('wght', 600)]);
    for (final q in world.regions) {
      final c = cam.toScreen(q.pos);
      if (!area.contains(c)) continue;
      final t = _label(q.name, far, ratio);
      if (free(Rect.fromCenter(center: c, width: t.width, height: t.height))) {
        t.paint(canvas, c - Offset(t.width / 2, t.height / 2));
      }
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
  bool shouldRepaint(BasePainter o) => o.p != p || o.cam != cam || o.ratio != ratio || o.extra != extra;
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
    final path = cam.trace(pts);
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
    final area = (Offset.zero & size).inflate(40), ball = cam.round;
    // On the ball north leans, and with it every plane.
    double turned(LatLon at) => ball == null ? 0 : ball.lean(project(at.lat, at.lon)) * math.pi / 180;
    if (Replay.on case final r? when !only && identical(cam, bigCamera)) {
      // Only the flight of that day; the planes of now wait.
      final h = r.now;
      _line(canvas, r.flown, Paint()
        ..color = p.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round);
      final c = cam.toScreen(project(h.at.lat, h.at.lon)), s = offline.shapeFor('', 'A3');
      canvas.drawCircle(c, 24, Paint()..color = p.accent.withValues(alpha: .22));
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate((h.track ?? 0) * math.pi / 180 + turned(h.at));
      canvas.scale(1.3);
      canvas.drawPath(s.path, Paint()
        ..color = p.sea
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2);
      canvas.drawPath(s.path, Paint()..color = p.accent);
      canvas.restore();
      return;
    }
    if (sel != null) {
      final here = sel.atTime(now);
      final solid = Paint()
        ..color = p.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round;
      final r = live.routeOf(sel), own = only ? null : Mine.of(sel);
      if (r != null) {
        // Nobody saw this part, so it is dotted. One's own way is drawn below.
        if (own == null || own.who.isNotEmpty || MyWay.count(own) == 0) {
          _line(canvas, greatCircle(r.from.at, sel.trail.isEmpty ? here : sel.trail.first), Paint()..color = p.accent.withValues(alpha: .7), dotted: true);
        }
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
    final alarm = Paint()..color = emergencyColor;
    final halo = Paint()
      ..color = p.sea
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round;
    final shown = <(Aircraft, Offset)>[], mine = <(Aircraft, Offset, Trip)>[];
    if (!only) {
      // Far off the screen is seen at a glance, before anything is worked out.
      final mid = cam.centre, tl = unproject(cam.fromScreen(Offset.zero)), br = unproject(cam.fromScreen(size.bottomRight(Offset.zero)));
      final high = (tl.lat - br.lat).abs() / 2 + 1, wide = size.width / (256 * math.pow(2, z)) * 180 + 1.5;
      for (final a in live.planes.values) {
        if (ball == null) {
          if ((a.lat - mid.lat).abs() > high + 8 || a.lat > tl.lat + 1 || a.lat < br.lat - 1) continue;
          if (wide < 170 && wrapLon(a.lon - mid.lon).abs() > wide) continue;
        }
        if (a == sel) continue;
        // One's own flight is always there, whatever is filtered.
        if (Mine.of(a) case final t?) {
          final q = a.atTime(now);
          mine.add((a, cam.toScreen(project(q.lat, q.lon)), t));
          continue;
        }
        if (!filter.shows(a)) continue;
        if (a.onGround && z < 9) continue;
        final q = a.atTime(now);
        final c = cam.toScreen(project(q.lat, q.lon));
        if (area.contains(c)) shown.add((a, c));
      }
    }
    if (shown.isNotEmpty) speed.drawn(live.lastUpdate != null);
    void plane(Aircraft a, Offset c, double scale, Paint paint) {
      final s = offline.shapeFor(a.type, a.category);
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate((a.track ?? 0) * math.pi / 180 + turned(a.at));
      canvas.scale(scale);
      if (z >= 5.5) {
        halo.strokeWidth = 1.6 / scale;
        canvas.drawPath(s.path, halo);
      }
      canvas.drawPath(s.path, paint);
      canvas.restore();
    }

    // Military aircraft also get a ring, so they stand out without colour.
    for (final (a, c) in shown) {
      if (z < 4.5 || classOf(a) != 'military') continue;
      canvas.drawCircle(
          c,
          19 * k,
          Paint()
            ..color = classColor('military')
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.6);
    }
    final sheet = k < .6 ? small : big;
    if (sheet != null) {
      sheet.draw(canvas, [
        for (final (a, c) in shown)
          Stamp(offline.shapeFor(a.type, a.category).id, c,
              (a.track ?? 0) * math.pi / 180 + turned(a.at), k, (z < 5.5 ? colorOf(a) : colorOf(a).withValues(alpha: a.sure(now))).toARGB32())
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
    void ring(Offset c) {
      // A calm wave, and a ring that stays.
      final t = now.millisecondsSinceEpoch % 2400 / 2400;
      canvas.drawCircle(c, 24, Paint()..color = p.accent.withValues(alpha: .18));
      canvas.drawCircle(c, 24, Paint()
        ..color = p.accent
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4);
      canvas.drawCircle(c, 24 + 20 * t, Paint()
        ..color = p.accent.withValues(alpha: .7 * (1 - t))
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2);
    }

    void way(Trip t, LatLon here) {
      if (t.who.isNotEmpty) return;
      final (sure, guess) = MyWay.lines(t, here: here);
      for (final l in guess) {
        _line(canvas, l, Paint()..color = p.accent.withValues(alpha: .6), dotted: true);
      }
      for (final l in sure) {
        _line(canvas, l, Paint()
          ..color = p.accent
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..strokeCap = StrokeCap.round
          ..strokeJoin = StrokeJoin.round);
      }
    }

    void badge(Offset c, String name) {
      final t = _label(name, TextStyle(fontFamily: 'B612', fontWeight: FontWeight.w700, fontSize: 13, color: p.onAccent), ratio);
      // On the other side when there is no room.
      final left = c.dx + 26 + t.width + 18 > size.width;
      // Or above it, never cut off by the edge.
      final tight = left && c.dx - 26 - t.width - 18 < 6;
      final x = tight ? math.max(6.0, math.min(c.dx - t.width / 2 - 9, size.width - t.width - 24)) : left ? c.dx - 26 - t.width - 18 : c.dx + 26;
      final r = Rect.fromLTWH(x, c.dy - (tight ? 56 : 40), t.width + 18, t.height + 8);
      canvas.drawRRect(RRect.fromRectAndRadius(r, const Radius.circular(8)), Paint()..color = p.accent);
      t.paint(canvas, r.topLeft + const Offset(9, 4));
    }

    for (final (a, c, t) in mine) {
      if (!a.onGround) way(t, a.atTime(now));
      if (Mine.goal(t) case final to? when !a.onGround) {
        _line(canvas, greatCircle(a.atTime(now), to.at), Paint()..color = p.accent.withValues(alpha: .75), dotted: true);
      }
      if (!area.contains(c)) continue;
      ring(c);
      plane(a, c, math.max(k, .9) * 1.15, a.emergency != null ? alarm : (Paint()..color = p.accent));
      badge(c, Mine.label(t, ground: a.onGround, by: a));
    }
    // A small map in a page points at the place by itself.
    if (!only && identical(cam, bigCamera)) {
      for (final (t, h) in Mine.ghosts) {
        if (!h.ground) way(t, h.at);
        final c = cam.toScreen(project(h.at.lat, h.at.lon));
        final to = Mine.goal(t);
        if (to != null && !h.ground) _line(canvas, greatCircle(h.at, to.at), Paint()..color = p.accent.withValues(alpha: .6), dotted: true);
        if (!area.contains(c)) continue;
        ring(c);
        final s = offline.shapeFor('', 'A3');
        canvas.save();
        canvas.translate(c.dx, c.dy);
        canvas.rotate((h.track ?? (to == null ? 0 : bearing(h.at, to.at))) * math.pi / 180 + turned(h.at));
        canvas.scale(math.max(k, .9) * 1.15);
        canvas.drawPath(s.path, Paint()..color = p.accent.withValues(alpha: h.ground ? 1 : .75));
        canvas.restore();
        badge(c, h.ground ? Mine.label(t, ground: true) : '${Mine.label(t)}, ${tr('estimate')}');
      }
    }
    // Where one is oneself. In the air one's own plane says it.
    if (!only && identical(cam, bigCamera) && !me.inAir) {
      if (MyFix.fresh(now) case final h?) {
        final c = cam.toScreen(project(h.at.lat, h.at.lon));
        if (area.contains(c)) {
          const blue = Color(0xFF2F80ED);
          final r = (MyFix.within ?? 0) / 1000 / earthKm / 2 / math.pi / math.cos(h.at.lat * math.pi / 180) * 256 * math.pow(2, z);
          if (r > 14) canvas.drawCircle(c, math.min(r, 400), Paint()..color = blue.withValues(alpha: .16));
          canvas.drawCircle(c, 11, Paint()..color = Colors.white);
          canvas.drawCircle(c, 8, Paint()..color = blue);
        }
      }
    }
    if (sel != null) {
      final q = sel.atTime(now), own = only ? null : Mine.of(sel);
      if (own != null) ring(cam.toScreen(project(q.lat, q.lon)));
      final c = cam.toScreen(project(q.lat, q.lon));
      plane(sel, c, math.max(k, .9) * 1.25, sel.emergency != null ? alarm : (Paint()..color = p.accent));
      final name = own != null ? Mine.label(own, by: sel) : sel.callsign.isEmpty ? sel.reg : offline.flightLabel(sel.callsign);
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
