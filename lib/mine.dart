// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'app.dart';
import 'i18n.dart';
import 'live.dart';
import 'me.dart';
import 'offline.dart' show Airport;
import 'screens/aloft.dart';
import 'screens/lists.dart';
import 'screens/onboard.dart' show Here;
import 'screens/timeline.dart';
import 'screens/trips.dart';
import 'store.dart' show Trip;

/// The planes of one's own trips, to be pointed out on the map.
class Mine {
  static DateTime _at = DateTime(2000);
  static List<Trip>? _of;
  static Map<String, Trip> _calls = const {}, _hexes = const {};

  static void _look(DateTime now) {
    if (identical(_of, store.trips) && now.difference(_at).inSeconds.abs() < 10) return;
    _at = now;
    _of = store.trips;
    _calls = {};
    _hexes = {};
    // One's own flight wins over the same flight of somebody else.
    for (final t in [for (final t in store.trips) if (t.who.isNotEmpty) t, for (final t in store.trips) if (t.who.isEmpty) t]) {
      if (t.callsign.isEmpty || !activeTrip(t, now) || phaseOf(t, now) == Phase.over) continue;
      _calls[t.callsign] = t;
      if (watcher.of(watcher.asFav(t))?.hex case final h?) _hexes[h] = t;
    }
    // One's own plane that nobody hears is shown where it stands, or where it
    // should be by now.
    final seen = {for (final a in live.planes.values) if (of(a) case final t?) t.key};
    _ghosts = [
      for (final t in store.trips)
        if (t.who.isEmpty && !seen.contains(t.key) && const {Phase.airport, Phase.air}.contains(phaseOf(t, now)))
          if ((phaseOf(t, now) == Phase.air && me.inAir ? MyFix.fresh(now) : null) ?? placeOf(t, now) case final h?) (t, h)
    ];
  }

  static List<(Trip, Here)> _ghosts = const [];
  static List<(Trip, Here)> get ghosts {
    _look(DateTime.now());
    return _ghosts;
  }

  static Trip? of(Aircraft a) {
    final now = DateTime.now();
    _look(now);
    final t = _calls[a.callsign] ?? _hexes[a.hex];
    if (t == null) return null;
    // The same number flies every day: one that is up before mine leaves is
    // the flight of yesterday.
    final d = departure(t);
    if (d == null || !a.onGround && now.isBefore(d.subtract(const Duration(minutes: 30)))) return null;
    final r = live.routeOf(a);
    return r == null || r.to.icao == t.to || r.from.icao == t.from ? t : null;
  }

  static String label(Trip t, {bool ground = false, Aircraft? by}) {
    final n = offline.flightLabel(t.callsign), s = t.who.isEmpty ? '${tr('My flight')} $n' : '${t.who}: $n';
    if (by != null && !ground && watcher.isPlane(t, by)) return '$s, ${tr('probably')}';
    return ground ? '$s, ${tr('on the ground')}' : s;
  }

  static Airport? goal(Trip t) => offline.airport(t.to);
}
