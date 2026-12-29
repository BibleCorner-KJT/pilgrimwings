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

import 'net.dart';
import 'app.dart';
import 'geo.dart';
import 'i18n.dart';
import 'town.dart';
import 'version.dart';

/// Pieces of the street map of OpenStreetMap, given away for free by
/// OpenFreeMap. They are asked for only on one page and only after the person
/// allowed it, and kept for a week, locked with the app's own key. They hold
/// shapes and names, not pictures: the app draws them, in any language.
class Streets {
  static const site = 'tiles.openfreemap.org';

  /// Closer pieces are never asked for: one is about two kilometres wide.
  static const closest = 14;

  static final Map<String, (int, Uint8List)> _kept = {};
  static final Map<String, TownDrawing> _drawn = {};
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
  static Uint8List? Function(int z, int x, int y)? pretend;

  /// The map is made anew every week, under a new name each time.
  static final _form = RegExp(r'^https://tiles\.openfreemap\.org/planet/\w{8,40}/\{z\}/\{x\}/\{y\}\.pbf$');
  static String? _edition;

  @visibleForTesting
  static String? edition(String json) {
    final j = jsonDecode(json), t = j is Map && j['tiles'] is List && (j['tiles'] as List).isNotEmpty ? '${(j['tiles'] as List).first}' : '';
    return _form.hasMatch(t) ? t : null;
  }

  static Uri address(String form, int z, int x, int y) => Uri.parse(form.replaceFirst('{z}', '$z').replaceFirst('{x}', '$x').replaceFirst('{y}', '$y'));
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
        final b = base64Decode(l[1] as String);
        // Until 0.13 the pieces were pictures.
        if (_day - (l[0] as int) < 7 && b.isNotEmpty && b[0] != 0x89) _kept['$k'] = (l[0] as int, b);
      }
    } catch (_) {
      // Then they come anew.
    }
  }

  static void close() {
    _wanted.clear();
    _http?.close(force: true);
    _http = null;
    _drawn.clear();
    if (!_new) return;
    _new = false;
    var size = _kept.values.fold<int>(0, (n, e) => n + e.$2.length);
    while (size > 5000000) {
      size -= _kept.remove(_kept.keys.first)!.$2.length;
    }
    unawaited(store.setAside('streets', jsonEncode({for (final e in _kept.entries) e.key: [e.value.$1, base64Encode(e.value.$2)]})));
  }

  static TownDrawing? piece(int z, int x, int y, {bool fetch = true}) {
    final k = '$z/$x/$y';
    if (_drawn[k] case final i?) return i;
    if (pretend != null) {
      final b = pretend!(z, x, y);
      return b == null ? null : _drawn[k] = TownDrawing(readTown(b));
    }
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
      _drawn[k] = TownDrawing(await compute(readTown, b));
      while (_drawn.length > 40) {
        _drawn.remove(_drawn.keys.first);
      }
      changed.value++;
    } catch (_) {
      _kept.remove(k);
    }
    _coming.remove(k);
  }

  static Future<Uint8List> _get(Uri u, int most) async {
    Net.ask(u);
    final http = _http ??= HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..autoUncompress = false
      ..userAgent = appAgent;
    final req = await http.getUrl(u);
    req.followRedirects = false;
    final res = await req.close().timeout(const Duration(seconds: 15));
    var b = await consolidateHttpClientResponseBytes(res).timeout(const Duration(seconds: 20));
    if (res.statusCode != 200 || b.length > most) throw HttpException('${res.statusCode}');
    if (most < 1000000 && b.length > 2 && b[0] == 0x1f && b[1] == 0x8b) b = Uint8List.fromList(gzip.decode(b));
    return b;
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
      final form = _edition ??= edition(utf8.decode(await _get(Uri.https(site, '/planet'), 200000)));
      if (form == null) throw const HttpException('street map');
      final b = await _get(address(form, z, x, y), 3000000);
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
  /// Null where nothing is sent.
  final LatLon Function(LatLon)? blur;
  const StreetMap({super.key, required this.start, required this.onMove, this.blur, this.zoom = 12.5});
  @override
  State<StreetMap> createState() => StreetMapState();
}

