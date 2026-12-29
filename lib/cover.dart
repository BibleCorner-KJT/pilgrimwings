// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;
import 'dart:typed_data';

import 'geo.dart';

/// Which parts of the world were looked at, and when.
///
/// The networks answer quickly but allow few questions, so every question has
/// to bring as many missing planes as possible. The world is a net of points
/// about 220 km apart. A question is a circle; the next one is always the
/// circle that catches the most of what is missing on the screen, and points
/// with large airports around them count for more than empty sea.
class Cover {
  static const step = 2.0, _south = -78.0, _rows = 81;
  static const never = -1 << 40;

  /// The largest circle the networks answer for, in nautical miles.
  static const maxNm = 250;

  final List<int> _start = [], _count = [];
  late final Float32List _x, _y, _z;
  late final Float64List lat, lon;
  late final Float32List weight;

  /// When each point was last seen, in milliseconds, and whether there was
  /// next to nothing to see.
  late final Int64List seen;
  late final Uint8List quiet;
  late final List<Int32List?> _around;

  Cover([Iterable<LatLon> airports = const []]) {
    var n = 0;
    for (var r = 0; r < _rows; r++) {
      final c = math.max(3, (360 * math.cos((_south + r * step) * math.pi / 180) / step).round());
      _start.add(n);
      _count.add(c);
      n += c;
    }
    lat = Float64List(n);
    lon = Float64List(n);
    _x = Float32List(n);
    _y = Float32List(n);
    _z = Float32List(n);
    weight = Float32List(n)..fillRange(0, n, .5);
    seen = Int64List(n)..fillRange(0, n, never);
    quiet = Uint8List(n);
    _around = List.filled(n, null);
    for (var r = 0; r < _rows; r++) {
      for (var i = 0; i < _count[r]; i++) {
        final k = _start[r] + i;
        lat[k] = _south + r * step;
        lon[k] = wrapLon(-180 + (i + (r.isOdd ? .5 : 0)) * 360 / _count[r]);
        final (x, y, z) = _unit(lat[k], lon[k]);
        _x[k] = x;
        _y[k] = y;
        _z[k] = z;
      }
    }
    for (final a in airports) {
      for (final k in within(a, 300)) {
        weight[k] = math.min(10, weight[k] + 1.5);
      }
    }
  }

  static (double, double, double) _unit(double la, double lo) {
    final a = la * math.pi / 180, o = lo * math.pi / 180;
    return (math.cos(a) * math.cos(o), math.cos(a) * math.sin(o), math.sin(a));
  }

  int get length => lat.length;
  LatLon at(int k) => LatLon(lat[k], lon[k]);

  /// The point next to a place.
  int nearest(LatLon p) {
    final r = ((p.lat - _south) / step).round().clamp(0, _rows - 1), n = _count[r];
    return _start[r] + ((p.lon + 180) * n / 360 - (r.isOdd ? .5 : 0)).round() % n;
  }

  /// The points inside a circle.
  Int32List within(LatLon p, double km) {
    final (x, y, z) = _unit(p.lat, p.lon);
    final least = math.cos(km / earthKm), out = <int>[];
    final r0 = math.max(0, ((p.lat - km / 111 - _south) / step).floor());
    final r1 = math.min(_rows - 1, ((p.lat + km / 111 - _south) / step).ceil());
    for (var r = r0; r <= r1; r++) {
      final n = _count[r], wide = 360 / n;
      final c = math.cos((_south + r * step).abs() * math.pi / 180);
      final reach = math.min(n ~/ 2, (km / (111 * c) / wide).ceil() + 1);
      final mid = ((p.lon + 180) / wide).round();
      for (var i = mid - reach; i <= mid + reach && i < mid - reach + n; i++) {
        final k = _start[r] + (i % n);
        if (_x[k] * x + _y[k] * y + _z[k] * z >= least) out.add(k);
      }
    }
    return Int32List.fromList(out);
  }

  /// What a circle of [nm] really brings: a little less than its size, so
  /// that nothing is missed between two points.
  static double brings(int nm) => math.max(nm * 1.852 - 45, nm * 1.852 * .8);

  Int32List _reach(int k) => _around[k] ??= within(at(k), brings(maxNm));

  /// An answer came for this circle with [found] planes.
  void done(LatLon p, int nm, int found, int now) {
    for (final k in within(p, brings(nm))) {
      seen[k] = now;
      quiet[k] = found < 3 ? 1 : 0;
      // What was really heard there counts for the next time: some countries
      // have many receivers, others hardly any.
      weight[k] = weight[k] * .75 + (found / 20).clamp(.3, 10) * .25;
    }
  }

  /// The points on a screen that reaches so many km from its middle.
  Int32List screen(LatLon mid, double halfWkm, double halfHkm) {
    final out = <int>[];
    const edge = 100;
    for (var r = 0; r < _rows; r++) {
      final la = _south + r * step;
      if ((la - mid.lat).abs() * 111.2 > halfHkm + edge) continue;
      final perDeg = 111.2 * math.cos(la * math.pi / 180);
      for (var k = _start[r]; k < _start[r] + _count[r]; k++) {
        if (wrapLon(lon[k] - mid.lon).abs() * perDeg <= halfWkm + edge) out.add(k);
      }
    }
    return Int32List.fromList(out);
  }

  /// The circle, as the point in its middle, that brings the most of the
  /// points of [want] not seen for [old] milliseconds; null when there are
  /// none. [taken] are points somebody was already asked for.
  int? best(Int32List want, int now, int old, {Set<int> taken = const {}, LatLon? mid, double far = 1}) {
    final need = <int, double>{};
    for (final k in want) {
      final age = now - seen[k];
      if (age <= (quiet[k] == 1 ? old * 3 : old) || taken.contains(k)) continue;
      // What was never seen comes before what is only old.
      // Crowded skies come first, and the empty sea last.
      var w = weight[k] * math.sqrt(weight[k]) * (seen[k] == never || age > 300000 ? 1.6 : 1);
      if (mid != null) w *= 1.5 - .5 * math.min(1, distanceKm(mid, at(k)) / far);
      need[k] = w;
    }
    if (need.isEmpty) return null;
    int? top;
    var most = -1.0;
    for (final k in want.length < 500 ? want : need.keys) {
      var sum = 0.0;
      for (final o in _reach(k)) {
        final w = need[o];
        if (w != null) sum += w;
      }
      if (sum > most) {
        most = sum;
        top = k;
      }
    }
    return top;
  }

  /// How much of these points is missing, from 0 to 1, by weight.
  double missing(Int32List want, int now, int old) {
    var all = 0.0, gone = 0.0;
    for (final k in want) {
      all += weight[k];
      if (now - seen[k] > (quiet[k] == 1 ? old * 3 : old)) gone += weight[k];
    }
    return all == 0 ? 0 : gone / all;
  }
}
