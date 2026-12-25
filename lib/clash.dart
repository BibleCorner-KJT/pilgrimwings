// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'screens/timeline.dart';
import 'screens/trips.dart';
import 'store.dart';

enum Clash {
  /// The same flight entered twice.
  same,

  /// Two flights that one person cannot both take.
  both,
}

/// The earliest and latest moment at which somebody sits in this plane.
(DateTime, DateTime)? _aboard(Trip t) {
  final a = departure(t), b = landingOf(t);
  return a == null || b == null || !b.isAfter(a) ? null : (a, b);
}

/// Whether two entries of one traveller are the same flight, or cannot both
/// be true: nobody is in two places at once.
Clash? clashOf(Trip a, Trip b) {
  if (a.who != b.who) return null;
  final sameWay = a.from == b.from && a.to == b.to;
  if (sameWay && a.day == b.day) {
    // One plane is often sold under the numbers of several airlines.
    if (a.callsign == b.callsign || a.callsign.isEmpty || b.callsign.isEmpty) return Clash.same;
    if (a.dep.isNotEmpty && a.dep == b.dep) return Clash.same;
  }
  final x = _aboard(a), y = _aboard(b);
  // One goes on where the other ends; an arrival that is only worked out
  // from the distance is not exact enough to call that impossible.
  if (x != null && y != null) {
    if (a.to == b.from && a.arr.isEmpty && x.$1.isBefore(y.$1)) return null;
    if (b.to == a.from && b.arr.isEmpty && y.$1.isBefore(x.$1)) return null;
  }
  if (x != null && y != null) return x.$1.isBefore(y.$2) && y.$1.isBefore(x.$2) ? Clash.both : null;
  // Without times: twice out of one airport, or twice into one, on one day.
  return a.day == b.day && (a.from == b.from || a.to == b.to) ? Clash.both : null;
}

/// Two entries of one flight made into one: nothing that is known gets lost.
Trip joinTrips(Trip a, Trip b) {
  final (m, o) = a.callsign.isEmpty && b.callsign.isNotEmpty ? (b, a) : (a, b);
  String f(String x, String y) => x.isEmpty ? y : x;
  return m.copy(dep: f(m.dep, o.dep), arr: f(m.arr, o.arr), gate: f(m.gate, o.gate), gateIn: f(m.gateIn, o.gateIn),
      seat: f(m.seat, o.seat), ref: f(m.ref, o.ref), home: m.home ?? o.home);
}

/// Everything that does not add up in a list, each pair once.
List<(Trip, Trip, Clash)> clashes(List<Trip> l) {
  final s = [...l]..sort((a, b) => '${a.day}${a.dep}'.compareTo('${b.day}${b.dep}'));
  final out = <(Trip, Trip, Clash)>[];
  for (var i = 0; i < s.length; i++) {
    for (var j = i + 1; j < s.length; j++) {
      // Two days later nobody is still in the air.
      if (DateTime.parse(s[j].day).difference(DateTime.parse(s[i].day)).inDays > 2) break;
      if (clashOf(s[i], s[j]) case final c?) out.add((s[i], s[j], c));
    }
  }
  return out;
}

/// Sorts new flights into what is already there: [add] can be saved, with
/// doubles joined to the entry they belong to ([drop] is replaced by it), and
/// [against] cannot be true together with another flight.
({List<Trip> add, List<Trip> drop, int doubles, List<(Trip, Trip)> against}) fitIn(List<Trip> fresh, List<Trip> have) {
  final add = <Trip>[], drop = <Trip>[], against = <(Trip, Trip)>[];
  var doubles = 0;
  for (var t in fresh) {
    for (final h in have) {
      if (clashOf(t, h) == Clash.same && !drop.contains(h)) {
        t = joinTrips(t, h);
        drop.add(h);
        doubles++;
      }
    }
    final twin = add.indexWhere((x) => clashOf(x, t) == Clash.same);
    if (twin >= 0) {
      add[twin] = joinTrips(add[twin], t);
      doubles++;
      continue;
    }
    for (final h in [...add, ...have]) {
      if (!drop.contains(h) && clashOf(t, h) == Clash.both) against.add((t, h));
    }
    add.add(t);
  }
  return (add: add, drop: drop, doubles: doubles, against: against);
}
