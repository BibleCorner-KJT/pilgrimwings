// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;
import 'dart:ui' show Offset;

import 'geo.dart';
import 'metro.dart';

/// How much slower or faster than one second in a second the film runs.
const filmPace = [.38, .62, 1.0];

enum Doing { ride, change, arrived }

/// A place on a way: on part [leg], [u] stations after its beginning.
class RideSpot {
  final int leg;
  final double u;
  final Doing doing;

  /// How far the change is, from 0 to 1.
  final double part;
  const RideSpot(this.leg, this.u, [this.doing = Doing.ride, this.part = 0]);
}

/// The plan of a city in kilometres, seen from its middle.
List<Offset> planOf(MetroCity c) => [for (final s in c.stops) onPlan(c, s.at)];
Offset onPlan(MetroCity c, LatLon p) => Offset((p.lon - c.at.lon) * 111.2 * math.cos(c.at.lat * math.pi / 180), (c.at.lat - p.lat) * 111.2);

/// A way that can be watched like a little film, and followed in real life.
/// Everything is worked out on the device.
class Ride {
  final MetroCity city;
  final MetroWay way;
  final List<Offset> plan;

  /// The film: when each part begins, how long it runs, and the pause after it.
  final List<(double, double, double)> times = [];
  late final double length;

  Ride(this.city, this.way, [List<Offset>? plan]) : plan = plan ?? planOf(city) {
    var t = 0.0;
    for (final (i, l) in way.legs.indexed) {
      final run = l.line == null ? 1.8 : ((l.stops.length - 1) * .75 + .8).clamp(2.4, 9.0), rest = i == way.legs.length - 1 ? 0.0 : 2.6;
      times.add((t, run, rest));
      t += run + rest;
    }
    length = t;
  }

  MetroLeg leg(int i) => way.legs[i];
  int stops(int i) => way.legs[i].stops.length;

  /// Where the film is after [t] seconds. The train leaves and arrives softly.
  RideSpot at(double t) {
    for (final (i, (from, run, rest)) in times.indexed) {
      if (t < from + run) {
        final x = ((t - from) / run).clamp(0.0, 1.0);
        return RideSpot(i, (x * x * (3 - 2 * x)) * (stops(i) - 1));
      }
      if (i < times.length - 1 && t < from + run + rest) return RideSpot(i, stops(i) - 1.0, Doing.change, (t - from - run) / rest);
    }
    return RideSpot(times.length - 1, stops(times.length - 1) - 1.0, Doing.arrived, 1);
  }

  /// A smooth curve through the stations, without going around in loops where
  /// a short piece meets a long one.
  Offset spot(int i, double u) {
    final s = way.legs[i].stops, n = s.length - 1, k = u.floor().clamp(0, n - 1), x = (u - k).clamp(0.0, 1.0);
    Offset p(int j) => plan[s[j.clamp(0, n)]];
    final a = p(k), b = p(k + 1), d = (b - a).distance;
    Offset lean(int j) {
      final v = (p(j + 1) - p(j - 1)) / 2, w = v.distance;
      final most = math.min(j <= 0 ? d : (p(j) - p(j - 1)).distance, j >= n ? d : (p(j + 1) - p(j)).distance);
      return w < 1e-9 || most < 1e-9 ? Offset.zero : v / w * math.min(w, most);
    }

    final m = lean(k), q = lean(k + 1), x2 = x * x, x3 = x2 * x;
    return a * (2 * x3 - 3 * x2 + 1) + m * (x3 - 2 * x2 + x) + b * (3 * x2 - 2 * x3) + q * (x3 - x2);
  }

  /// How many minutes a stretch of a part takes; longer stretches take longer.
  double minutes(int i, double from, double to) {
    final s = way.legs[i].stops;
    double km(int k) => math.max(.25, (plan[s[k + 1]] - plan[s[k]]).distance);
    var all = 0.0, some = 0.0;
    for (var k = 0; k < s.length - 1; k++) {
      final d = km(k);
      all += d;
      some += d * (math.min(to, k + 1.0) - math.max(from, k.toDouble())).clamp(0.0, 1.0);
    }
    return way.legs[i].minutes * some / all;
  }