class StreetMapState extends State<StreetMap> {
  static const _near = 16.5, _far = 9.0;
  late Offset at = project(widget.start.lat, widget.start.lon);
  late double zoom = widget.zoom;
  double _zoom0 = 0;
  Offset _last = Offset.zero;
  final sheet = StreetSheet();
  Size size = Size.zero;

  @override
  void dispose() {
    sheet.drop();
    super.dispose();
  }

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
                        painter: _StreetPainter(sheet, at, zoom, widget.blur?.call(place), MediaQuery.devicePixelRatioOf(context), store.mapNames == 'app' ? lang : store.mapNames)))));
      });
}

class _StreetPainter extends CustomPainter {
  final StreetSheet sheet;
  final Offset at;
  final double zoom, dpr;
  final LatLon? area;
  final String names;
  _StreetPainter(this.sheet, this.at, this.zoom, this.area, this.dpr, this.names) : super(repaint: Streets.changed);

  @override
  void paint(Canvas c, Size z) {
    c.drawRect(Offset.zero & z, Paint()..color = _land);
    final world = 256 * math.pow(2, zoom).toDouble(), mid = z.center(Offset.zero), o = mid - at * world;
    sheet.make(at, zoom, z, dpr, names);
    if (sheet.image case final i?) {
      final k = math.pow(2, zoom - sheet.zoom).toDouble();
      final r = Rect.fromCenter(center: mid + (sheet.at - at) * world, width: sheet.size.width * k, height: sheet.size.height * k);
      c.drawImageRect(i, Rect.fromLTWH(0, 0, i.width.toDouble(), i.height.toDouble()), r, Paint()..filterQuality = FilterQuality.medium);
    }
    // The area that is sent.
    if (area case final area?) {
      final m = project(area.lat, area.lon) * world + o;
      final km = world / (2 * math.pi * earthKm * math.cos(area.lat * math.pi / 180));
      c.drawCircle(m, .75 * km, Paint()..color = const Color(0x2E1565C0));
      c.drawCircle(m, .75 * km, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0xB31565C0));
    }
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
  bool shouldRepaint(_StreetPainter o) => o.at != at || o.zoom != zoom || o.area != area || o.names != names;
}

const _land = Color(0xFFF4F1EA);

/// The shapes of a piece, joined to one path for each colour.
class TownDrawing {
  final Map<String, Path> areas = {}, lines = {};
  final List<TownLabel> labels;
  TownDrawing(TownPiece p) : labels = p.labels {
    void join(Map<String, List<Float32List>> from, Map<String, Path> to, bool close) {
      for (final MapEntry(key: k, value: l) in from.entries) {
        final path = to[k] = Path();
        for (final s in l) {
          if (s.length < 4) continue;
          path.addPolygon([for (var i = 0; i + 1 < s.length; i += 2) Offset(s[i], s[i + 1])], close);
        }
      }
    }

    join(p.areas, areas, true);
    join(p.lines, lines, false);
  }
}

const _areas = <(String, Color, double)>[
  ('town', Color(0xFFECE8DF), 0), ('farm', Color(0xFFF0EBD3), 0), ('work', Color(0xFFE6E3DB), 0), ('rock', Color(0xFFE4E0D8), 0),
  ('sand', Color(0xFFF2E5BC), 0), ('nature', Color(0xFFDDEBCB), 0), ('grass', Color(0xFFD0E4BA), 0), ('wood', Color(0xFFBBD7A5), 0),
  ('ice', Color(0xFFFAFCFD), 0), ('learn', Color(0xFFF2EACB), 0), ('heal', Color(0xFFF8E3C0), 0), ('sport', Color(0xFFC2DFB6), 0),
  ('air', Color(0xFFDFE2E7), 0), ('water', Color(0xFFA4CFE6), 0), ('pool', Color(0xFF8FC6E4), 15), ('square', Color(0xFFFBF9F4), 14),
  ('house', Color(0xFFDDD5C7), 14.6) //
];

