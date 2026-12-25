// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import 'app.dart';
import 'geo.dart';
import 'version.dart';

/// Pieces of OpenStreetMap's street map, asked for only on one page and only
/// after the person allowed it. They are kept for a week, locked with the
/// app's own key, as the people who give the map away for free ask for.
class Streets {
  static const site = 'tile.openstreetmap.org';

  /// Closer pieces are never asked for: one is about a kilometre wide.
  static const closest = 15;

  static final Map<String, (int, Uint8List)> _kept = {};
  static final Map<String, ui.Image> _drawn = {};
  static final Set<String> _coming = {};

  /// What did not come is asked for again only after a while.
  static final Map<String, DateTime> _missing = {};
  static final List<(int, int, int)> _wanted = [];
  static final changed = ValueNotifier(0);
  static int _busy = 0, failed = 0;
  static bool _read = false, _new = false;
  static HttpClient? _http;

  /// For the test pictures, which have no internet.
  @visibleForTesting
  static ui.Image? Function(int z, int x, int y)? pretend;

  static Uri address(int z, int x, int y) => Uri.https(site, '/$z/$x/$y.png');
  static int get _day => DateTime.now().millisecondsSinceEpoch ~/ 86400000;

  static Future<void> open() async {
    failed = 0;
    _missing.clear();
    if (_read) return;
    _read = true;
    try {
      final j = jsonDecode(await store.aside('streets') ?? '{}') as Map;
      for (final MapEntry(key: k, value: v) in j.entries) {
        final l = v as List;
        if (_day - (l[0] as int) < 7) _kept['$k'] = (l[0] as int, base64Decode(l[1] as String));
      }
    } catch (_) {
      // Then they come anew.
    }
  }

  static void close() {
    _wanted.clear();
    _http?.close(force: true);
    _http = null;
    for (final i in _drawn.values) {
      i.dispose();
    }
    _drawn.clear();
    if (!_new) return;
    _new = false;
    while (_kept.length > 60) {
      _kept.remove(_kept.keys.first);
    }
    unawaited(store.setAside('streets', jsonEncode({for (final e in _kept.entries) e.key: [e.value.$1, base64Encode(e.value.$2)]})));
  }

  static ui.Image? piece(int z, int x, int y, {bool fetch = true}) {
    if (pretend != null) return pretend!(z, x, y);
    final k = '$z/$x/$y';
    if (_drawn[k] case final i?) return i;
    if (!fetch || live.paused || _coming.contains(k)) return null;
    if (_missing[k] case final t? when DateTime.now().difference(t).inSeconds < 20) return null;
    _coming.add(k);
    if (_kept[k] case (_, final b)?) {
      unawaited(_draw(k, b));
    } else {
      _wanted.add((z, x, y));
      _go();
    }
    return null;
  }

  static Future<void> _draw(String k, Uint8List b) async {
    try {
      final c = await ui.instantiateImageCodec(b);
      _drawn[k] = (await c.getNextFrame()).image;
      c.dispose();
      changed.value++;
    } catch (_) {
      _kept.remove(k);
    }
    _coming.remove(k);
  }

  /// Two at a time, the latest wish first.
  static void _go() {
    while (_busy < 2 && _wanted.isNotEmpty) {
      final (z, x, y) = _wanted.removeLast();
      _busy++;
      unawaited(_load(z, x, y).whenComplete(() {
        _busy--;
        _go();
      }));
    }
    while (_wanted.length > 24) {
      final (z, x, y) = _wanted.removeAt(0);
      _coming.remove('$z/$x/$y');
    }
  }

  static Future<void> _load(int z, int x, int y) async {
    final k = '$z/$x/$y';
    try {
      final http = _http ??= HttpClient()
        ..connectionTimeout = const Duration(seconds: 10)
        ..userAgent = appAgent;
      final req = await http.getUrl(address(z, x, y));
      req.followRedirects = false;
      final res = await req.close().timeout(const Duration(seconds: 15));
      final b = await consolidateHttpClientResponseBytes(res).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200 || b.length > 400000) throw HttpException('${res.statusCode}');
      _kept[k] = (_day, b);
      _new = true;
      failed = 0;
      if (_http != null) await _draw(k, b);
    } catch (_) {
      _missing[k] = DateTime.now();
      failed++;
      changed.value++;
    }
    _coming.remove(k);
  }
}

/// A street map that is moved under a pin.
class StreetMap extends StatefulWidget {
  final LatLon start;
  final double zoom;

  /// The place under the pin, while it moves and when it rests.
  final void Function(LatLon at, bool resting) onMove;

  /// The middle of the area that will be sent instead of the exact place.
  final LatLon Function(LatLon) blur;
  const StreetMap({super.key, required this.start, required this.onMove, required this.blur, this.zoom = 12.5});
  @override
  State<StreetMap> createState() => StreetMapState();
}

class StreetMapState extends State<StreetMap> {
  static const _near = 16.5, _far = 9.0;
  late Offset at = project(widget.start.lat, widget.start.lon);
  late double zoom = widget.zoom;
  double _zoom0 = 0;
  Offset _last = Offset.zero;
  Size size = Size.zero;

  double get world => 256 * math.pow(2, zoom).toDouble();
  LatLon get place => unproject(at);

  void _set(Offset p, double z, {bool resting = false}) {
    setState(() {
      zoom = z.clamp(_far, _near);
      at = Offset(p.dx % 1, p.dy.clamp(.02, .98));
    });
    widget.onMove(place, resting);
  }

