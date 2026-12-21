import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'geo.dart';
import 'offline.dart';

class Aircraft {
  final String hex;
  String callsign = '', reg = '', type = '', category = '', squawk = '';
  double lat = 0, lon = 0;
  int? altFt;
  bool onGround = false, military = false;
  double? speedKt, track, climbFpm;
  DateTime seen = DateTime.fromMillisecondsSinceEpoch(0);
  final List<LatLon> trail = [];

  Aircraft(this.hex);

  LatLon get at => LatLon(lat, lon);

  /// Where it should be now, carried forward from its last radio message.
  LatLon atTime(DateTime now) {
    final s = now.difference(seen).inMilliseconds / 1000;
    if (onGround || speedKt == null || track == null || s <= 0) return at;
    return destination(at, track!, speedKt! * 1.852 / 3600 * math.min(s, 60));
  }

  String? get emergency => switch (squawk) {
        '7500' => 'Unlawful interference signal',
        '7600' => 'Radio failure signal',
        '7700' => 'Emergency signal',
        _ => null
      };

  static double? _d(dynamic v) => v is num ? v.toDouble() : null;
  static String _s(dynamic v) => v is String ? v.trim() : '';

  /// Reads one record of the format shared by adsb.lol, airplanes.live and
  /// adsb.fi. Returns false when there is no usable position.
  bool update(Map<String, dynamic> j, DateTime now) {
    final la = _d(j['lat']), lo = _d(j['lon']);
    if (la == null || lo == null || la.abs() > 90 || lo.abs() > 180) return false;
    final age = _d(j['seen_pos']) ?? _d(j['seen']) ?? 0;
    final t = now.subtract(Duration(milliseconds: (age * 1000).round()));
    if (t.isBefore(seen)) return true;
    seen = t;
    if (trail.isEmpty || distanceKm(trail.last, LatLon(la, lo)) > 0.3) {
      trail.add(LatLon(la, lo));
      if (trail.length > 400) trail.removeAt(0);
    }
    lat = la;
    lon = lo;
    final cs = _s(j['flight']).toUpperCase();
    if (cs.isNotEmpty) callsign = cs;
    if (_s(j['r']).isNotEmpty) reg = _s(j['r']);
    if (_s(j['t']).isNotEmpty) type = _s(j['t']);
    if (_s(j['category']).isNotEmpty) category = _s(j['category']);
    squawk = _s(j['squawk']);
    military = ((j['dbFlags'] is int ? j['dbFlags'] as int : 0) & 1) == 1;
    final alt = j['alt_baro'];
    onGround = alt == 'ground';
    altFt = onGround ? 0 : (_d(alt) ?? _d(j['alt_geom']))?.round();
    speedKt = _d(j['gs']);
    track = _d(j['track']) ?? _d(j['true_heading']) ?? track;
    climbFpm = _d(j['baro_rate']) ?? _d(j['geom_rate']);
    return true;
  }
}

class FlightRoute {
  final Airport from, to;
  const FlightRoute(this.from, this.to);

  double get km => distanceKm(from.at, to.at);

  /// 0 at the departure airport, 1 at the destination.
  double progress(LatLon p) {
    final a = distanceKm(from.at, p), b = distanceKm(p, to.at);
    return a + b == 0 ? 0 : (a / (a + b)).clamp(0.0, 1.0);
  }

  /// Rough time left, allowing a few minutes for the approach.
  Duration? timeLeft(Aircraft a, LatLon p) {
    final v = a.speedKt;
    if (a.onGround || v == null || v < 60) return null;
    return Duration(minutes: (distanceKm(p, to.at) / (v * 1.852) * 60 + 6).round());
  }
}

/// Picks the leg of a (possibly multi-stop) route that fits where the
/// aircraft is. Returns null when it fits none of them, because the public
/// route list is sometimes out of date.
FlightRoute? pickLeg(List<Airport> stops, LatLon p) {
  FlightRoute? best;
  var bestExtra = double.infinity;
  for (var i = 0; i + 1 < stops.length; i++) {
    final r = FlightRoute(stops[i], stops[i + 1]);
    final extra = distanceKm(r.from.at, p) + distanceKm(p, r.to.at) - r.km;
    if (extra < bestExtra) {
      bestExtra = extra;
      best = r;
    }
  }
  return best != null && bestExtra < math.max(250, best.km * 0.25) ? best : null;
}

class _Source {
  final String name;
  final String Function(String lat, String lon, int nm) area;
  final String Function(String what, String v) find;
  DateTime restUntil = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime last = DateTime.fromMillisecondsSinceEpoch(0);
  _Source(this.name, this.area, this.find);
}

class Weather {
  final double? tempC, windKmh, gustKmh, pressure;
  final int? windDir;
  final String sky, raw, visibility;
  Weather(this.tempC, this.windDir, this.windKmh, this.gustKmh, this.pressure,
      this.sky, this.visibility, this.raw);