/// Class, colour, colour of its edge, width at zoom 13, and from which zoom.
const _roads = <(String, Color, Color?, double, double)>[
  ('stream', Color(0xFFA4CFE6), null, .8, 14), ('river', Color(0xFFA4CFE6), null, 2.2, 0),
  ('taxiway', Color(0xFFCDD1D8), null, 1.6, 13), ('runway', Color(0xFFC3C8D0), null, 5, 0),
  ('path', Color(0xFFCBB899), null, .8, 14.8), ('track', Color(0xFFCBB899), null, .9, 14.8), ('pier', Color(0xFFF4F1EA), null, 1.4, 14),
  ('ferry', Color(0xFF6FA3C4), null, .8, 0),
  ('service', Color(0xFFFFFFFF), Color(0xFFD3CDC1), 1, 14.4), ('minor', Color(0xFFFFFFFF), Color(0xFFCFC9BC), 1.9, 12.4),
  ('tertiary', Color(0xFFFFFFFF), Color(0xFFC4BDAE), 2.7, 11), ('rail', Color(0xFF9A958D), null, .9, 11), ('transit', Color(0xFF9A958D), null, .9, 12),
  ('secondary', Color(0xFFFFF0B5), Color(0xFFD2BB72), 3.2, 0), ('primary', Color(0xFFFBDA86), Color(0xFFCFA547), 3.7, 0),
  ('trunk', Color(0xFFF6BE63), Color(0xFFC98A2E), 4.1, 0), ('motorway', Color(0xFFF0A24C), Color(0xFFBE7220), 4.5, 0) //
];

/// The map drawn once a little larger than the screen, so that it can be moved
/// without being drawn again each time.
class StreetSheet {
  ui.Image? image;
  Offset at = Offset.zero;
  double zoom = -1;
  Size size = Size.zero, _of = Size.zero;
  int _state = -1;
  String _names = '';

  void drop() {
    image?.dispose();
    image = null;
  }

  void make(Offset p, double z, Size view, double dpr, String names) {
    final world = 256 * math.pow(2, z).toDouble(), off = (p - at) * world, room = Offset((size.width - view.width) / 2, (size.height - view.height) / 2);
    if (image != null && _of == view && _state == Streets.changed.value && names == _names && (z - zoom).abs() < .3 && off.dx.abs() < room.dx && off.dy.abs() < room.dy) return;
    at = p;
    zoom = z;
    _of = view;
    _names = names;
    size = Size(view.width * 1.4, view.height * 1.3);
    final k = math.min(math.min(dpr, 2.5), 3600 / size.longestSide);
    final rec = ui.PictureRecorder(), c = Canvas(rec);
    c.scale(k);
    paintTown(c, size, p, z, names, (tz, x, y, fetch) => Streets.piece(tz, x, y, fetch: fetch));
    final pic = rec.endRecording();
    drop();
    image = pic.toImageSync((size.width * k).ceil(), (size.height * k).ceil());
    pic.dispose();
    _state = Streets.changed.value;
  }
}

/// Draws the town around [at], with its names in one language.
void paintTown(Canvas c, Size z, Offset at, double zoom, String names, TownDrawing? Function(int z, int x, int y, bool fetch) piece) {
  c.drawRect(Offset.zero & z, Paint()..color = _land);
  final world = 256 * math.pow(2, zoom).toDouble(), mid = z.center(Offset.zero);
  final tz = (zoom - .6).round().clamp(1, Streets.closest), n = 1 << tz, s = world / n, o = mid - at * world;
  final want = <(int, int)>[
    for (var y = (-o.dy / s).floor(); y * s + o.dy < z.height; y++)
      for (var x = (-o.dx / s).floor(); x * s + o.dx < z.width; x++)
        if (y >= 0 && y < n) (x, y)
  ];
  // The middle is asked for last, because the latest wish goes first.
  double far((int, int) q) => (Offset((q.$1 + .5) * s, (q.$2 + .5) * s) + o - mid).distanceSquared;
  want.sort((a, b) => far(b).compareTo(far(a)));
  // Each piece with its corner, its scale, and the part of it that is used.
  final l = <(TownDrawing, Offset, double, Rect?)>[];
  for (final (x, y) in want) {
    final corner = Offset(x * s, y * s) + o;
    if (piece(tz, x % n, y, true) case final d?) {
      l.add((d, corner, s / 4096, null));
      continue;
    }
    // Until it comes, a part of a coarser piece that is here already.
    for (var up = 1; up < 5 && tz - up > 0; up++) {
      final d = piece(tz - up, (x % n) >> up, y >> up, false);
      if (d == null) continue;
      final m = (1 << up) - 1;
      l.add((d, corner - Offset((x % n & m) * s, (y & m) * s), s * (1 << up) / 4096, corner & Size(s + .5, s + .5)));
      break;
    }
  }
  void each(void Function(TownDrawing d, double k) f) {
    for (final (d, p, k, part) in l) {
      c.save();
      if (part != null) c.clipRect(part);
      c.translate(p.dx, p.dy);
      c.scale(k);
      f(d, k);
      c.restore();
    }
  }

  for (final (kind, col, from) in _areas) {
    if (zoom < from) continue;
    each((d, k) {
      if (d.areas[kind] case final p?) c.drawPath(p, Paint()..color = col);
    });
  }
  final grow = math.pow(1.45, zoom - 13).toDouble();
  Paint stroke(double w, double k, Color col) => Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = w / k
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round
    ..color = col;
  for (final edge in const [true, false]) {
    for (final (kind, col, rim, w, from) in _roads) {
      if (zoom < from || edge && rim == null) continue;
      final px = math.max(.7, w * grow);
      each((d, k) {
        if (d.lines[kind] case final p?) c.drawPath(p, edge ? stroke(px + (px > 3 ? 1.8 : 1.1), k, rim!) : stroke(px, k, col));
      });
    }
  }
  _names(c, z, zoom, names, l);
}

