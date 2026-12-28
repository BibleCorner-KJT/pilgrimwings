// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:typed_data';
import 'dart:ui';

import 'package:flutter/services.dart' show rootBundle;

import 'geo.dart';
import 'route_book.dart';

class Runway {
  final String a, b, surface;
  final int lengthM, widthM;
  final LatLon? from, to;
  Runway(this.a, this.b, this.lengthM, this.widthM, this.surface, this.from, this.to);
}

/// Airports that closed, for the trips of those days. They are on tickets, not
/// on the map.
final closedAirports = [
  Airport('VDSR', 'REP', 'Siem Reap International Airport (closed in 2023)', 'Siem Reap', 'KH', 13.4107, 103.8130, 18, 2, 'Asia/Phnom_Penh', const []),
  Airport('EDDT', 'TXL', 'Berlin Tegel Airport (closed in 2020)', 'Berlin', 'DE', 52.5597, 13.2877, 37, 2, 'Europe/Berlin', const []),
  Airport('SEQU', '', 'Old Mariscal Sucre Airport (closed in 2013)', 'Quito', 'EC', -.1411, -78.4882, 2813, 2, 'America/Guayaquil', const []),
];

class Airport {
  final String icao, iata, name, city, country, tz;
  final double lat, lon;
  final int elevM, size;
  final List<Runway> runways;
  late final Offset pos = project(lat, lon);
  Airport(this.icao, this.iata, this.name, this.city, this.country, this.lat,
      this.lon, this.elevM, this.size, this.tz, this.runways);

  String get code => iata.isEmpty ? icao : iata;
  LatLon get at => LatLon(lat, lon);
  String get shortName =>
      name.replaceAll(RegExp(r'\s+(International )?Airport$'), '').trim();
  String get place => city.isEmpty ? shortName : city;

  factory Airport.fromJson(List j) => Airport(
      j[0], j[1], j[2], j[3], j[4],
      (j[5] as num).toDouble(), (j[6] as num).toDouble(), j[7], j[8], j[9],
      [
        for (final r in j[10] as List)
          Runway(
              r[0], r[1], r[2], r[3], r[4],
              r.length > 8 ? LatLon((r[5] as num).toDouble(), (r[6] as num).toDouble()) : null,
              r.length > 8 ? LatLon((r[7] as num).toDouble(), (r[8] as num).toDouble()) : null)
      ]);
}

class Airline {
  final String icao, name, country, iata;
  Airline(this.icao, this.name, this.country, this.iata);
}

class Place {
  final String name;
  final Offset pos;
  final int rank;

  /// The capital of a country.
  final bool capital;
  Place(this.name, this.pos, this.rank, {this.capital = false});
}

/// One aircraft outline, seen from above with the nose pointing up.
class PlaneShape {
  final String id;
  final double size;
  final Path path;
  PlaneShape(this.id, this.size, this.path);
}

/// One detail level of the world map, cut into a grid of cells. Outlines are
/// read from the packed file only when a cell first comes into view.
class MapTier {
  static const double unit = 1000;
  final ByteData _d;
  final int n, kinds, closed;
  final List<int> _start;
  final Map<int, Path?> _cache = {};
  MapTier._(this._d, this.n, this.kinds, this.closed, this._start);

  /// [kinds] layers per cell, of which the first [closed] are areas.
  factory MapTier(ByteData d, {int kinds = 4, int closed = 2}) {
    final n = d.getUint32(0, Endian.little);
    final start = <int>[];
    var o = 4;
    for (var i = 0; i < n * n * kinds; i++) {
      start.add(o);
      final rings = d.getUint32(o, Endian.little);
      o += 4;
      for (var r = 0; r < rings; r++) {
        o += 4 + d.getUint32(o, Endian.little) * 4;
      }
    }
    return MapTier._(d, n, kinds, closed, start);
  }