  void moveTo(LatLon l) => _set(project(l.lat, l.lon), math.max(zoom, 13.5), resting: true);

  /// Closer or farther, while the place under [f] stays where it is.
  void _zoomAt(double z, Offset f, {bool resting = false}) {
    final o = f - size.center(Offset.zero), before = world;
    z = z.clamp(_far, _near);
    final after = 256 * math.pow(2, z);
    _set(at + o / before - o / after.toDouble(), z, resting: resting);
  }

  void step(double by) => _zoomAt(zoom + by, size.center(Offset.zero), resting: true);

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, b) {
        size = b.biggest;
        return Listener(
            onPointerSignal: (e) {
              if (e is PointerScrollEvent) _zoomAt(zoom + (e.scrollDelta.dy < 0 ? .4 : -.4), e.localPosition, resting: true);
            },
            child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                // A tap brings that place under the pin.
                onTapUp: (d) => _set(at + (d.localPosition - size.center(Offset.zero)) / world, zoom, resting: true),
                onDoubleTapDown: (d) => _last = d.localPosition,
                onDoubleTap: () => _zoomAt(zoom + 1, _last, resting: true),
                onScaleStart: (d) {
                  _zoom0 = zoom;
                  _last = d.localFocalPoint;
                },
                onScaleUpdate: (d) {
                  final p = d.localFocalPoint;
                  _set(at - (p - _last) / world, zoom);
                  _last = p;
                  if (d.pointerCount > 1) _zoomAt(_zoom0 + math.log(d.scale) / math.ln2, p);
                },
                onScaleEnd: (_) => widget.onMove(place, true),
                child: ClipRect(
                    child: CustomPaint(
                        size: Size.infinite,
                        painter: _StreetPainter(at, zoom, widget.blur(place), MediaQuery.devicePixelRatioOf(context))))));
      });
}

class _StreetPainter extends CustomPainter {
  final Offset at;
  final double zoom, dpr;
  final LatLon area;
  _StreetPainter(this.at, this.zoom, this.area, this.dpr) : super(repaint: Streets.changed);

  @override
  void paint(Canvas c, Size z) {
    c.drawRect(Offset.zero & z, Paint()..color = const Color(0xFFE9E6DF));
    final world = 256 * math.pow(2, zoom).toDouble(), mid = z.center(Offset.zero);
    // Sharp on a phone, but never closer than the app promised.
    final tz = (zoom + (dpr > 1.6 ? .7 : .2)).round().clamp(1, Streets.closest);
    final n = 1 << tz, s = world / n, o = mid - at * world;
    final p = Paint()..filterQuality = FilterQuality.medium;
    final l = <(int, int)>[
      for (var y = (-o.dy / s).floor(); y * s + o.dy < z.height; y++)
        for (var x = (-o.dx / s).floor(); x * s + o.dx < z.width; x++)
          if (y >= 0 && y < n) (x, y)
    ];
    // The middle is asked for last, because the latest wish goes first.
    double far((int, int) q) => (Offset((q.$1 + .5) * s, (q.$2 + .5) * s) + o - mid).distanceSquared;
    l.sort((a, b) => far(b).compareTo(far(a)));
    for (final (x, y) in l) {
      final r = Rect.fromLTWH(x * s + o.dx, y * s + o.dy, s + .5, s + .5);
      if (Streets.piece(tz, x % n, y) case final i?) {
        c.drawImageRect(i, Rect.fromLTWH(0, 0, i.width.toDouble(), i.height.toDouble()), r, p);
        continue;
      }
      // Until it comes, a part of a coarser piece that is here already.
      for (var up = 1; up < 5 && tz - up > 0; up++) {
        final i = Streets.piece(tz - up, (x % n) >> up, y >> up, fetch: false);
        if (i == null) continue;
        final w = i.width / (1 << up);
        c.drawImageRect(i, Rect.fromLTWH(((x % n) & ((1 << up) - 1)) * w, (y & ((1 << up) - 1)) * w, w, w), r, p);
        break;
      }
    }
    // The area that is sent.
    final m = project(area.lat, area.lon) * world + o;
    final km = world / (2 * math.pi * earthKm * math.cos(area.lat * math.pi / 180));
    c.drawCircle(m, .75 * km, Paint()..color = const Color(0x2E1565C0));
    c.drawCircle(m, .75 * km, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0xB31565C0));
    // The pin, with its foot on the place.
    final pin = Path()
      ..moveTo(mid.dx, mid.dy)
      ..cubicTo(mid.dx - 6, mid.dy - 14, mid.dx - 17, mid.dy - 20, mid.dx - 17, mid.dy - 33)
      ..arcToPoint(Offset(mid.dx + 17, mid.dy - 33), radius: const Radius.circular(17))
      ..cubicTo(mid.dx + 17, mid.dy - 20, mid.dx + 6, mid.dy - 14, mid.dx, mid.dy);
    c.drawOval(Rect.fromCenter(center: mid, width: 14, height: 6), Paint()..color = const Color(0x55000000));
    c.drawPath(pin, Paint()..color = const Color(0xFF0B4F9E));
    c.drawPath(pin, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = Colors.white);
    c.drawCircle(mid - const Offset(0, 33), 6.5, Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(_StreetPainter o) => o.at != at || o.zoom != zoom || o.area != area;
}