/// How a kind of name is written: order, size, weight, colour, from which zoom.
(int, double, int, Color, double)? _manner(String kind, int rank) => switch (kind) {
      'place city' => (0, 21, 700, const Color(0xFF26323C), 0),
      'place town' => (1, 17, 700, const Color(0xFF26323C), 0),
      'place suburb' => (2, 15.5, 700, const Color(0xFF4A5560), 12),
      'place village' => (3, 14.5, 600, const Color(0xFF26323C), 11),
      'place neighbourhood' || 'place quarter' => (6, 13.5, 600, const Color(0xFF66707A), 14.2),
      'place hamlet' => (7, 13, 600, const Color(0xFF4A5560), 13.4),
      'poi airport' => (2, 14, 700, const Color(0xFF3F4DB0), 10),
      'road motorway' || 'road trunk' => (4, 13, 600, const Color(0xFF5A3A0C), 12.6),
      'road primary' || 'road secondary' => (4, 13, 600, const Color(0xFF4B4030), 13.4),
      'road tertiary' => (5, 13, 600, const Color(0xFF45484B), 14.2),
      'road minor' || 'road path' || 'road service' => (9, 12.5, 500, const Color(0xFF45484B), 15),
      'water' => (5, 13, 600, const Color(0xFF2B6F97), 12),
      'poi hospital' => (5, 13, 600, const Color(0xFFB3382C), 14.4),
      'poi railway' => (5, 13, 600, const Color(0xFF3F4DB0), 14.4),
      'poi park' => (8, 13, 600, const Color(0xFF2F6B32), 14.2),
      'poi place_of_worship' || 'poi museum' || 'poi castle' || 'poi attraction' || 'poi town_hall' || 'poi stadium' || 'poi zoo' => (8, 12.5, 600, const Color(0xFF6B4A1B), 15),
      _ when kind.startsWith('poi') && rank < 25 => (10, 12.5, 500, const Color(0xFF5A5F63), 15.6),
      _ => null,
    };