  /// The same outlines as places on the whole map, from 0 to 1.
  List<List<Offset>> rings(int i, int j, int kind) {
    var o = _start[(j * n + i) * kinds + kind];
    final out = <List<Offset>>[], count = _d.getUint32(o, Endian.little);
    o += 4;
    for (var r = 0; r < count; r++) {
      final c = _d.getUint32(o, Endian.little);
      o += 4;
      out.add([
        for (var q = 0; q < c; q++)
          Offset((i + (_d.getUint16(o + q * 4, Endian.little) - 2000) / 60000) / n, (j + (_d.getUint16(o + q * 4 + 2, Endian.little) - 2000) / 60000) / n)
      ]);
      o += c * 4;
    }
    return out;
  }

  /// kind: 0 land, 1 lakes, 2 shores, 3 borders.
  Path? cell(int i, int j, int kind) {
    final k = (j * n + i) * kinds + kind;
    if (_cache.containsKey(k)) return _cache[k];
    if (_cache.length > 900) _cache.clear();
    var o = _start[k];
    final rings = _d.getUint32(o, Endian.little);
    o += 4;
    if (rings == 0) return _cache[k] = null;
    final p = Path()..fillType = PathFillType.evenOdd;
    for (var r = 0; r < rings; r++) {
      final c = _d.getUint32(o, Endian.little);
      o += 4;
      for (var q = 0; q < c; q++) {
        final x = (_d.getUint16(o, Endian.little) - 2000) / 60000 * unit;
        final y = (_d.getUint16(o + 2, Endian.little) - 2000) / 60000 * unit;
        o += 4;
        q == 0 ? p.moveTo(x, y) : p.lineTo(x, y);
      }
      if (kind < closed) p.close();
    }
    return _cache[k] = p;
  }
}

/// Everything the app knows without a connection.
class Offline {
  final List<Airport> airports;
  final Map<String, Airline> airlines;
  final Map<String, List<dynamic>> types;
  final List<Place> places;
  final Map<String, PlaneShape> shapes;
  final Map<String, dynamic> _typeShape, _descShape, _catShape;
  /// The world map, and the same world with every country in its own colour.
  final List<MapTier> tiers, fills;
  final RouteBook routes;
  final Map<String, Airport> _byCode = {};

  Offline._(this.airports, this.airlines, this.types, this.places, this.shapes,
      this._typeShape, this._descShape, this._catShape, this.tiers, this.fills, this.routes) {
    for (final a in [...closedAirports, ...airports.reversed]) {
      _byCode[a.icao] = a;
      if (a.iata.isNotEmpty) _byCode[a.iata] = a;
    }
  }

  static Future<Offline> load() async {
    Future<dynamic> j(String f) async =>
        jsonDecode(await rootBundle.loadString('assets/$f.json'));
    final ap = await j('airports') as List;
    final al = await j('airlines') as Map<String, dynamic>;
    final ty = await j('types') as Map<String, dynamic>;
    final pl = await j('places') as List;
    final sh = await j('shapes') as Map<String, dynamic>;
    final shapes = <String, PlaneShape>{};
    (sh['shapes'] as Map<String, dynamic>).forEach((k, v) {
      final p = Path();
      for (final ring in v['p'] as List) {
        p.addPolygon([
          for (var i = 0; i < ring.length; i += 2)
            Offset((ring[i] as num).toDouble(), (ring[i + 1] as num).toDouble())
        ], true);
      }
      shapes[k] = PlaneShape(k, (v['s'] as num).toDouble(), p);
    });
    return Offline._(
        [for (final a in ap) Airport.fromJson(a as List)],
        al.map((k, v) => MapEntry(k, Airline(k, v[0], v[1], v[2]))),
        ty.map((k, v) => MapEntry(k, v as List)),
        [
          for (final p in pl)
            Place(p[0], project((p[1] as num).toDouble(), (p[2] as num).toDouble()), capital: (p as List).length > 4,
                (p[3] as num).toInt())
        ],
        shapes,
        sh['types'], sh['desc'], sh['cat'],
        [
          for (final f in ['map0', 'map1', 'map2'])
            MapTier(await rootBundle.load('assets/$f.bin'))
        ],
        [
          for (final f in ['fill0', 'fill1', 'fill2'])
            MapTier(await rootBundle.load('assets/$f.bin'), kinds: 7, closed: 7)
        ],
        RouteBook(await rootBundle.load('assets/routes.bin')));
  }

