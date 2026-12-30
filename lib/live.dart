// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';

import 'net.dart';
import 'cover.dart';
import 'geo.dart';
import 'i18n.dart';
import 'offline.dart';
import 'speed.dart';
import 'version.dart';

class Aircraft {
  final String hex;
  String callsign = '', reg = '', type = '', category = '', squawk = '';
  double lat = 0, lon = 0;
  int? altFt;

  /// The height measured by satellite, where the plane tells it.
  int? geomFt;
  bool onGround = false, military = false;
  double? speedKt, track, climbFpm;
  DateTime seen = DateTime.fromMillisecondsSinceEpoch(0);

  /// Seen by this app itself, so these are exact and not worked out.
  DateTime? leftGate, tookOff, landedAt;

  /// Airliner, cargo, private and so on; worked out when first needed.
  String? kind;
  final List<LatLon> trail = [];

  Aircraft(this.hex);

  LatLon get at => LatLon(lat, lon);

  /// Where it should be now, carried forward from its last radio message.
  LatLon _carried(DateTime now) {
    final s = now.difference(seen).inMilliseconds / 1000;
    if (onGround || speedKt == null || track == null || s <= 0) return at;
    return destination(at, track!, speedKt! * 1.852 / 3600 * math.min(s, (altFt ?? 0) > 25000 ? 300 : 90));
  }

  /// How sure its place is: full for a minute after the last signal, then
  /// fainter, because it is only carried on from there.
  double sure(DateTime now) {
    final s = now.difference(seen).inSeconds;
    return s < 60 ? 1 : s < 120 ? .7 : .42;
  }

  /// How far the new message was from where the plane was drawn. It is made
  /// up for in a moment, so that planes glide and never jump.
  double _slipLat = 0, _slipLon = 0;
  DateTime? _slipAt;
  static const _glide = 1600;

  LatLon atTime(DateTime now) {
    final p = _carried(now), from = _slipAt;
    if (from == null) return p;
    final ms = now.difference(from).inMilliseconds;
    if (ms < 0 || ms >= _glide) return p;
    final k = 1 - ms / _glide, f = k * k * (3 - 2 * k);
    return LatLon(p.lat + _slipLat * f, wrapLon(p.lon + _slipLon * f));
  }