  static Weather? parse(String body) {
    final l = jsonDecode(body);
    if (l is! List || l.isEmpty) return null;
    final m = l.first as Map<String, dynamic>;
    double? d(String k) => m[k] is num ? (m[k] as num).toDouble() : null;
    final wx = (m['wxString'] ?? '').toString();
    final covers = [
      for (final c in (m['clouds'] is List ? m['clouds'] as List : const []))
        (c as Map)['cover'].toString()
    ];
    final cover = m['cover']?.toString();
    if (cover != null) covers.add(cover);
    final sky = wx.contains('TS')
        ? 'storm'
        : wx.contains('SN')
            ? 'snow'
            : wx.contains('RA') || wx.contains('DZ')
                ? 'rain'
                : wx.contains('FG')
                    ? 'fog'
                    : covers.contains('OVC')
                        ? 'overcast'
                        : covers.contains('BKN')
                            ? 'cloudy'
                            : covers.contains('SCT') || covers.contains('FEW')
                                ? 'some cloud'
                                : 'clear';
    final v = m['visib'];
    final miles = v is num ? v.toDouble() : double.tryParse('$v'.replaceAll('+', ''));
    final vis = miles == null
        ? ''
        : '$v'.contains('+') || miles >= 6
            ? '10 km or more'
            : '${(miles * 1.609).toStringAsFixed(1)} km';
    final kt = d('wspd'), g = d('wgst');
    return Weather(
        d('temp'), m['wdir'] is num ? (m['wdir'] as num).round() : null,
        kt == null ? null : kt * 1.852, g == null ? null : g * 1.852,
        d('altim'), sky, vis, (m['rawOb'] ?? '').toString());
  }
}

/// Fetches live positions from volunteer networks. No account, no key and no
/// identifier is sent: only the area being looked at.
class Live extends ChangeNotifier {
  final Offline offline;
  final Map<String, Aircraft> planes = {};
  final Map<String, FlightRoute?> _routes = {};
  final Map<String, DateTime> _routeAsked = {};
  final Map<String, (DateTime, Weather?)> _weather = {};
  final HttpClient _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..userAgent = 'SafeTravels/0.1 (open-source flight map; knowingjesus.today)';
  String? problem;
  String sourceName = '';
  DateTime? lastUpdate;
  bool partial = false;

  /// With [paused] nothing is fetched; used to draw screens with sample data.
  final bool paused;
  Live(this.offline, {this.paused = false});

  static const _maxNm = 250;
  final List<_Source> _sources = [
    _Source(
        'adsb.lol',
        (la, lo, r) => 'https://api.adsb.lol/v2/lat/$la/lon/$lo/dist/$r',
        (w, v) => 'https://api.adsb.lol/v2/$w/$v'),
    _Source(
        'airplanes.live',
        (la, lo, r) => 'https://api.airplanes.live/v2/point/$la/$lo/$r',
        (w, v) => 'https://api.airplanes.live/v2/$w/$v'),
    _Source(
        'adsb.fi',
        (la, lo, r) => 'https://opendata.adsb.fi/api/v3/lat/$la/lon/$lo/dist/$r',
        (w, v) => 'https://opendata.adsb.fi/api/v2/${w == 'reg' ? 'registration' : w}/$v'),
  ];

  Future<String> _get(String url, {Object? post}) async {
    final u = Uri.parse(url);
    final req = post == null ? await _http.getUrl(u) : await _http.postUrl(u);
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    if (post != null) {
      req.headers.contentType = ContentType.json;
      req.write(jsonEncode(post));
    }
    final res = await req.close().timeout(const Duration(seconds: 15));
    final body = await res
        .transform(const Utf8Decoder(allowMalformed: true))
        .join()
        .timeout(const Duration(seconds: 20));
    if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
    return body;
  }

  /// Asks the first source that is not resting. Every source is asked at
  /// most once a second, as they request.
  Future<List<Aircraft>?> _ask(String Function(_Source) url) async {
    if (paused) return null;
    for (final s in _sources) {
      if (DateTime.now().isBefore(s.restUntil)) continue;
      final slot = s.last.add(const Duration(milliseconds: 1100));
      final now = DateTime.now();
      s.last = slot.isAfter(now) ? slot : now;
      if (slot.isAfter(now)) await Future<void>.delayed(slot.difference(now));
      try {
        final list = ingest(await _get(url(s)));
        sourceName = s.name;
        problem = null;
        lastUpdate = DateTime.now();
        return list;
      } catch (_) {
        s.restUntil = DateTime.now().add(const Duration(seconds: 45));
      }
    }
    problem = 'No live data right now. Trying again.';
    return null;
  }

  @visibleForTesting
  List<Aircraft> ingest(String body) {
    final j = jsonDecode(body) as Map<String, dynamic>;
    final now = DateTime.now();
    final out = <Aircraft>[];
    for (final r in (j['ac'] ?? j['aircraft'] ?? const []) as List) {
      final m = r as Map<String, dynamic>;
      final hex = (m['hex'] ?? '').toString();
      if (hex.isEmpty) continue;
      final a = planes[hex] ?? Aircraft(hex);
      if (a.update(m, now)) {
        planes[hex] = a;
        out.add(a);
      }
    }
    return out;
  }