  /// The nearest larger city, or null over sea and remote land.
  String? cityNear(LatLon p) {
    String? best;
    var near = 160.0;
    for (final q in places) {
      final at = unproject(q.pos);
      if ((at.lat - p.lat).abs() > 1.6) continue;
      final d = distanceKm(at, p);
      if (d < near) {
        near = d;
        best = q.name;
      }
    }
    return best;
  }

  Airport? airport(String code) => _byCode[code.toUpperCase()];

  String typeName(String t) {
    final v = types[t];
    if (v == null) return t.isEmpty ? 'Unknown aircraft' : t;
    // "AIRBUS A-320neo" reads better as "Airbus A320neo"
    final words = (v[0] as String).split(' ');
    final maker = words.first;
    final nice = maker.length <= 3
        ? maker
        : maker[0] + maker.substring(1).toLowerCase();
    return '$nice ${words.skip(1).join(' ')}'.replaceFirst(' A-3', ' A3').trim();
  }

  /// Best outline: exact type first, then its general class, then the
  /// category the aircraft itself broadcasts.
  PlaneShape shapeFor(String type, String category) {
    PlaneShape? get(dynamic v) => v == null ? null : shapes[v[0]];
    final exact = get(_typeShape[type]);
    if (exact != null) return exact;
    final info = types[type];
    if (info != null) {
      final d = info[1] as String, w = info[2] as String;
      final s = get(_descShape['$d-$w']) ??
          get(_descShape[d]) ??
          (d.isEmpty ? null : get(_descShape[d[0]]));
      if (s != null) return s;
    }
    return get(_catShape[category]) ?? shapes['airliner']!;
  }

  static const _cargoLines = {
    'FDX', 'UPS', 'GTI', 'GEC', 'CLX', 'CKS', 'BOX', 'BCS', 'DHK', 'DHL', 'DAE', 'ABW',
    'ICV', 'CJT', 'MPH', 'TAY', 'SQC', 'NCA', 'PAC', 'SOO', 'ABX', 'ATN', 'CKK', 'CAO',
    'LCO', 'TGX', 'CSS', 'CSG', 'CYZ', 'HYT', 'ADB', 'ASL', 'ABR', 'BDA', 'DHX', 'SRR',
    'SWN', 'MNB', 'KYE', 'KMI', 'CLU', 'AZG', 'AZQ', 'ICL', 'CVK', 'GSS', 'WGN', 'NPT',
    'AJT', 'AIH', 'MTN', 'PCM', 'CFS', 'BVN', 'AMF', 'RAX', 'GLJ', 'LHC', 'CMB', 'UPJ',
  };
  final Map<String, bool> _cargo = {};
  bool isCargoLine(String line) => _cargo[line] ??= _cargoLines.contains(line) ||
      RegExp('cargo|freight|logistic', caseSensitive: false)
          .hasMatch(airlines[line]?.name ?? '');

  /// airliner, cargo, private, small, heli or military.
  String classOf(String callsign, String type, String category, bool military) {
    if (military) return 'military';
    final k = kindOf(type, category), v = types[type];
    if (k == 'heli') return 'heli';
    if (airlineOf(callsign) != null && isCargoLine(callsign.substring(0, 3))) return 'cargo';
    if (v != null && v.length > 3) return 'private';
    if (k == 'prop' && (v == null || v[2] == 'L')) return 'small';
    if (k == 'other' && !const ['A2', 'A3', 'A4', 'A5'].contains(category)) {
      return const ['B1', 'B2', 'B3', 'B4', 'A1'].contains(category) || v?[2] == 'L'
          ? 'small'
          : 'airliner';
    }
    return 'airliner';
  }