  String? get emergency => switch (squawk) {
        '7500' => tr('Unlawful interference signal'),
        '7600' => tr('Radio failure signal'),
        '7700' => tr('Emergency signal'),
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
    final clock = DateTime.now(), drawn = trail.isEmpty ? null : atTime(clock);
    seen = t;
    if (trail.isEmpty || distanceKm(trail.last, LatLon(la, lo)) > 0.3) {
      trail.add(LatLon(la, lo));
      if (trail.length > 400) trail.removeAt(0);
    }
    final before = lat == 0 && lon == 0 ? null : onGround;
    final was = (callsign, type, category, military);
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
    geomFt = onGround ? null : _d(j['alt_geom'])?.round();
    speedKt = _d(j['gs']);
    track = _d(j['track']) ?? _d(j['true_heading']) ?? track;
    climbFpm = _d(j['baro_rate']) ?? _d(j['geom_rate']);
    _slipAt = null;
    if (drawn != null) {
      final p = _carried(clock);
      // A long gap is no slip: there the plane really was somewhere else.
      if (distanceKm(p, drawn) < 6) {
        _slipLat = drawn.lat - p.lat;
        _slipLon = wrapLon(drawn.lon - p.lon);
        _slipAt = clock;
      }
    }
    if (before == true && !onGround) tookOff = t;
    if (before == false && onGround) landedAt = t;
    if (before == true && onGround && (speedKt ?? 0) > 3 && landedAt == null) leftGate ??= t;
    if (was.$1 != callsign && was.$1.isNotEmpty) leftGate = tookOff = landedAt = null;
    if (was != (callsign, type, category, military)) kind = null;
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
    // Small planes keep their own speed; for the others see [minutesLeft].
    final d = distanceKm(p, to.at), kmh = climbing(a) ? math.max(v * 1.852, 780.0) : v * 1.852;
    if (kmh < 550) return Duration(minutes: (math.max(0.0, d - 200) / kmh * 60 + math.min(d, 200.0) / 8 + 3).round());
    return Duration(minutes: minutesLeft(d, km, kmh, usualWind(p, to.at)).round());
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

/// The network asks for a pause of [wait] seconds.
class TooMany implements Exception {
  final int wait;
  TooMany(this.wait);
}

class PlaneNetwork {
  final String name;
  final String Function(String lat, String lon, int nm) area;
  final String Function(String what, String v) find;
  DateTime restUntil = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime last = DateTime.fromMillisecondsSinceEpoch(0);
  int open = 0, misses = 0;

  /// adsb.lol allows ten questions a minute and five hundred a day for each
  /// internet address, which a whole neighbourhood of phones can share
  /// (measured in December 2026). So its answers are a purse: spent quickly
  /// on an empty map, and never on what is already there. adsb.fi asks for
  /// one question a second, all day long.
  bool get counted => name == 'adsb.lol';
  static const purse = 10.0;
  double _coins = purse;
  DateTime _filled = DateTime.now();

  /// What is left for today, as the network itself says, and until when.
  int left = 500;
  DateTime day = DateTime.fromMillisecondsSinceEpoch(0);

  static const _helps = 6.0;
  double _help = _helps;
  DateTime _helpAt = DateTime.now();

  double coins(DateTime now) {
    _coins = math.min(purse, _coins + now.difference(_filled).inMilliseconds / 6000);
    _filled = now;
    return _coins;
  }

  /// Whether a question may go out now. With [alone] there is no other
  /// network, and what is left of the day is shared out evenly.
  ///
  /// With [stuck] the other network has gone quiet and the map would stand
  /// still: then a few questions may go out at once, and after them one each
  /// minute.
  bool may(DateTime now, {required bool urgent, bool alone = false, bool stuck = false}) {
    if (now.isBefore(restUntil)) return false;
    final gap = now.difference(last).inMilliseconds;
    if (!counted) return gap >= 1100;
    // The last ones of the day are for searches and followed flights.
    final low = left <= 40 && now.isBefore(day);
    if (urgent) return !low && gap >= 120 && coins(now) >= 1;
    if (stuck && !(left <= 100 && now.isBefore(day)) && gap >= 4000 && coins(now) >= 2) {
      _help = math.min(_helps, _help + now.difference(_helpAt).inMilliseconds / 60000);
      _helpAt = now;
      if (_help >= 1) {
        _help--;
        return true;
      }
    }
    if (!alone || low) return false;
    final rest = now.isBefore(day) ? day.difference(now).inMilliseconds / math.max(1, left - 40) : 20000;
    return gap >= rest.clamp(12000, 120000) && coins(now) >= 4;
  }

  void read(HttpHeaders h) {
    final l = int.tryParse(h.value('x-ratelimit-remaining') ?? ''), r = int.tryParse(h.value('x-ratelimit-reset') ?? '');
    if (l == null || r == null) return;
    left = l;
    day = DateTime.now().add(Duration(seconds: r));
  }

  void spend(DateTime now) {
    last = now;
    if (counted) _coins = math.max(0, coins(now) - 1);
  }

  /// The moment of the last fault, and whether the pause comes from it.
  DateTime _fault = DateTime.fromMillisecondsSinceEpoch(0);
  bool _faulty = false;

  /// How long to wait for the first word of an answer: not long, because a
  /// dead line never answers, but longer where the connection is slow.
  Duration get patience => Duration(milliseconds: 4000 + 2000 * math.min(misses, 2));

  /// An answer came, so whatever was wrong is over.
  void fine() {
    misses = 0;
    if (_faulty) restUntil = DateTime.fromMillisecondsSinceEpoch(0);
    _faulty = false;
  }

  /// The app is looked at again, perhaps on another connection.
  void forgive() => fine();

  /// "Too many questions" says itself how long to wait; that is no fault of
  /// the network. After a real fault the pause grows a little. Questions that
  /// were already out when the first of them failed met the same trouble:
  /// together they count once, or one bad moment would stop the map for long.
  void failed(Object e, [DateTime? sent]) {
    final now = DateTime.now();
    if (e is TooMany) {
      if (counted) {
        _coins = 0;
        _filled = now;
      }
      _faulty = false;
      restUntil = now.add(Duration(seconds: counted ? e.wait.clamp(5, 7200) : 2));
    } else {
      if (sent != null && !sent.isAfter(_fault)) return;
      _fault = now;
      _faulty = true;
      misses = math.min(misses + 1, 4);
      final until = now.add(Duration(milliseconds: 500 << misses));
      if (until.isAfter(restUntil)) restUntil = until;
    }
  }
  PlaneNetwork(this.name, this.area, this.find);
}

/// A question that is on its way: a circle of the world.
class MapCell {
  final LatLon mid;
  final int nm;
  final Set<int> points;

  /// Who is being asked, and since when. A slow answer is not waited for:
  /// after a moment another network is asked as well.
  final Set<String> asked = {};
  DateTime askedAt = DateTime.now();
  bool done = false;
  MapCell(this.mid, this.nm, this.points);
}

/// The first answer of all, asked for while the app is still opening.
typedef Early = ({double lat, double lon, int nm, String body});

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
    return l is! List || l.isEmpty ? null : from(l.first as Map<String, dynamic>);
  }

  /// Name of the small picture that goes with it.
  String get icon => switch (sky) {
        'storm' => 'storm',
        'snow' => 'snow',
        'rain' => 'rain',
        'fog' => 'fog',
        'overcast' => 'cloud',
        'cloudy' => 'partly',
        'some cloud' => 'few',
        _ => 'sun'
      };