void _names(Canvas c, Size z, double zoom, String want, List<(TownDrawing, Offset, double, Rect?)> l) {
  final all = <(int, int, TownLabel, Offset, double, (int, double, int, Color, double))>[];
  for (final (d, p, k, part) in l) {
    for (final t in d.labels) {
      final m = _manner(t.kind, t.rank);
      if (m == null || zoom < m.$5) continue;
      if (!t.line) {
        final q = p + Offset(t.at[0], t.at[1]) * k;
        // A name at the border comes with both pieces: only its own shows it.
        if (t.at[0] < 0 || t.at[1] < 0 || t.at[0] >= 4096 || t.at[1] >= 4096 || part != null && !part.contains(q)) continue;
      }
      all.add((m.$1, t.rank, t, p, k, m));
    }
  }
  all.sort((a, b) => a.$1 != b.$1 ? a.$1.compareTo(b.$1) : a.$2.compareTo(b.$2));
  final taken = <Rect>[], where = <String, List<Offset>>{}, edge = (Offset.zero & z).deflate(2);
  var drawn = 0;
  for (final (_, _, t, p, k, m) in all) {
    if (drawn > 130) break;
    final s = nameIn(t.names, want);
    if (s.isEmpty) continue;
    final place = t.kind.startsWith('place') || t.kind == 'water', dot = t.kind.startsWith('poi');
    var at = Offset.zero, turn = 0.0;
    TextPainter text(Paint? halo) => TextPainter(
        text: TextSpan(text: s, style: txt(m.$2, w: m.$3, c: halo == null ? m.$4 : null, h: 1.12).copyWith(color: halo == null ? m.$4 : null, foreground: halo)),
        textDirection: RegExp(r'[\u0590-\u08FF]').hasMatch(s) ? TextDirection.rtl : TextDirection.ltr,
        textAlign: TextAlign.center,
        maxLines: t.line ? 1 : 2,
        ellipsis: '…')
      ..layout(maxWidth: t.line ? double.infinity : place ? 170 : 120);
    if (!t.line) {
      at = p + Offset(t.at[0], t.at[1]) * k;
      if (!edge.contains(at)) continue;
    } else {
      final way = _straight(t.at, p, k, edge);
      if (way == null) continue;
      at = (way.$1 + way.$2) / 2;
      turn = (way.$2 - way.$1).direction;
      if (turn > math.pi / 2) turn -= math.pi;
      if (turn < -math.pi / 2) turn += math.pi;
      // Long names need long streets.
      if ((way.$2 - way.$1).distance < s.length * m.$2 * .42) continue;
    }
    if (where[s]?.any((q) => (q - at).distance < 280) ?? false) continue;
    final a = text(null);
    if (t.line && a.width > z.width * .8) continue;
    if (dot) at += Offset(0, a.height / 2 + 7);
    final co = math.cos(turn).abs(), si = math.sin(turn).abs();
    // A slanting name takes a row of small squares, not one large one.
    final boxes = <Rect>[
      if (si < .12 || co < .12)
        Rect.fromCenter(center: at, width: a.width * co + a.height * si, height: a.width * si + a.height * co)
      else
        for (var x = -a.width / 2 + a.height / 2; x < a.width / 2; x += a.height)
          Rect.fromCenter(center: at + Offset.fromDirection(turn, x), width: a.height * 1.15, height: a.height * 1.15)
    ].map((r) => r.inflate(3)).toList();
    if (boxes.any((r) => taken.any((q) => q.overlaps(r)))) {
      a.dispose();
      continue;
    }
    taken.addAll(boxes);
    (where[s] ??= []).add(at);
    drawn++;
    final h = text(Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.4
      ..strokeJoin = StrokeJoin.round
      ..color = const Color(0xE6FFFFFF));
    c.save();
    c.translate(at.dx, at.dy);
    c.rotate(turn);
    final q = Offset(-a.width / 2, -a.height / 2);
    if (dot) {
      c.drawCircle(Offset(0, q.dy - 6), 4.6, Paint()..color = Colors.white);
      c.drawCircle(Offset(0, q.dy - 6), 3.4, Paint()..color = m.$4);
    }
    h.paint(c, q);
    a.paint(c, q);
    c.restore();
    a.dispose();
    h.dispose();
  }
}

/// The longest nearly straight part of a street that can be seen.
(Offset, Offset)? _straight(Float32List l, Offset p, double k, Rect edge) {
  (Offset, Offset)? best;
  var most = 0.0;
  Offset at(int i) => p + Offset(l[2 * i], l[2 * i + 1]) * k;
  final n = l.length ~/ 2;
  for (var i = 0; i + 1 < n;) {
    final a = at(i);
    if (!edge.contains(a)) {
      i++;
      continue;
    }
    var j = i + 1, b = at(j);
    final d = (b - a).direction;
    while (j + 1 < n) {
      final e = at(j + 1);
      var t = (e - at(j)).direction - d;
      t = (t + math.pi) % (2 * math.pi) - math.pi;
      if (t.abs() > .3 || !edge.contains(e)) break;
      b = e;
      j++;
    }
    if (edge.contains(b) && (b - a).distance > most) {
      most = (b - a).distance;
      best = (a, b);
    }
    i = j;
  }
  return best;
}