  /// jet, prop, heli or other.
  String kindOf(String type, String category) {
    final d = types[type]?[1] as String? ?? '';
    if (d.startsWith('H') || d.startsWith('G') || category == 'A7') return 'heli';
    if (d.endsWith('J')) return 'jet';
    if (d.endsWith('P') || d.endsWith('T')) return 'prop';
    if (const ['A3', 'A4', 'A5', 'A6'].contains(category)) return 'jet';
    if (category == 'A1') return 'prop';
    return 'other';
  }

  Airline? airlineOf(String callsign) =>
      RegExp(r'^[A-Z]{3}\d').hasMatch(callsign)
          ? airlines[callsign.substring(0, 3)]
          : null;

  /// AEE602 becomes "A3 602". Callsigns ending in letters are not flight
  /// numbers, so those are shown as they are.
  String flightLabel(String callsign) {
    final a = airlineOf(callsign);
    final m = RegExp(r'^[A-Z]{3}0*(\d+)$').firstMatch(callsign);
    return a == null || a.iata.isEmpty || m == null
        ? callsign
        : '${a.iata} ${m[1]}';
  }

  /// What a person types ("A3 602", "ac872", "AEE602") as callsigns to try.
  List<String> callsignsFor(String input) {
    final q = input.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final out = <String>[];
    final m = RegExp(r'^([A-Z0-9]{2})0*(\d{1,4})$').firstMatch(q);
    if (m != null) {
      for (final a in airlines.values) {
        if (a.iata == m[1]) out.add('${a.icao}${m[2]}');
      }
    }
    if (q.length >= 3) out.add(q);
    return out.take(4).toList();
  }

  List<Airport> searchAirports(String input, {int limit = 20}) {
    final q = plain(input);
    if (q.isEmpty) return const [];
    final scored = <(int, Airport)>[];
    for (final a in airports) {
      final c = plain(a.city), n = plain(a.name);
      final s = plain(a.iata) == q || plain(a.icao) == q
          ? 0
          : q.length < 2
              ? -1
              : c.startsWith(q)
                  ? 1
                  : n.startsWith(q)
                      ? 2
                      : q.length > 2 && (c.contains(q) || n.contains(q))
                          ? 3
                          : -1;
      if (s >= 0) scored.add((s * 10 - a.size, a));
    }
    scored.sort((x, y) => x.$1.compareTo(y.$1));
    return [for (final s in scored.take(limit)) s.$2];
  }

  List<Airline> searchAirlines(String input, {int limit = 12}) {
    final q = plain(input);
    if (q.length < 2) return const [];
    final hit = airlines.values
        .where((a) =>
            plain(a.icao) == q || plain(a.iata) == q || plain(a.name).contains(q))
        .toList();
    int rank(Airline a) =>
        (plain(a.icao) == q || plain(a.iata) == q ? 0 : plain(a.name).startsWith(q) ? 2 : 4) +
        (a.iata.isEmpty ? 1 : 0);
    hit.sort((a, b) => rank(a).compareTo(rank(b)));
    return hit.take(limit).toList();
  }
}

/// Lower case without accents, so "montreal" finds "Montréal".
String plain(String s) {
  const from = 'àáâãäåāăąçćčďèéêëēęěìíîïīłñńňòóôõöøōřśšşťùúûüūůýÿźžżğ';
  const to = 'aaaaaaaaacccdeeeeeeeiiiiilnnnooooooorssstuuuuuuyyzzzg';
  final b = StringBuffer();
  for (final c in s.toLowerCase().trim().split('')) {
    final i = from.indexOf(c);
    b.write(i < 0 ? c : to[i]);
  }
  return b.toString();
}