  static Weather from(Map<String, dynamic> m) {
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
            ? tr('10 km or more')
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
  /// One for the whole app, so that the first question of the map finds the
  /// line already open.
  static final HttpClient _http = HttpClient()
    ..connectionTimeout = const Duration(seconds: 5)
    ..idleTimeout = const Duration(seconds: 25)
    ..userAgent = appAgent;
  String? problem;
  String sourceName = '';
  DateTime? lastUpdate;
  bool partial = false;

  /// With [paused] nothing is fetched; used to draw screens with sample data.
  final bool paused;
  Live(this.offline, {this.paused = false});
  late final Cover _world = Cover([for (final a in offline.airports) if (a.size == 3) a.at]);

  /// Switches from the Privacy page.
  bool useBackup = true, useWeather = true;

  static const _maxNm = Cover.maxNm;
  final List<PlaneNetwork> _sources = [
    PlaneNetwork(
        'adsb.lol',
        (la, lo, r) => 'https://api.adsb.lol/v2/lat/$la/lon/$lo/dist/$r',
        (w, v) => 'https://api.adsb.lol/v2/$w/$v'),
    PlaneNetwork(
        'adsb.fi',
        (la, lo, r) => 'https://opendata.adsb.fi/api/v3/lat/$la/lon/$lo/dist/$r',
        (w, v) => 'https://opendata.adsb.fi/api/v2/${w == 'reg' ? 'registration' : w}/$v'),
  ];

  @visibleForTesting
  List<PlaneNetwork> get networks => _sources;

  /// Whether the network without a daily limit gives no answers just now.
  bool _quiet(DateTime now) => _on.length < 2 || _sources.last.restUntil.isAfter(now) || _sources.last.misses > 0;

  /// The sky view is open: every question goes to it, and the map waits.
  bool hold = false;

  /// Asks both networks at the same moment about the planes around a place.
  /// True as soon as the first has answered; the other adds what only it
  /// knows. False when nobody answered, null when nobody may be asked yet.
  Future<bool?> sky(LatLon p, int nm, {bool first = false}) async {
    if (paused) return null;
    final now = DateTime.now(), done = Completer<bool>();
    final l = [
      for (final s in _on)
        if (!now.isBefore(s.restUntil) &&
            now.difference(s.last).inMilliseconds >= (!s.counted ? 1100 : first ? 300 : _quiet(now) ? 3000 : 9000) &&
            (!s.counted || s.coins(now) >= 1))
          s
    ];
    if (l.isEmpty) return null;
    var open = l.length;
    for (final s in l) {
      s.spend(now);
      unawaited(() async {
        try {
          final a = await _answer(s.area(p.lat.toStringAsFixed(1), p.lon.toStringAsFixed(1), nm), s);
          _take(a.rows, a.at);
          s.fine();
          sourceName = s.name;
          problem = null;
          lastUpdate = DateTime.now();
          notifyListeners();
          if (!done.isCompleted) done.complete(true);
        } catch (e) {
          s.failed(e, now);
        }
        if (--open == 0 && !done.isCompleted) done.complete(false);
      }());
    }
    return done.future;
  }

  /// The planes of one answer, and the moment they were true: an answer that
  /// a server kept for some seconds would put every plane behind its place.
  Future<({List<Map<String, dynamic>> rows, DateTime at, int net, int read, int size})> _answer(String url, [PlaneNetwork? s]) async {
    final w = Stopwatch()..start();
    DateTime? sent, here;
    final body = await _get(url, wait: s?.patience, head: (h) {
      here = DateTime.now();
      s?.read(h);
      try {
        sent = HttpDate.parse(h.value(HttpHeaders.dateHeader) ?? '');
      } catch (_) {
        // Without a date the answer counts as fresh.
      }
    });
    final net = w.elapsedMilliseconds, rows = await compute(_decode, body);
    return (rows: rows, at: (here ?? DateTime.now()).subtract(kept(body, sent)), net: net, read: w.elapsedMilliseconds - net, size: body.length);
  }

  /// How long the server had kept its answer before it was sent.
  @visibleForTesting
  static Duration kept(String body, DateTime? sent) {
    final m = RegExp(r'"now" ?: ?(\d{10,13})(?:\.\d+)?').firstMatch(body);
    if (m == null || sent == null) return Duration.zero;
    final n = int.parse(m[1]!), ms = n > 100000000000 ? n : n * 1000;
    final d = sent.millisecondsSinceEpoch - ms;
    return Duration(milliseconds: d < 0 || d > 30000 ? 0 : d);
  }

  /// A question that is given up is really ended: a line that has died, after
  /// a change of the network for example, would otherwise be used again.
  Future<String> _get(String url, {void Function(HttpHeaders)? head, Duration? wait}) async {
    Net.ask(Uri.parse(url));
    final req = await _http.getUrl(Uri.parse(url)).timeout(const Duration(seconds: 7));
    req.headers.set(HttpHeaders.acceptHeader, 'application/json');
    final HttpClientResponse res;
    try {
      res = await req.close().timeout(wait ?? const Duration(seconds: 9));
    } catch (_) {
      req.abort();
      rethrow;
    }
    head?.call(res.headers);
    final body = await res
        .timeout(const Duration(seconds: 5))
        .transform(const Utf8Decoder(allowMalformed: true))
        .join()
        .timeout(const Duration(seconds: 15));
    if (res.statusCode == 429) {
      throw TooMany(int.tryParse(res.headers.value('retry-after') ?? '') ?? 20);
    }
    if (res.statusCode != 200) throw HttpException('HTTP ${res.statusCode}');
    return body;
  }

  /// Asks the first source that is not resting. Every source is asked at
  /// most once a second, as they request.
  Iterable<PlaneNetwork> get _on => useBackup ? _sources : _sources.take(1);

  /// With [must], a network that knows nothing passes the question on.
  Future<List<Aircraft>?> _ask(String Function(PlaneNetwork) url, {bool must = false}) async {
    if (paused || Net.off) return null;
    List<Aircraft>? none;
    // A flight that somebody looks for never waits for the map.
    if (!must) await _afterMap();
    // The network without a daily limit first.
    for (final s in _on.toList().reversed) {
      if (DateTime.now().isBefore(s.restUntil)) continue;
      final slot = s.last.add(const Duration(milliseconds: 1100));
      final now = DateTime.now();
      s.spend(now);
      s.last = slot.isAfter(now) ? slot : now;
      if (slot.isAfter(now)) await Future<void>.delayed(slot.difference(now));
      final sent = DateTime.now();
      try {
        final got = await _answer(url(s), s), list = _take(got.rows, got.at);
        sourceName = s.name;
        problem = null;
        lastUpdate = DateTime.now();
        if (must && list.isEmpty) {
          none = list;
          continue;
        }
        s.fine();
        return list;
      } catch (e) {
        s.failed(e, sent);
      }
    }
    if (none != null) return none;
    // One missed answer is not worth a message while what is shown is fresh.
    final last = lastUpdate;
    if (last == null || DateTime.now().difference(last).inSeconds > 60) {
      problem = tr('No live data right now. Trying again.');
    }
    return null;
  }

  /// Followed flights, trips and alerts wait until the map on the screen has
  /// its planes, but never for long.
  Future<void> _afterMap() async {
    final end = DateTime.now().add(const Duration(milliseconds: 1500));
    while (_beat != null && !hold && filling && DateTime.now().isBefore(end)) {
      await Future<void>.delayed(const Duration(milliseconds: 200));
    }
  }

  @visibleForTesting
  List<Aircraft> ingest(String body) => _take(_decode(body));

  List<Aircraft> _take(List<Map<String, dynamic>> rows, [DateTime? at]) {
    final now = at ?? DateTime.now();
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

  static const _missed = 90000;

  /// What is on the screen, and a little around it.
  Int32List _want = Int32List(0), _ring = Int32List(0);
  LatLon _mid = const LatLon(0, 0);
  double _far = 1;

  /// A close view fits in one circle; its size in nautical miles, or 0.
  int _close = 0;
  double _reach = 0;
  final List<MapCell> _out = [];
  final List<(LatLon, double, DateTime)> _had = [];
  Timer? _beat;
  DateTime _tidied = DateTime.now();
  DateTime? _since;

  /// About how many circles the screen needs.
  int get _circles => _close > 0 ? 1 : (_want.length / 10).ceil();

  /// After how many milliseconds a part of the screen counts as missing. On
  /// a very wide view the known planes are asked for by name instead.
  int get _old => _circles > 8 ? 240000 : _missed;

  static int _ms(DateTime t) => t.millisecondsSinceEpoch;

  /// Whether the map moved a moment ago. Then nobody knows yet where it stops.
  DateTime _movedAt = DateTime(2000);
  LatLon? _toward;
  bool _drifts(DateTime now) => _toward != null && now.difference(_movedAt).inSeconds < 6;
  bool _moving(DateTime now) => now.difference(_movedAt).inMilliseconds < 350;

  /// Says what part of the world is on screen. What is missing there is then
  /// fetched from both networks at once, and kept fresh while it is in view.
  void watch(LatLon mid, double halfWkm, double halfHkm) {
    final whole = math.sqrt(halfWkm * halfWkm + halfHkm * halfHkm);
    if (distanceKm(mid, _mid) case final went when went > whole * .01) {
      _movedAt = DateTime.now();
      // Where the map is going: that side is fetched before it comes into view.
      _toward = went < whole * 2 ? destination(mid, bearing(_mid, mid), whole * 1.1) : null;
    }
    _mid = mid;
    _far = math.max(whole, 1);
    _reach = whole;
    _close = whole <= _maxNm * 1.852 * .95 ? math.min(_maxNm, math.max(60, (whole / 1.852 * 1.3).ceil())) : 0;
    _want = _close > 0 ? Int32List(0) : _world.screen(mid, halfWkm, halfHkm);
    partial = _circles > 60;
    final inside = _want.toSet();
    _ring = _circles > 30
        ? Int32List(0)
        : Int32List.fromList([
            for (final k in _world.screen(mid, math.max(halfWkm * 1.6, 500), math.max(halfHkm * 1.6, 500)))
              if (!inside.contains(k)) k
          ]);
    _lackAt = null;
    if (paused) return;
    if (_beat == null) {
      for (final s in _sources) {
        s.forgive();
      }
    }
    _since ??= DateTime.now();
    _beat ??= Timer.periodic(const Duration(milliseconds: 130), (_) => _step());
    _step();
  }

  void _seen(LatLon mid, int nm, int found, DateTime now) {
    _lackAt = null;
    _world.done(mid, nm, found, _ms(now));
    _had.add((mid, nm * 1.852, now));
    if (_had.length > 80) _had.removeAt(0);
  }

  /// When the whole of this circle was last looked at.
  DateTime _lookedAt(LatLon mid, double km) {
    var t = DateTime.fromMillisecondsSinceEpoch(0);
    for (final (m, r, at) in _had) {
      if (at.isAfter(t) && distanceKm(m, mid) + km <= r) t = at;
    }
    return t;
  }

  /// The part of what is on the screen that is still missing, from 0 to 1.
  double _lack(DateTime now) {
    if (_lackAt != null && now.difference(_lackAt!).inMilliseconds.abs() < 100) return _lackIs;
    _lackAt = now;
    return _lackIs = _close > 0
        ? (now.difference(_lookedAt(_mid, _reach)).inMilliseconds > _missed ? 1 : 0)
        : _world.missing(_want, _ms(now), _old);
  }

  double _lackIs = 0;
  DateTime? _lackAt;

  /// Stops asking, for when the map is not being looked at.
  void rest() {
    _beat?.cancel();
    _beat = null;
    _since = null;
  }

  // --- One airline (or all military aircraft) all over the world ---

  Set<String> _lines = const {};
  List<String> _ask1 = const [];
  int _askAt = 0;
  DateTime _fullAt = DateTime(2000), _roundAt = DateTime(2000), _milAt = DateTime(2000);
  int fleetTotal = 0, fleetDone = 0;

  /// The networks answer for up to a thousand flight numbers at once.
  static const perAsk = 800;

  int get fleetFound => planes.values.where(_inFleet).length;
  bool _inFleet(Aircraft a) =>
      (_lines.contains('military') && a.military) ||
      (a.callsign.length > 3 && _lines.contains(a.callsign.substring(0, 3)));

  /// Follows every flight of these airlines, wherever it is. Give an empty
  /// set to stop.
  void fleet(Set<String> lines) {
    if (setEquals(lines, _lines)) return;
    _lines = {...lines};
    _ask1 = [
      for (final l in _lines)
        if (l != 'military') ...offline.routes.ofAirline(l)
    ];
    fleetTotal = _ask1.length;
    fleetDone = _askAt = 0;
    _fullAt = _roundAt = DateTime.now();
    _milAt = DateTime(2000);
  }

  /// The next question for the worldwide view, or nothing for now.
  String? _fleetAsk(PlaneNetwork s, DateTime now) {
    if (_lines.isEmpty) return null;
    if (_lines.contains('military') && now.difference(_milAt).inSeconds > 40) {
      _milAt = now;
      return s.name == 'adsb.fi'
          ? 'https://opendata.adsb.fi/api/v2/mil'
          : 'https://api.adsb.lol/v2/mil';
    }
    if (_askAt >= _ask1.length) {
      if (now.difference(_fullAt).inMinutes >= 8) {
        // From time to time all numbers again, for flights that just left.
        _ask1 = [
          for (final l in _lines)
            if (l != 'military') ...offline.routes.ofAirline(l)
        ];
        _fullAt = now;
      } else if (now.difference(_roundAt).inSeconds >= 45) {
        _ask1 = [for (final a in planes.values) if (_inFleet(a) && !a.military) a.callsign];
      } else {
        return null;
      }
      _roundAt = now;
      _askAt = 0;
      if (_ask1.isEmpty) return null;
    }
    final part = _ask1.skip(_askAt).take(perAsk).join(',');
    _askAt += perAsk;
    return s.find('callsign', part);
  }

  Future<void> _fetchFleet(PlaneNetwork s, String url) async {
    final lines = _lines, at = _askAt, sent = DateTime.now();
    s.open++;
    try {
      final got = await _answer(url, s);
      _take(got.rows, got.at);
      if (identical(lines, _lines)) fleetDone = math.min(fleetTotal, math.max(fleetDone, at));
      lastUpdate = DateTime.now();
      s.fine();
      notifyListeners();
    } catch (e) {
      s.failed(e, sent);
      // The same numbers are asked again by the next free network.
      if (identical(lines, _lines) && _askAt >= perAsk) _askAt -= perAsk;
    } finally {
      s.open--;
    }
  }

  /// A circle that somebody else was asked for and that takes too long. The
  /// very first planes are asked for everywhere at once: the fastest wins.
  MapCell? _late(PlaneNetwork s, DateTime now) {
    final patience = planes.isEmpty ? 0 : 1800;
    for (final c in _out) {
      // A place that has left the screen is not asked for again.
      if (distanceKm(c.mid, _mid) > c.nm * 1.852 + _far) continue;
      if (!c.done && !c.asked.contains(s.name) && now.difference(c.askedAt).inMilliseconds >= patience) return c;
    }
    return null;
  }

  /// A question that is late no longer keeps others from asking the same.
  static bool _awaited(MapCell c, DateTime now) => !c.done && now.difference(c.askedAt).inMilliseconds < 4500;
  bool _busy(LatLon mid, double km, DateTime now) => _out.any((c) => _awaited(c, now) && distanceKm(c.mid, mid) + km <= c.nm * 1.852);

  MapCell? _circle(Int32List of, DateTime now, int old) {
    final k = _world.best(of, _ms(now), old, taken: {for (final c in _out) if (_awaited(c, now)) ...c.points}, mid: _mid, far: _far);
    if (k == null) return null;
    final mid = _world.at(k);
    return MapCell(mid, _maxNm, _world.within(mid, Cover.brings(_maxNm)).toSet());
  }

  MapCell _here() => MapCell(_mid, _close, const {});

  /// What is missing on the screen: always the circle that brings the most.
  MapCell? _missing(DateTime now) {
    if (_close == 0) return _circle(_want, now, _old);
    if (now.difference(_lookedAt(_mid, _reach)).inMilliseconds <= _missed || _busy(_mid, _reach, now)) return null;
    return _here();
  }

  /// The oldest part of a screen that is full.
  MapCell? _again(DateTime now) {
    if (_close > 0) {
      return now.difference(_lookedAt(_mid, _reach)).inSeconds < 9 || _busy(_mid, _reach, now) ? null : _here();
    }
    return _circles > 8 ? null : _circle(_want, now, 9000 + _circles * 2500);
  }

  /// A circle just outside the screen, for later. Only the network that
  /// counts by the second is asked, and slowly.
  MapCell? _beyond(PlaneNetwork s, DateTime now) {
    final drift = _drifts(now);
    if (s.counted || _lines.isNotEmpty || now.difference(s.last).inMilliseconds < (drift ? 1100 : 2500)) return null;
    if (drift) {
      final side = Int32List.fromList([for (final k in _ring) if (distanceKm(_world.at(k), _toward!) < _far * 1.1) k]);
      if (_circle(side, now, 200000) case final c?) return c;
    }
    return _circle(_ring, now, 200000);
  }

  /// On a wide view the planes that are already known are asked for by their
  /// radio codes, hundreds at once, instead of circle by circle.
  DateTime _named = DateTime(2000);
  List<String>? _byName(PlaneNetwork s, DateTime now) {
    if (s.counted || _circles <= 8 || now.difference(_named).inSeconds < 4) return null;
    final inside = _want.length > 5000 ? null : _want.toSet();
    final l = [
      for (final a in planes.values)
        if (!a.onGround && !a.hex.startsWith('~') && now.difference(a.seen).inSeconds > 60 &&
            (inside == null || inside.contains(_world.nearest(a.at)))) a
    ];
    if (l.length < 40) return null;
    l.sort((a, b) => a.seen.compareTo(b.seen));
    _named = now;
    return [for (final a in l.take(perAsk)) a.hex];
  }

  Future<void> _refresh(PlaneNetwork s, List<String> who) async {
    final sent = DateTime.now();
    s.open++;
    try {
      final got = await _answer(s.find('icao', who.join(',')), s);
      _take(got.rows, got.at);
      final now = DateTime.now();
      // Nobody heard of these for two minutes: they have landed.
      for (final h in who) {
        if (planes[h] case final a? when now.difference(a.seen).inSeconds > 120) planes.remove(h);
      }
      speed.answer(s.name, got.net, got.read, got.size, got.rows.length);
      lastUpdate = DateTime.now();
      s.fine();
      notifyListeners();
    } catch (e) {
      s.failed(e, sent);
    } finally {
      s.open--;
    }
  }

  /// Whether a plane that was not heard of for a while is taken off the map.
  /// Where the map has just been asked for, it is gone; elsewhere it flies on
  /// for some minutes, so that coming back does not show an empty sky.
  bool _gone(Aircraft a, DateTime now) {
    final s = now.difference(a.seen).inSeconds;
    if (s < 120) return false;
    if (_lines.isNotEmpty && _inFleet(a) || filling) return s > 660;
    if (s > ((a.altFt ?? 0) > 25000 && !a.onGround ? 600 : 240)) return true;
    // Where the map has just looked, it is gone.
    return _had.any((h) => h.$3.isAfter(a.seen.add(const Duration(seconds: 60))) && distanceKm(h.$1, a.at) < h.$2);
  }

  @visibleForTesting
  void tidy(DateTime now) => planes.removeWhere((_, a) => _gone(a, now));

  void _step() {
    final now = DateTime.now();
    if (Net.off) {
      problem = null;
      return;
    }
    _out.removeWhere((c) => c.asked.isEmpty);
    // The limited network only helps while a good part is missing.
    final lack = hold ? 0.0 : _lack(now), other = _on.length > 1 && !_sources.last.restUntil.isAfter(now);
    for (final s in hold ? const <PlaneNetwork>[] : _on.toList().reversed) {
      // A strip that came into view after a small move is filled at once, by
      // both networks; when little is left for today, only large gaps are.
      final empty = lack > (s.counted && other && _circles > 1 ? (s.left < 150 && now.isBefore(s.day) ? .2 : _moving(now) ? .1 : .025) : 0);
      // The map must not stand still while the other network is quiet.
      final stuck = s.counted && _quiet(now) && now.difference(lastUpdate ?? _since ?? now).inSeconds >= 5;
      if (s.open > 11 || !s.may(now, urgent: empty, alone: !other, stuck: stuck)) continue;
      final late = _late(s, now);
      final c = empty ? late ?? _missing(now) : late;
      if (c != null) {
        s.spend(now);
        _fetch(s, c);
        continue;
      }
      if (s.counted && other && !stuck) continue;
      final far = _fleetAsk(s, now);
      if (far != null) {
        s.spend(now);
        _fetchFleet(s, far);
        continue;
      }
      final many = _byName(s, now);
      if (many != null) {
        s.spend(now);
        _refresh(s, many);
        continue;
      }
      final d = _drifts(now) ? _beyond(s, now) ?? _again(now) : _again(now) ?? _beyond(s, now);
      if (d == null) continue;
      s.spend(now);
      _fetch(s, d);
    }
    if (now.difference(_tidied).inSeconds > 10) {
      _tidied = now;
      tidy(now);
      final last = lastUpdate ?? _since;
      final silent = !hold && last != null && now.difference(last).inSeconds > 45;
      problem = silent && _beat != null
          ? tr('No live data right now. Trying again.')
          : null;
      notifyListeners();
    }
  }

  Future<void> _fetch(PlaneNetwork s, MapCell c) async {
    final sent = DateTime.now();
    if (!_out.contains(c)) _out.add(c);
    c.asked.add(s.name);
    s.open++;
    try {
      final got = await _answer(
          s.area(c.mid.lat.toStringAsFixed(3), c.mid.lon.toStringAsFixed(3), c.nm), s);
      final n = _take(got.rows, got.at).length;
      speed.answer(s.name, got.net, got.read, got.size, n);
      c.done = true;
      lastUpdate = DateTime.now();
      _seen(c.mid, c.nm, n, lastUpdate!);
      s.fine();
      sourceName = s.name;
      problem = null;
      notifyListeners();
    } catch (e) {
      // The other network takes this circle over straight away.
      s.failed(e, sent);
      c.askedAt = DateTime.fromMillisecondsSinceEpoch(0);
    } finally {
      c.asked.remove(s.name);
      s.open--;
    }
  }

  /// Asks for the planes around the place the map showed last, while the app
  /// is still opening its own files. By the time the map is drawn, they are
  /// here or nearly here.
  ///
  /// Every answer with planes in it counts, whoever sends it: the first is
  /// drawn at once and the second adds what it knows. An empty answer only
  /// counts when both say the same.
  void ahead(Stream<Early> answers) => unawaited(() async {
        final now = DateTime.now();
        for (final s in _on) {
          s.spend(now);
        }
        Early? empty;
        var some = false;
        await for (final e in answers) {
          if (paused || Net.off) return;
          try {
            final n = _take(await compute(_decode, e.body)).length;
            lastUpdate = DateTime.now();
            if (n > 0) {
              some = true;
              speed.mark('planes');
              _seen(LatLon(e.lat, e.lon), e.nm, n, lastUpdate!);
              notifyListeners();
            } else {
              empty = e;
            }
          } catch (_) {
            // The map asks again by itself.
          }
        }
        if (!some && empty != null) _seen(LatLon(empty.lat, empty.lon), empty.nm, 0, DateTime.now());
      }());

  /// Asks the networks at the same moment and passes on every good answer.
  static Stream<Early> early(double lat, double lon, double zoom, {bool backup = true}) {
    final nm = zoom > 7 ? 100 : _maxNm, out = StreamController<Early>();
    final la = lat.toStringAsFixed(3), lo = lon.toStringAsFixed(3);
    final all = [
      'https://api.adsb.lol/v2/lat/$la/lon/$lo/dist/$nm',
      if (backup) 'https://opendata.adsb.fi/api/v3/lat/$la/lon/$lo/dist/$nm',
    ];
    var open = all.length;
    for (final u in all) {
      unawaited(() async {
        try {
          Net.ask(Uri.parse(u));
          final req = await _http.getUrl(Uri.parse(u));
          final res = await req.close().timeout(const Duration(seconds: 8));
          final body = await res.transform(const Utf8Decoder(allowMalformed: true)).join().timeout(const Duration(seconds: 12));
          if (res.statusCode == 200) out.add((lat: lat, lon: lon, nm: nm, body: body));
        } catch (_) {
          // The other one may still answer.
        }
        if (--open == 0) unawaited(out.close());
      }());
    }
    return out.stream;
  }

  /// The planes where the map looks come first, then those around it.
  List<Aircraft> _nearFirst() {
    final l = [for (final a in planes.values) (a, distanceKm(a.at, _mid))]..sort((a, b) => a.$2.compareTo(b.$2));
    return [for (final (a, _) in l) a];
  }

  /// The planes of a moment ago, to be drawn at once when the app opens again.
  String remember() => jsonEncode({
        'at': DateTime.now().millisecondsSinceEpoch,
        'ac': [
          for (final a in _nearFirst().take(1500))
            {
              'hex': a.hex, 'flight': a.callsign, 'r': a.reg, 't': a.type, 'category': a.category,
              'squawk': a.squawk, 'lat': a.lat, 'lon': a.lon, 'dbFlags': a.military ? 1 : 0,
              'alt_baro': a.onGround ? 'ground' : a.altFt, 'gs': a.speedKt, 'track': a.track,
              'baro_rate': a.climbFpm, 'seen_pos': DateTime.now().difference(a.seen).inMilliseconds / 1000,
            }
        ]
      });

  void recall(String s) {
    try {
      final j = jsonDecode(s) as Map<String, dynamic>;
      final ago = (DateTime.now().millisecondsSinceEpoch - (j['at'] as int)) / 1000;
      if (ago < 0 || ago > 600) return;
      _take([
        for (final r in j['ac'] as List)
          {...r as Map<String, dynamic>, 'seen_pos': (r['seen_pos'] as num) + ago}
      ]);
      notifyListeners();
    } catch (_) {
      // Then the map simply starts empty.
    }
  }

  /// True while a part of the view that matters has not been loaded yet.
  bool get filling => !paused && !Net.off && _beat != null && _lack(DateTime.now()) > (partial ? .5 : .03);

  Future<List<Aircraft>> around(LatLon p, int nm) async {
    final r = math.min(nm, _maxNm), now = DateTime.now();
    // What was looked at a moment ago is not asked for again.
    if (!paused && now.difference(_lookedAt(p, r * 1.852)).inSeconds < 20) {
      return [
        for (final a in planes.values)
          if (now.difference(a.seen).inSeconds < 90 && distanceKm(p, a.at) <= r * 1.852) a
      ];
    }
    final l = await _ask((s) => s.area(p.lat.toStringAsFixed(3), p.lon.toStringAsFixed(3), r));
    if (l != null) _seen(p, r, l.length, DateTime.now());
    return l ?? const [];
  }

  /// Every plane on earth that sends an emergency signal now; null when no
  /// network answered. Both networks are asked at the [first] look, later only
  /// the one without a daily limit.
  Future<List<Aircraft>?> emergencies({bool first = false}) async {
    final out = <String, Aircraft>{};
    var heard = false;
    for (final code in const ['7700', '7600', '7500']) {
      final l = await _ask((s) => s.find('sqk', code), must: first && code == '7700');
      if (l == null) continue;
      heard = true;
      for (final a in l) {
        if (a.emergency != null) out[a.hex] = a;
      }
    }
    notifyListeners();
    return heard ? out.values.toList() : null;
  }

  /// Several flight numbers in one question, wherever they are.
  Future<List<Aircraft>> byCallsigns(Iterable<String> cs) async => cs.isEmpty
      ? const []
      : await _ask((s) => s.find('callsign', cs.take(perAsk).join(','))) ?? const [];
  Future<Aircraft?> byCallsign(String cs) async => _first('callsign', cs);
  Future<Aircraft?> byReg(String reg) async => _first('reg', reg);
  Future<Aircraft?> byHex(String hex) async => _first('hex', hex);

  Future<Aircraft?> _first(String what, String v) async {
    final clean = v.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9-]'), '');
    if (clean.isEmpty) return null;
    final l = await _ask((s) => s.find(what, clean), must: true);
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
      return Weather(13, 10, 26, null, 1021, 'clear', tr('10 km or more'), 'Sample report');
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

  /// What is already known, without asking.
  Weather? knownWeather(Airport a) => _weather[a.icao]?.$2;

  /// Weather for several airports with one question.
  Future<void> weatherMany(Iterable<Airport> list) async {
    if (paused || !useWeather) return;
    final now = DateTime.now();
    final ask = [
      for (final a in list)
        if (a.icao.length == 4 &&
            (_weather[a.icao] == null ||
                now.difference(_weather[a.icao]!.$1).inMinutes >= 12))
          a.icao
    ].take(40).toList();
    if (ask.isEmpty) return;
    for (final k in ask) {
      _weather[k] = (now, _weather[k]?.$2);
    }
    try {
      final body = await _get(
          'https://aviationweather.gov/api/data/metar?ids=${ask.join(',')}&format=json');
      if (body.trim().isEmpty) return;
      for (final m in jsonDecode(body) as List) {
        final k = '${(m as Map)['icaoId']}';
        if (ask.contains(k)) _weather[k] = (now, Weather.from(m.cast<String, dynamic>()));
      }
      notifyListeners();
    } catch (_) {
      // Tried again in a few minutes.
    }
  }

  /// The nearest airport to a plane that reports its weather.
  Future<(Airport, Weather)?> weatherBelow(LatLon p) async {
    final near = [
      for (final a in offline.airports)
        if (a.size >= 2 && (a.lat - p.lat).abs() < 4 && distanceKm(a.at, p) < 350) a
    ]..sort((x, y) => distanceKm(x.at, p).compareTo(distanceKm(y.at, p)));
    final some = near.take(10).toList();
    await weatherMany(some);
    for (final a in some) {
      if (_weather[a.icao]?.$2 case final w?) return (a, w);
    }
    return null;
  }

  @visibleForTesting
  void putWeather(String icao, Weather w) => _weather[icao] = (DateTime.now(), w);

  @override
  void dispose() {
    rest();
    super.dispose();
  }
}
