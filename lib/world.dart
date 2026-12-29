// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'app.dart';
import 'cities.dart';
import 'feasts.dart';
import 'geo.dart';
import 'ground.dart';
import 'i18n.dart';
import 'offline.dart';
import 'pilgrim.dart';

/// A small picture on the map: a landmark, a country's symbol, an animal or a
/// piece of scenery.
class Spot {
  final int icon, rank;
  final String name;
  final Offset pos;

  /// Its place in the list of landmarks or of country symbols, for the facts.
  final int land, emblem;
  const Spot(this.icon, this.name, this.pos, this.rank, {this.land = -1, this.emblem = -1});
}

/// Flags, symbols and names that make the map friendlier. All built in.
class World {
  final ui.Image symbols, flags;
  final double _cell;
  final int _cols, _flagCols, _flagW, _flagH;
  final List<String> _names;
  final List<Spot> landmarks, emblems, wildlife, scenery, regions, countries;
  final Map<String, dynamic> _country, _airlineCountry, _flagColors;
  final Map<String, int> _flagAt;
  final Set<String> hubs;

  World._(this.symbols, this.flags, Map<String, dynamic> j)
      : _cell = (j['cell'] as num).toDouble(),
        _cols = j['cols'] as int,
        _names = [for (final n in j['names'] as List) '$n'],
        _flagCols = j['flags']['cols'] as int,
        _flagW = j['flags']['w'] as int,
        _flagH = j['flags']['h'] as int,
        _flagAt = {
          for (final (i, c) in (j['flags']['codes'] as List).indexed) '$c': i
        },
        landmarks = [
          for (final (i, l) in (j['landmarks'] as List).indexed)
            Spot(l[0], l[1], _at(l[2], l[3]), l[4], land: i)
        ],
        emblems = [
          for (final (i, l) in (j['symbols'] as List).indexed) Spot(l[0], l[1], _at(l[2], l[3]), l[4], emblem: i)
        ],
        wildlife = [
          for (final l in j['wild'] as List) Spot(l[0], '', _at(l[1], l[2]), 0)
        ],
        scenery = [
          for (final l in j['scenery'] as List) Spot(l[0], '', _at(l[1], l[2]), l[3])
        ],
        regions = [
          for (final l in j['labels'] as List) Spot(0, l[0], _at(l[1], l[2]), l[3])
        ],
        countries = [
          for (final l in j['countries'] as List) Spot(0, l[1], _at(l[2], l[3]), l[4])
        ]..sort((a, b) => a.rank.compareTo(b.rank)),
        _country = j['names2'] as Map<String, dynamic>,
        _airlineCountry = j['airlineCountry'] as Map<String, dynamic>,
        _flagColors = j['flagColors'] as Map<String, dynamic>,
        hubs = {for (final h in j['hubs'] as List) '$h'};

  static Offset _at(num x, num y) => Offset(x.toDouble(), y.toDouble());