  /// Circles that cover the screen, nearest the middle first.
  static List<(LatLon, int)> circles(LatLon mid, double halfWkm, double halfHkm) {
    final whole = math.sqrt(halfWkm * halfWkm + halfHkm * halfHkm) / 1.852;
    if (whole <= _maxNm) return [(mid, math.max(15, whole.ceil()))];
    const r = _maxNm * 1.852, stepX = r * 1.7, stepY = r * 1.45;
    final nx = (halfWkm / stepX).ceil().clamp(0, 6);
    final ny = (halfHkm / stepY).ceil().clamp(0, 6);
    final all = <(double, LatLon)>[];
    for (var y = -ny; y <= ny; y++) {
      final lat = mid.lat + y * stepY / 111.2;
      if (lat.abs() > 80) continue;
      final perDeg = 111.2 * math.max(.15, math.cos(lat * math.pi / 180));
      for (var x = -nx; x <= nx; x++) {
        final dx = (x + (y.isOdd ? .5 : 0)) * stepX;
        all.add((dx * dx + y * y * stepY * stepY,
            LatLon(lat, wrapLon(mid.lon + dx / perDeg))));
      }
    }
    all.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final c in all) (c.$2, _maxNm)];
  }

  static const maxCircles = 9;

  Future<void> refresh(LatLon mid, double halfWkm, double halfHkm,
      bool Function() stillWanted) async {
    final all = circles(mid, halfWkm, halfHkm);
    partial = all.length > maxCircles;
    for (final (c, r) in all.take(maxCircles)) {
      if (!stillWanted()) return;
      final got = await _ask((s) =>
          s.area(c.lat.toStringAsFixed(3), c.lon.toStringAsFixed(3), r));
      notifyListeners();
      if (got == null) return;
    }
    final old = DateTime.now().subtract(const Duration(seconds: 150));
    planes.removeWhere((_, a) => a.seen.isBefore(old));
    notifyListeners();
  }

  Future<List<Aircraft>> around(LatLon p, int nm) async =>
      await _ask((s) => s.area(
          p.lat.toStringAsFixed(3), p.lon.toStringAsFixed(3), math.min(nm, _maxNm))) ??
      const [];

  Future<Aircraft?> byCallsign(String cs) async => _first('callsign', cs);
  Future<Aircraft?> byReg(String reg) async => _first('reg', reg);
  Future<Aircraft?> byHex(String hex) async => _first('hex', hex);

  Future<Aircraft?> _first(String what, String v) async {
    final clean = v.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9-]'), '');
    if (clean.isEmpty) return null;
    final l = await _ask((s) => s.find(what, clean));
    notifyListeners();
    return l == null || l.isEmpty ? null : l.first;
  }

  FlightRoute? routeOf(Aircraft a) => _routes[a.callsign];
  bool routeKnown(Aircraft a) => _routes.containsKey(a.callsign);

  /// Looks up likely routes, up to 100 flights at a time.
  Future<void> loadRoutes(Iterable<Aircraft> list) async {
    if (paused) return;
    final now = DateTime.now();
    final want = <String, Aircraft>{};
    for (final a in list) {
      if (offline.airlineOf(a.callsign) == null) continue;
      final asked = _routeAsked[a.callsign];
      if (asked != null && now.difference(asked).inMinutes < 20) continue;
      want[a.callsign] = a;
    }
    final all = want.values.toList();
    for (var i = 0; i < all.length; i += 100) {
      final part = all.skip(i).take(100).toList();
      for (final a in part) {
        _routeAsked[a.callsign] = now;
      }
      try {
        final body = await _get('https://api.adsb.lol/api/0/routeset', post: {
          'planes': [
            for (final a in part)
              {'callsign': a.callsign, 'lat': a.lat, 'lng': a.lon}
          ]
        });
        takeRoutes(body, {for (final a in part) a.callsign: a});
      } catch (_) {
        for (final a in part) {
          _routeAsked.remove(a.callsign);
        }
        break;
      }
      notifyListeners();
    }
  }

  @visibleForTesting
  void takeRoutes(String body, Map<String, Aircraft> asked) {
    for (final r in jsonDecode(body) as List) {
      final cs = (r['callsign'] ?? '').toString();
      final a = asked[cs];
      if (a == null) continue;
      final stops = <Airport>[];
      for (final p in (r['_airports'] ?? const []) as List) {
        final known = offline.airport((p['icao'] ?? '').toString());
        if (known != null) stops.add(known);
      }
      _routes[cs] = pickLeg(stops, a.at);
    }
  }

  Future<Weather?> weather(Airport a) async {
    if (paused) {
      return Weather(13, 10, 26, null, 1021, 'clear', '10 km or more', 'Sample report');
    }
    final c = _weather[a.icao];
    if (c != null && DateTime.now().difference(c.$1).inMinutes < 10) return c.$2;
    try {
      final body = await _get(
          'https://aviationweather.gov/api/data/metar?ids=${a.icao}&format=json');
      final w = body.trim().isEmpty ? null : Weather.parse(body);
      _weather[a.icao] = (DateTime.now(), w);
      return w;
    } catch (_) {
      return c?.$2;
    }
  }

  @override
  void dispose() {
    _http.close(force: true);
    super.dispose();
  }
}
