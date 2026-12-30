// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;
import 'dart:ui';

const double _rad = math.pi / 180;
const double earthKm = 6371.0;

class LatLon {
  final double lat, lon;
  const LatLon(this.lat, this.lon);
}

/// Web-Mercator position with the whole world running from 0 to 1.
Offset project(double lat, double lon) {
  final la = lat.clamp(-85.05, 85.05) * _rad;
  return Offset((lon + 180) / 360,
      0.5 - math.log(math.tan(math.pi / 4 + la / 2)) / (2 * math.pi));
}

LatLon unproject(Offset p) {
  final n = math.pi * (1 - 2 * p.dy);
  final sinh = (math.exp(n) - math.exp(-n)) / 2;
  return LatLon(math.atan(sinh) / _rad, wrapLon(p.dx * 360 - 180));
}

double wrapLon(double lon) => ((lon + 180) % 360 + 360) % 360 - 180;

double distanceKm(LatLon a, LatLon b) {
  final dLat = (b.lat - a.lat) * _rad, dLon = (b.lon - a.lon) * _rad;
  final h = math.pow(math.sin(dLat / 2), 2) +
      math.cos(a.lat * _rad) *
          math.cos(b.lat * _rad) *
          math.pow(math.sin(dLon / 2), 2);
  return 2 * earthKm * math.asin(math.min(1, math.sqrt(h)));
}

LatLon destination(LatLon from, double bearingDeg, double km) {
  final d = km / earthKm, b = bearingDeg * _rad;
  final la1 = from.lat * _rad, lo1 = from.lon * _rad;
  final la2 = math.asin(math.sin(la1) * math.cos(d) +
      math.cos(la1) * math.sin(d) * math.cos(b));
  final lo2 = lo1 +
      math.atan2(math.sin(b) * math.sin(d) * math.cos(la1),
          math.cos(d) - math.sin(la1) * math.sin(la2));
  return LatLon(la2 / _rad, wrapLon(lo2 / _rad));
}

/// Shortest path over the globe, as projected points that never jump
/// across the date line.
List<Offset> greatCircle(LatLon a, LatLon b, {int steps = 48}) {
  final d = distanceKm(a, b) / earthKm;
  if (d < 1e-6) return [project(a.lat, a.lon)];
  final la1 = a.lat * _rad, lo1 = a.lon * _rad;
  final la2 = b.lat * _rad, lo2 = b.lon * _rad;
  final out = <Offset>[];
  for (var i = 0; i <= steps; i++) {
    final f = i / steps;
    final p = math.sin((1 - f) * d) / math.sin(d);
    final q = math.sin(f * d) / math.sin(d);
    final x = p * math.cos(la1) * math.cos(lo1) + q * math.cos(la2) * math.cos(lo2);
    final y = p * math.cos(la1) * math.sin(lo1) + q * math.cos(la2) * math.sin(lo2);
    final z = p * math.sin(la1) + q * math.sin(la2);
    var pt = project(math.atan2(z, math.sqrt(x * x + y * y)) / _rad,
        math.atan2(y, x) / _rad);
    if (out.isNotEmpty) {
      while (pt.dx - out.last.dx > 0.5) {
        pt = pt.translate(-1, 0);
      }
      while (pt.dx - out.last.dx < -0.5) {
        pt = pt.translate(1, 0);
      }
    }
    out.add(pt);
  }
  return out;
}

double bearing(LatLon a, LatLon b) {
  final la1 = a.lat * _rad, la2 = b.lat * _rad, d = (b.lon - a.lon) * _rad;
  return (math.atan2(math.sin(d) * math.cos(la2),
                  math.cos(la1) * math.sin(la2) - math.sin(la1) * math.cos(la2) * math.cos(d)) /
              _rad +
          360) %
      360;
}

/// Angle between two directions, 0 to 180.
double turn(double a, double b) => (((a - b) % 360 + 540) % 360 - 180).abs();

String compass(num deg) => const ['N', 'NE', 'E', 'SE', 'S', 'SW', 'W', 'NW']
    [(((deg % 360) / 45).round()) % 8];

/// The usual speed over the ground of a flight of this length. A long one is
/// flown by a larger and faster plane.
double usualKmh(double whole) => whole > 5000 ? 880 : whole > 2000 ? 835 : 790;

/// Minutes until the landing. The speed of this moment holds for the next
/// hour; the wind of later nobody on board knows, so farther on the usual
/// speed counts more and more.
double minutesLeft(double km, double whole, [double? kmh]) {
  final usual = usualKmh(whole), low = math.min(km, 200.0) / 8 + 3;
  var left = math.max(0.0, km - 200);
  if ((kmh ?? 0) < 400) return left / usual * 60 + low;
  final now = kmh!.clamp(550.0, 1200.0), near = math.min(left, now);
  left -= near;
  final far = math.max(.3, 1 - left / 6000), v = now * far * .6 + usual * (1 - far * .6);
  return near / now * 60 + left / v * 60 + low;
}