  static Future<ui.Image> _picture(String f) async {
    final b = await rootBundle.load('assets/$f.png');
    final c = await ui.instantiateImageCodec(b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes));
    return (await c.getNextFrame()).image;
  }

  static Future<World> load() async {
    final all = await Future.wait<Object?>([
      _picture('symbols'), _picture('flags'), rootBundle.loadString('assets/world.json'), Cities.load(),
    ]);
    final w = World._(all[0] as ui.Image, all[1] as ui.Image, jsonDecode(all[2] as String));
    await w.loadIndex();
    return w;
  }

  /// Country names in the languages of the app, from the Unicode CLDR.
  Map _names2 = const {};

  /// The verses of the prayers from public-domain Bibles, for each language.
  Map prayers = const {};
  List<String>? verses(String ref) => switch (prayers[lang]?[ref]) { final List l => [for (final v in l) '$v'], _ => null };
  String country(String code) => (_names2[lang]?[code] ?? _country[code]) as String? ?? code;
  /// The same for a country that is written out in English.
  String countryNamed(String english) {
    for (final e in _country.entries) {
      if (e.value == english) return country(e.key);
    }
    return tr(english);
  }

  String countryEnglish(String code) => (_country[code] as String?) ?? code;
  String? countryOfAirline(Airline? a) => a == null ? null : _airlineCountry[a.country] as String?;
  String? countryCode(String? code) => _flagAt.containsKey(code) ? code : null;
  int icon(String name) => math.max(0, _names.indexOf(name));
  String iconName(int i) => _names[i];
  String codeOf(String english) => _country.entries.where((e) => e.value == english).firstOrNull?.key ?? '';

  Rect symbolRect(int i) =>
      Rect.fromLTWH((i % _cols) * _cell, (i ~/ _cols) * _cell, _cell, _cell);
  Rect? flagRect(String? code) {
    final i = _flagAt[code];
    return i == null
        ? null
        : Rect.fromLTWH((i % _flagCols) * _flagW + .5, (i ~/ _flagCols) * _flagH + .5,
            _flagW - 1, _flagH - 1);
  }

  /// The two main colours of a country's flag.
  (Color, Color)? flagColors(String? code) {
    final v = _flagColors[code];
    if (v is! List) return null;
    Color c(String h) => Color(0xFF000000 | int.parse(h, radix: 16));
    return (c(v[0]), c(v[1]));
  }

  /// Draws many symbols in one step.
  void draw(Canvas canvas, List<(int, Offset, double)> list, {double alpha = 1}) {
    if (list.isEmpty) return;
    canvas.drawAtlas(
        symbols,
        [
          for (final (_, c, s) in list)
            RSTransform(s / _cell, 0, c.dx - s / 2, c.dy - s / 2)
        ],
        [for (final (i, _, _) in list) symbolRect(i)],
        null,
        null,
        null,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Color.fromRGBO(0, 0, 0, alpha));
  }

  // --- Airport maps -------------------------------------------------------

  final Map<String, AirMap?> _maps = {};
  final Set<String> _asked = {};
  static const _known = 'assets/air/index.json';
  Set<String> mapped = {};

  /// The day the airport maps were last refreshed.
  DateTime? mapsFrom, routesFrom;

  Future<void> loadIndex() async {
    pilgrim = await Pilgrim.load();
    await Feast.load();
    _names2 = jsonDecode(await rootBundle.loadString('assets/countries.json')) as Map;
    prayers = jsonDecode(await rootBundle.loadString('assets/prayers.json')) as Map;
    routesFrom = DateTime.tryParse('${(jsonDecode(await rootBundle.loadString('assets/routes.json')) as Map)['date']}');
    try {
      mapped = {for (final c in jsonDecode(await rootBundle.loadString(_known)) as List) '$c'};
      mapsFrom = DateTime.tryParse(
          '${(jsonDecode(await rootBundle.loadString('assets/air/about.json')) as Map)['date']}');
    } catch (_) {
      // Without a list there are simply no airport maps.
    }
  }

  /// The ground map of an airport when it is ready; [then] is called later
  /// if it still has to be read from the app's own files.
  AirMap? airMap(String icao, VoidCallback then) {
    if (_maps[icao] case final m?) return m;
    if (!mapped.contains(icao) || !_asked.add(icao)) return null;
    readMap(icao).then((_) => then());
    return null;
  }

  Future<AirMap?> readMap(String icao) async {
    try {
      final b = await rootBundle.load('assets/air/$icao.gz');
      final t = utf8.decode(gzip.decode(b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes)));
      return _maps[icao] = AirMap(jsonDecode(t) as List);
    } catch (_) {
      return null;
    }
  }
}

late World world;

/// Terminals, aprons, taxiways, runways and gates of one airport.
class AirMap {
  /// Paths are kept close to zero, relative to [origin], so that they stay
  /// sharp at the closest zoom.
  static const unit = 1e7;
  Offset origin = Offset.zero;
  final Path apron = Path(), taxi = Path(), terminal = Path();
  final List<(String, Offset)> terminals = [], gates = [], taxiways = [];
  final List<GroundPlace> places = [];

  /// Every terminal building with its outline.
  final List<(String, List<Offset>)> buildings = [];

  static bool _inside(Offset p, List<Offset> l) {
    var inside = false;
    for (var a = 0, b = l.length - 1; a < l.length; b = a++) {
      final u = l[a], v = l[b];
      if ((u.dy > p.dy) != (v.dy > p.dy) &&
          p.dx < (v.dx - u.dx) * (p.dy - u.dy) / (v.dy - u.dy) + u.dx) {
        inside = !inside;
      }
    }
    return inside;
  }

  /// The building a place belongs to: the one around it, or else the closest.
  int buildingAt(Offset p) {
    var best = -1;
    var near = double.infinity;
    for (final (i, (_, l)) in buildings.indexed) {
      if (_inside(p, l)) return i;
      for (var a = 0, b = l.length - 1; a < l.length; b = a++) {
        final u = l[a], v = l[b];
        final e = v - u, q = p - u;
        final t = e.distanceSquared == 0
            ? 0.0
            : ((q.dx * e.dx + q.dy * e.dy) / e.distanceSquared).clamp(0.0, 1.0);
        final d = (q - e * t).distance;
        if (d < near) {
          near = d;
          best = i;
        }
      }
    }
    return best;
  }

  static Offset _middle(List<Offset> l) {
    var s = Offset.zero;
    for (final q in l) {
      s += q / l.length.toDouble();
    }
    return s;
  }

  /// The middle of the building where [p] is, or of all the gates.
  Offset middleNear(Offset? p) {
    final i = p == null ? -1 : buildingAt(p);
    return i >= 0 ? _middle(buildings[i].$2) : gates.isEmpty ? _middle(buildings.first.$2) : _middle([for (final g in gates) g.$2]);
  }

  String terminalAt(Offset p) {
    // One building can be on the map as "Terminal 2E" and "Terminal 2E - Hall K":
    // the longest name says the most.
    final i = buildingAt(p);
    var name = i < 0 ? '' : buildings[i].$1;
    if (i < 0) return name;
    final near = _inside(p, buildings[i].$2) ? p : _middle(buildings[i].$2);
    for (final (n, l) in buildings) {
      if (n.length > name.length && _inside(near, l)) name = n;
    }
    return name;
  }

