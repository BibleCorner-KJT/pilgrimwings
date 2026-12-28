// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'geo.dart';
import 'offline.dart';
import 'store.dart';
import 'screens/connect.dart';
import 'screens/timeline.dart';
import 'screens/trips.dart';
import 'app.dart';

/// The nearest airport, whose clock is also that of a station.
Airport portNear(LatLon p) {
  var best = offline.airports.first;
  var far = double.infinity;
  for (final a in offline.airports) {
    if ((a.at.lat - p.lat).abs() > 3) continue;
    final d = distanceKm(a.at, p);
    if (d < far) (best, far) = (a, d);
  }
  return best;
}

final Map<String, Airport> _ports = {};
Airport _port(LatLon p) => _ports['${p.lat},${p.lon}'] ??= portNear(p);
Airport railFrom(Rail r) => _port(LatLon(r.lat, r.lon));
Airport railTo(Rail r) => _port(LatLon(r.lat2, r.lon2));

DateTime? railLeaves(Rail r) => airportMoment(railFrom(r), r.day, r.dep);

/// The arrival on the ticket; after midnight it is the next day. Without a
/// time it is worked out from the distance.
DateTime? railArrives(Rail r) {
  final d = railLeaves(r);
  if (d == null) return null;
  final km = distanceKm(LatLon(r.lat, r.lon), LatLon(r.lat2, r.lon2));
  if (r.arr.isEmpty) return d.add(Duration(minutes: (km / 90 * 60 + 15).round()));
  for (final n in const [0, 1, 2]) {
    final day = DateTime.parse(r.day).add(Duration(days: n));
    final at = airportMoment(railTo(r), '${day.year}-${'${day.month}'.padLeft(2, '0')}-${'${day.day}'.padLeft(2, '0')}', r.arr);
    if (at != null && at.isAfter(d)) return at;
  }
  return null;
}

/// Whether a train is over.
bool railOver(Rail r, DateTime now) => railArrives(r)?.add(const Duration(hours: 3)).isBefore(now) ?? false;

/// The trains of a journey: of the same traveller, at about the same time, and
/// joined to it by a place. One train can lead to the next.
List<Rail> railsOf(List<Trip> l) {
  if (l.isEmpty) return const [];
  final start = departure(l.first), end = landingOf(l.last);
  if (start == null || end == null) return const [];
  final places = <LatLon>[
    for (final t in l) ...[if (offline.airport(t.from) case final a?) a.at, if (offline.airport(t.to) case final a?) a.at]
  ];
  final who = {for (final t in l) t.who};
  final open = [
    for (final r in store.rails)
      if (r.who.isEmpty || who.contains(r.who))
        if (railLeaves(r) case final d? when d.isAfter(start.subtract(const Duration(hours: 30))) && d.isBefore(end.add(const Duration(hours: 30)))) r
  ];
  final out = <Rail>[];
  for (var more = true; more;) {
    more = false;
    for (final r in [...open]) {
      final a = LatLon(r.lat, r.lon), b = LatLon(r.lat2, r.lon2);
      if (!places.any((p) => distanceKm(p, a) < 130 || distanceKm(p, b) < 130)) continue;
      open.remove(r);
      out.add(r);
      places.addAll([a, b]);
      more = true;
    }
  }
  return out..sort((a, b) => railLeaves(a)!.compareTo(railLeaves(b)!));
}

/// What comes after a train or before it in the same journey, and how long
/// there is to change.
({Trip? flight, Rail? rail, Duration time, bool after})? nextAfterRail(Rail r, List<Trip> l, List<Rail> rails) {
  final at = railArrives(r);
  if (at == null) return null;
  ({Trip? flight, Rail? rail, Duration time, bool after})? best;
  void look(DateTime? d, {Trip? flight, Rail? rail}) {
    if (d == null || d.isBefore(at.subtract(const Duration(minutes: 90)))) return;
    final t = d.difference(at);
    if (t.inHours > 24 || best != null && best!.time <= t) return;
    best = (flight: flight, rail: rail, time: t, after: true);
  }

  for (final t in l) {
    final d = departure(t), own = railLeaves(r);
    if (d != null && own != null && d.isAfter(own)) look(d, flight: t);
  }
  for (final x in rails) {
    final d = railLeaves(x), own = railLeaves(r);
    if (x.key != r.key && d != null && own != null && d.isAfter(own)) look(d, rail: x);
  }
  return best;
}

/// The flight that lands just before a train leaves, and the time between.
(Trip, Duration)? flightBefore(Rail r, List<Trip> l) {
  final d = railLeaves(r);
  if (d == null) return null;
  (Trip, Duration)? best;
  for (final t in l) {
    final a = arrival(t) ?? landingOf(t), o = departure(t);
    if (a == null || o == null || o.isAfter(d)) continue;
    final m = d.difference(a);
    if (m.inHours > 24 || best != null && best.$2 <= m) continue;
    best = (t, m);
  }
  return best;
}
