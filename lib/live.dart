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

  /// Reads one record of the format shared by adsb.lol and adsb.fi. Returns false when there is no usable position.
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

  /// False when the aircraft is not heading where the public list says.
  final bool sure;
  const FlightRoute(this.from, this.to, {this.sure = true});

  double get km => distanceKm(from.at, to.at);

  /// 0 at the departure airport, 1 at the destination.
  double progress(LatLon p) {
    final a = distanceKm(from.at, p), b = distanceKm(p, to.at);
    return a + b == 0 ? 0 : (a / (a + b)).clamp(0.0, 1.0);
  }

  /// Time left by phase of flight: while climbing the usual cruising speed is
  /// used, in the cruise its real speed, and the last 200 km are slower.
  Duration? timeLeft(Aircraft a, LatLon p) {
    final v = a.speedKt;
    if (!sure || a.onGround || v == null || v < 60) return null;
    final d = distanceKm(p, to.at);
    final kmh = climbing(a) ? math.max(v * 1.852, 780.0) : v * 1.852;
    return Duration(
        minutes: (math.max(0.0, d - 200) / kmh * 60 + math.min(d, 200.0) / 8 + 3).round());
  }

  static bool climbing(Aircraft a) =>
      (a.climbFpm ?? 0) > 400 && (a.altFt ?? 0) < 28000 && (a.speedKt ?? 0) > 180;

  /// Earliest and latest likely landing, to the nearest five minutes.
  (DateTime, DateTime)? landing(Aircraft a, LatLon p, DateTime now) {
    final left = timeLeft(a, p);
    if (left == null) return null;
    final give = math.max(3, (left.inMinutes * .04).round() + (climbing(a) ? 5 : 0));
    DateTime snap(int min, bool up) {
      const five = 5 * 60000;
      final t = now.add(Duration(minutes: min)).millisecondsSinceEpoch / five;
      return DateTime.fromMillisecondsSinceEpoch((up ? t.ceil() : t.floor()) * five);
    }

    return (snap(math.max(0, left.inMinutes - give), false), snap(left.inMinutes + give, true));
  }
}

/// Picks the leg of a (possibly multi-stop) route that fits where the
/// aircraft is and where it is heading, so the way home is not mistaken for
/// the way out. Returns null when no leg fits, because the public route list
/// is sometimes out of date.
FlightRoute? pickLeg(List<Airport> stops, LatLon p, [double? track]) {
  FlightRoute? best;
  var bestScore = double.infinity, bestExtra = 0.0;
  for (var i = 0; i + 1 < stops.length; i++) {
    final r = FlightRoute(stops[i], stops[i + 1]);
    final extra = distanceKm(r.from.at, p) + distanceKm(p, r.to.at) - r.km;
    final off = track == null ? 0.0 : turn(track, bearing(p, r.to.at));
    final score = extra + (off > 80 ? (off - 80) * 6 : 0);
    if (score < bestScore) {
      bestScore = score;
      bestExtra = extra;
      best = r;
    }
  }
  if (best == null || bestExtra > math.max(250, best.km * .25)) return null;
  // Turns close to an airport are normal; far from both they are telling.
  final far = distanceKm(p, best.from.at) > 150 && distanceKm(p, best.to.at) > 150;
  final off = track == null ? 0.0 : turn(track, bearing(p, best.to.at));
  return FlightRoute(best.from, best.to, sure: !(far && off > 100));
}

class _Source {
  final String name;
  final String Function(String lat, String lon, int nm) area;
  final String Function(String what, String v) find;
  DateTime restUntil = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime last = DateTime.fromMillisecondsSinceEpoch(0);
  int open = 0, misses = 0;
  _Source(this.name, this.area, this.find);
}

/// A round piece of the world that is asked for in one go.
class MapCell {
  final String key;
  final LatLon mid;
  final int nm;
  DateTime done = DateTime.fromMillisecondsSinceEpoch(0);
  bool busy = false;
  MapCell(this.key, this.mid, this.nm);
}