  AirMap(List j) {
    final largest = <String, (double, Offset)>{};
    for (final p in j) {
      final l = [
        for (final q in p[2] as List)
          project((q[0] as num).toDouble(), (q[1] as num).toDouble())
      ];
      if (l.isEmpty) continue;
      if (origin == Offset.zero) origin = l.first;
      final kind = p[0] as String, name = p[1] as String;
      final rel = [for (final q in l) (q - origin) * unit];
      var mid = Offset.zero;
      for (final q in l) {
        mid += q / l.length.toDouble();
      }
      switch (kind) {
        case 'a':
          apron.addPolygon(rel, true);
        case 't':
          terminal.addPolygon(rel, true);
          buildings.add((name, l));
          // A terminal in several parts gets its name once, on the largest.
          var size = 0.0;
          for (var i = 0; i < rel.length; i++) {
            final u = rel[i], v = rel[(i + 1) % rel.length];
            size += u.dx * v.dy - v.dx * u.dy;
          }
          if (name.isNotEmpty && size.abs() > (largest[name]?.$1 ?? -1)) {
            largest[name] = (size.abs(), mid);
          }
        case 'x':
          taxi.addPolygon(rel, false);
          if (name.isNotEmpty) taxiways.add((name, l[l.length ~/ 2]));
        case 'g':
          gates.add((name, l.first));
        case 's':
          if (groundKinds.containsKey(name)) {
            places.add(GroundPlace(name, '${p.length > 3 ? p[3] : ''}', '${p.length > 4 ? p[4] : ''}', l.first));
          }
      }
    }
    for (final e in largest.entries) {
      terminals.add((e.key, e.value.$2));
    }
  }
}

class Flag extends StatelessWidget {
  final String? code;
  final double width;
  const Flag(this.code, {super.key, this.width = 28});

  @override
  Widget build(BuildContext context) {
    final r = world.flagRect(code);
    if (r == null) return const SizedBox.shrink();
    return Semantics(
        label: 'Flag of ${world.country(code!)}',
        child: CustomPaint(
            size: Size(width, width * .75), painter: _FlagPainter(r, pal.edge)));
  }
}

class _FlagPainter extends CustomPainter {
  final Rect from;
  final Color edge;
  _FlagPainter(this.from, this.edge);

  @override
  void paint(Canvas canvas, Size s) {
    final r = RRect.fromRectAndRadius(Offset.zero & s, Radius.circular(s.width * .1));
    canvas.save();
    canvas.clipRRect(r);
    canvas.drawImageRect(world.flags, from, Offset.zero & s,
        Paint()..filterQuality = FilterQuality.medium);
    canvas.restore();
    canvas.drawRRect(
        r,
        Paint()
          ..color = edge
          ..style = PaintingStyle.stroke
          ..strokeWidth = .8);
  }

  @override
  bool shouldRepaint(_FlagPainter o) => o.from != from || o.edge != edge;
}

/// One symbol from the picture sheet, for lists and weather.
class SymbolIcon extends StatelessWidget {
  final String name;
  final double size;
  const SymbolIcon(this.name, {super.key, this.size = 32});
  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size.square(size), painter: _SymbolPainter(world.icon(name)));
}

class _SymbolPainter extends CustomPainter {
  final int i;
  _SymbolPainter(this.i);
  @override
  void paint(Canvas canvas, Size s) =>
      world.draw(canvas, [(i, s.center(Offset.zero), s.width)]);
  @override
  bool shouldRepaint(_SymbolPainter o) => o.i != i;
}

/// Where the sun stands straight overhead at [t].
LatLon sunAt(DateTime t) {
  final u = t.toUtc();
  final d = u.difference(DateTime.utc(2000, 1, 1, 12)).inSeconds / 86400;
  const r = math.pi / 180;
  final g = (357.529 + .98560028 * d) * r;
  final l = (280.459 + .98564736 * d + 1.915 * math.sin(g) + .02 * math.sin(2 * g)) * r;
  const e = 23.439 * r;
  final ra = math.atan2(math.cos(e) * math.sin(l), math.cos(l)) / r;
  final dec = math.asin(math.sin(e) * math.sin(l)) / r;
  final gmst = (18.697374558 + 24.06570982441908 * d) % 24 * 15;
  return LatLon(dec, wrapLon(ra - gmst));
}

/// Height of the sun above the horizon, in degrees.
double sunHeight(LatLon p, DateTime t) {
  final s = sunAt(t);
  const r = math.pi / 180;
  return math.asin((math.sin(p.lat * r) * math.sin(s.lat * r) +
              math.cos(p.lat * r) * math.cos(s.lat * r) * math.cos((p.lon - s.lon) * r))
          .clamp(-1.0, 1.0)) /
      r;
}

/// Raw bytes for tests that check the pictures were read.
Future<ByteData?> pictureBytes(ui.Image i) => i.toByteData();