  /// Where a train is [m] minutes after [u]; never further than the station
  /// where one gets out.
  double later(int i, double u, double m) {
    final n = stops(i) - 1.0;
    var x = u, left = m;
    while (left > 0 && x < n) {
      final next = math.min(n, x.floorToDouble() + 1), t = minutes(i, x, next);
      if (t > left) return x + (next - x) * left / t;
      left -= t;
      x = next;
    }
    return x;
  }

  /// The place on the way closest to a position from the satellites, on this
  /// part or the next one, and how many kilometres away it is.
  (RideSpot, double) closest(LatLon p, {int from = 0, int? to}) {
    final q = onPlan(city, p);
    var best = RideSpot(from, 0), far = double.infinity;
    for (var i = from; i <= math.min(to ?? way.legs.length - 1, way.legs.length - 1); i++) {
      for (var k = 0; k <= (stops(i) - 1) * 12; k++) {
        final d = (spot(i, k / 12) - q).distance;
        if (d < far - 1e-9) (best, far) = (RideSpot(i, k / 12), d);
      }
    }
    return (best, far);
  }
}

/// Somebody on the way in real life. The position comes from the satellites
/// where they can be received; under the ground it is worked out from the
/// usual time between stations, until "I am here" puts it right.
class Company {
  final Ride ride;
  int leg = 0;
  double u = 0;

  /// Whether the train of this part has left.
  bool rolling = false, arrived = false;

  /// When a position was last received, and when the place was last moved on.
  DateTime? seen;
  DateTime _last;
  Company(this.ride, DateTime now) : _last = now;

  int get _n => ride.stops(leg) - 1;
  bool get walking => ride.leg(leg).line == null;

  /// The next station, as a number in this part.
  int get next => math.min(_n, u.floor() + 1);

  /// How many more stations until one gets out.
  int get left => math.max(0, _n - (u + .08).floor());

  bool estimated(DateTime now) => rolling && (seen == null || now.difference(seen!).inSeconds > 25);

  /// The train left, or the walk began.
  void leave(DateTime now) {
    rolling = true;
    _last = now;
  }

  void tick(DateTime now) {
    final m = now.difference(_last).inMilliseconds / 60000;
    _last = now;
    if (!rolling || arrived || !estimated(now)) return;
    // The clock alone never says that somebody got out: it waits just before.
    u = math.min(ride.later(leg, u, m), _n - .1).clamp(u, _n.toDouble());
  }

  /// "I am at the next station."
  void here(DateTime now) {
    u = next.toDouble();
    rolling = true;
    _last = now;
    if (u >= _n) out(now);
  }

  /// One is out of the train, or at the end of the walk.
  void out(DateTime now) {
    _last = now;
    if (leg == ride.way.legs.length - 1) {
      u = _n.toDouble();
      arrived = true;
      rolling = false;
    } else {
      leg++;
      u = 0;
      rolling = false;
    }
  }

  /// A position from the satellites. Returns whether it lies on the way.
  bool fix(LatLon p, DateTime now) {
    final (s, km) = ride.closest(p, from: leg, to: leg + 1);
    // Between far stations the track is not a straight line.
    if (km > (ride.leg(s.leg).line?.far ?? false ? 14 : .35) || arrived) return false;
    // A jump back of more than a station is an echo between houses.
    if (s.leg == leg && s.u < u - 1.2) return true;
    final n = ride.stops(s.leg) - 1;
    if (s.leg > leg && s.u < .3) {
      // At the station of the change: still this part until one leaves it.
      if (rolling && _n - u < 1.2) out(now);
      seen = _last = now;
      return true;
    }
    if (s.leg == leg && !rolling && s.u < .3) {
      seen = now;
      return true;
    }
    leg = s.leg;
    u = s.u;
    rolling = true;
    seen = _last = now;
    if (n - u < .06) out(now);
    return true;
  }
}