/// Runs on another processor core, so the map never stutters.
List<Map<String, dynamic>> _decode(String body) {
  final j = jsonDecode(body) as Map<String, dynamic>;
  return [
    for (final r in (j['ac'] ?? j['aircraft'] ?? const []) as List)
      r as Map<String, dynamic>
  ];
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
  final Map<String, (DateTime, FlightRoute?)> _routes = {};
  final Map<String, (DateTime, Weather?)> _weather = {};
  final HttpClient _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 10)
    ..userAgent = 'SafeTravels/0.2 (+https://knowingjesus.today)';
  String? problem;
  String sourceName = '';
  DateTime? lastUpdate;
  bool partial = false;

  /// With [paused] nothing is fetched; used to draw screens with sample data.
  final bool paused;
  Live(this.offline, {this.paused = false});

  /// Switches from the Privacy page.
  bool useBackup = true, useWeather = true;

  static const _maxNm = 250;
  final List<_Source> _sources = [
    _Source(
        'adsb.lol',
        (la, lo, r) => 'https://api.adsb.lol/v2/lat/$la/lon/$lo/dist/$r',
        (w, v) => 'https://api.adsb.lol/v2/$w/$v'),
    _Source(
        'adsb.fi',
        (la, lo, r) => 'https://opendata.adsb.fi/api/v3/lat/$la/lon/$lo/dist/$r',
        (w, v) => 'https://opendata.adsb.fi/api/v2/${w == 'reg' ? 'registration' : w}/$v'),
  ];

  Future<String> _get(String url) async {
    final req = await _http.getUrl(Uri.parse(url));
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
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
  Iterable<_Source> get _on => useBackup ? _sources : _sources.take(1);

  Future<List<Aircraft>?> _ask(String Function(_Source) url) async {
    if (paused) return null;
    for (final s in _on) {
      if (DateTime.now().isBefore(s.restUntil)) continue;
      final slot = s.last.add(const Duration(milliseconds: 1100));
      final now = DateTime.now();
      s.last = slot.isAfter(now) ? slot : now;
      if (slot.isAfter(now)) await Future<void>.delayed(slot.difference(now));
      try {
        final list = _take(await compute(_decode, await _get(url(s))));
        sourceName = s.name;
        problem = null;
        lastUpdate = DateTime.now();
        return list;
      } catch (_) {
        s.restUntil = DateTime.now().add(const Duration(seconds: 20));
      }
    }
    // One missed answer is not worth a message while what is shown is fresh.
    final last = lastUpdate;
    if (last == null || DateTime.now().difference(last).inSeconds > 60) {
      problem = 'No live data right now. Trying again.';
    }
    return null;
  }

  @visibleForTesting
  List<Aircraft> ingest(String body) => _take(_decode(body));

  List<Aircraft> _take(List<Map<String, dynamic>> rows) {
    final now = DateTime.now();
    final out = <Aircraft>[];
    for (final m in rows) {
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

  static const maxCells = 14;
  static const _rKm = _maxNm * 1.852, _rowDeg = _rKm * 1.35 / 111.2;

  /// The pieces that cover the screen, nearest the middle first. Wide views
  /// use fixed pieces of the world, so moving the map keeps what is already
  /// loaded and asks only for what is new.
  static List<MapCell> cover(LatLon mid, double halfWkm, double halfHkm) {
    final whole = math.sqrt(halfWkm * halfWkm + halfHkm * halfHkm) / 1.852;
    if (whole <= _maxNm * .95) {
      final nm = math.min(_maxNm, math.max(20, (whole * 1.3).ceil()));
      return [MapCell('near', mid, nm)];
    }
    final out = <(double, MapCell)>[];
    final j0 = ((mid.lat - (halfHkm + _rKm) / 111.2) / _rowDeg).floor();
    final j1 = ((mid.lat + (halfHkm + _rKm) / 111.2) / _rowDeg).ceil();
    for (var j = j0; j <= j1; j++) {
      final lat = j * _rowDeg;
      if (lat.abs() > 80) continue;
      final perDeg = 111.2 * math.cos(lat * math.pi / 180);
      final n = (360 * perDeg / (_rKm * 1.45)).ceil();
      final step = 360 / n;
      for (var i = 0; i < n; i++) {
        final lon = wrapLon(-180 + (i + (j.isOdd ? .5 : 0)) * step);
        final dx = wrapLon(lon - mid.lon).abs() * perDeg;
        final dy = (lat - mid.lat).abs() * 111.2;
        // Leaves out circles that would only touch the edge of the screen.
        if (dx > halfWkm + _rKm * .75 || dy > halfHkm + _rKm * .75) continue;
        out.add((dx * dx + dy * dy, MapCell('$j:$i', LatLon(lat, lon), _maxNm)));
      }
    }
    out.sort((a, b) => a.$1.compareTo(b.$1));
    return [for (final c in out) c.$2];
  }

  final Map<String, MapCell> _known = {};
  List<MapCell> _want = const [];
  Timer? _beat;
  DateTime _tidied = DateTime.now();
  DateTime? _since;

  /// Says what part of the world is on screen. Pieces are then fetched from
  /// both networks at once and refreshed for as long as they are in view.
  void watch(LatLon mid, double halfWkm, double halfHkm) {
    final all = cover(mid, halfWkm, halfHkm);
    partial = all.length > maxCells;
    _want = [
      for (final c in all.take(maxCells))
        if (c.key == 'near') _near(c) else _known[c.key] ??= c
    ];
    if (paused) return;
    _since ??= DateTime.now();
    _beat ??= Timer.periodic(const Duration(milliseconds: 150), (_) => _step());
    _step();
  }

  /// A small move inside a piece that was just loaded needs no new question.
  MapCell _near(MapCell c) {
    final old = _known['near'];
    if (old != null &&
        distanceKm(old.mid, c.mid) / 1.852 + c.nm / 1.3 <= old.nm &&
        c.nm > old.nm * .5) {
      return old;
    }
    return _known['near'] = c;
  }

  /// Stops asking, for when the map is not being looked at.
  void rest() {
    _beat?.cancel();
    _beat = null;
    _since = null;
  }

  MapCell? _next(DateTime now) {
    final every = Duration(seconds: 7 + _want.length * 2);
    MapCell? oldest;
    for (final c in _want) {
      if (c.busy) continue;
      // Never seen or long gone: nearest the middle first.
      if (now.difference(c.done).inSeconds > 90) return c;
      if (now.difference(c.done) > every &&
          (oldest == null || c.done.isBefore(oldest.done))) {
        oldest = c;
      }
    }
    return oldest;
  }

  void _step() {
    final now = DateTime.now();
    for (final s in _on) {
      if (now.isBefore(s.restUntil) || s.open > 2) continue;
      if (now.difference(s.last).inMilliseconds < 1100) continue;
      final c = _next(now);
      if (c == null) break;
      s.last = now;
      _fetch(s, c);
    }
    if (now.difference(_tidied).inSeconds > 10) {
      _tidied = now;
      final old = now.subtract(const Duration(seconds: 120));
      planes.removeWhere((_, a) => a.seen.isBefore(old));
      final last = lastUpdate ?? _since;
      final silent = last != null && now.difference(last).inSeconds > 45;
      problem = silent && _want.isNotEmpty
          ? 'No live data right now. Trying again.'
          : null;
      notifyListeners();
    }
  }

  Future<void> _fetch(_Source s, MapCell c) async {
    c.busy = true;
    s.open++;
    try {
      final body = await _get(
          s.area(c.mid.lat.toStringAsFixed(3), c.mid.lon.toStringAsFixed(3), c.nm));
      _take(await compute(_decode, body));
      c.done = lastUpdate = DateTime.now();
      s.misses = 0;
      sourceName = s.name;
      problem = null;
      notifyListeners();
    } catch (_) {
      // The other network takes this piece over straight away.
      s.misses = math.min(s.misses + 1, 4);
      s.restUntil = DateTime.now().add(Duration(seconds: 3 << s.misses));
    } finally {
      c.busy = false;
      s.open--;
    }
  }

  /// True while part of the view has not been loaded yet.
  bool get filling =>
      !paused && _want.any((c) => DateTime.now().difference(c.done).inSeconds > 120);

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

  /// The likely route, from the built-in list. Nothing is sent anywhere.
  /// Looked at again every few minutes, for flights with several legs.
  FlightRoute? routeOf(Aircraft a) {
    final now = DateTime.now(), c = _routes[a.callsign];
    if (c != null && now.difference(c.$1).inSeconds < 40) return c.$2;
    final stops = <Airport>[];
    for (final code in offline.routes.find(a.callsign)) {
      final p = offline.airport(code);
      if (p != null) stops.add(p);
    }
    final r = pickLeg(stops, a.at, a.onGround ? null : a.track);
    _routes[a.callsign] = (now, r);
    return r;
  }

  Future<Weather?> weather(Airport a) async {
    if (paused) {
      return Weather(13, 10, 26, null, 1021, 'clear', '10 km or more', 'Sample report');
    }
    if (!useWeather) return null;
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
    rest();
    _http.close(force: true);
    super.dispose();
  }
}
