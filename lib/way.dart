// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:ui' show Offset;

import 'geo.dart';
import 'i18n.dart';
import 'map_view.dart';
import 'screens/aloft.dart';
import 'screens/map_screen.dart';
import 'app.dart';
import 'store.dart';

/// The way one has really flown: places from the satellites of the phone and
/// from the plane, kept only on this device. What lies between two places that
/// are far apart is a guess, and is drawn as one.
class MyWay {
  static const gap = 15 * 60, most = 700;

  static List<List<num>> _raw(Trip t) => store.ways[t.key] ?? const [];
  static int count(Trip t) => _raw(t).length;

  /// Notes a place; true when it was taken. Saved with the trip some time later.
  static bool add(Trip t, LatLon p, DateTime now) {
    if (t.who.isNotEmpty) return false;
    final l = store.ways[t.key] ??= [], s = now.millisecondsSinceEpoch ~/ 1000;
    if (l.isNotEmpty) {
      final o = l.last, km = distanceKm(LatLon(o[0].toDouble(), o[1].toDouble()), p), sec = s - o[2];
      // Once a minute is enough, and no plane jumps: then the signal is disturbed.
      if (sec < 60 || km < 2 || km / sec * 3600 > 1500) return false;
    }
    double r(double v) => (v * 1e4).round() / 1e4;
    l.add([r(p.lat), r(p.lon), s]);
    // A very long way loses every second place, never its ends.
    if (l.length > most) store.ways[t.key] = [for (final (i, x) in l.indexed) if (i.isEven || i == l.length - 1) x];
    // Of flights that were deleted nothing stays behind.
    final keys = {for (final x in [...store.trips, ...store.past, ...store.called]) x.key, t.key};
    store.ways.removeWhere((k, _) => !keys.contains(k));
    return true;
  }

  /// What was found while the screen was off: [[trip, [lat, lon, second, km/h, m]], ...].
  static bool take(String found, DateTime now) {
    final Object? j;
    try {
      j = jsonDecode(found);
    } catch (_) {
      return false;
    }
    if (j is! List) return false;
    var any = false;
    (Trip, LatLon, DateTime, double?, double?)? newest;
    for (final x in j) {
      if (x case [final String key, [final num a, final num b, final num s, final Object? v, final Object? m]] when a.abs() <= 90 && b.abs() <= 180) {
        final at = DateTime.fromMillisecondsSinceEpoch(s.toInt() * 1000), p = LatLon(a.toDouble(), b.toDouble());
        final t = [...store.trips, ...store.past].where((t) => t.key == key && t.who.isEmpty).firstOrNull;
        if (t == null || at.isAfter(now.add(const Duration(minutes: 5)))) continue;
        final kmh = v is num ? v.toDouble() : null, high = m is num ? m.toDouble() : null;
        if (readPlace(t, p, altM: high, kmh: kmh) != Air.air) continue;
        any = add(t, p, at) || any;
        newest = (t, p, at, kmh, high);
      }
    }
    if (newest case (final t, final p, final at, final kmh, _) when store.trips.contains(t) && t.landed == 0 && at.millisecondsSinceEpoch ~/ 1000 > t.fixAt) {
      seenAt(t, Air.air, p, at, kmh: kmh);
    }
    if (any) store.change(() {});
    return any;
  }

  static (String, List<List<Offset>>, List<List<Offset>>) _last = ('', const [], const []);

  /// What is sure, and what is guessed between: from the airport to the first
  /// place, over each gap, and to [here] or to the goal after the landing.
  static (List<List<Offset>>, List<List<Offset>>) lines(Trip t, {LatLon? here, DateTime? now}) {
    final l = _raw(t), at = here == null ? '' : '${here.lat.toStringAsFixed(2)},${here.lon.toStringAsFixed(2)}';
    final k = '${t.key}|${l.length}|${t.landed}|$at';
    if (_last.$1 == k) return (_last.$2, _last.$3);
    final sure = <List<Offset>>[], guess = <List<Offset>>[];
    final from = offline.airport(t.from), to = offline.airport(t.to);
    if (l.isNotEmpty) {
      LatLon p(List<num> x) => LatLon(x[0].toDouble(), x[1].toDouble());
      void put(LatLon a, LatLon b, bool real) {
        final g = greatCircle(a, b, steps: (distanceKm(a, b) / 80).ceil().clamp(1, 90));
        if (real && sure.isNotEmpty && sure.last.isNotEmpty) {
          // One long line, also over the edge of the map.
          final by = (sure.last.last.dx - g.first.dx).roundToDouble();
          sure.last.addAll([for (final o in g.skip(1)) o.translate(by, 0)]);
        } else {
          (real ? sure : guess).add([...g]);
        }
      }

      void next() => sure.isEmpty || sure.last.isEmpty ? null : sure.add([]);
      if (from != null) distanceKm(from.at, p(l.first)) < 60 ? put(from.at, p(l.first), true) : put(from.at, p(l.first), false);
      for (var i = 1; i < l.length; i++) {
        final a = p(l[i - 1]), b = p(l[i]), real = l[i][2] - l[i - 1][2] <= gap || distanceKm(a, b) < 60;
        if (!real) next();
        put(a, b, real);
      }
      final end = here ?? (t.landed > 0 || now == null ? to?.at : null);
      if (end != null && distanceKm(p(l.last), end) > .5) {
        final real = distanceKm(p(l.last), end) < 60;
        if (!real) next();
        put(p(l.last), end, real);
      }
      sure.removeWhere((x) => x.length < 2);
    }
    _last = (k, sure, guess);
    return (sure, guess);
  }

  /// The whole flight on the large map.
  static void show(Trip t) {
    final (sure, guess) = lines(t);
    final a = offline.airport(t.from), b = offline.airport(t.to);
    selected.value = null;
    chosenAirport.value = null;
    following.value = false;
    tab.value = 0;
    goHome();
    mainCamera.coveredBelow = 0;
    mapExtra.value = MapExtra(const [], lines: sure, guess: guess, named: [
      if (a != null) (a.pos, a.place),
      if (b != null) (b.pos, b.place),
    ]);
    say(tr('The line is where you really were. Dots: nobody heard the plane there.'));
    final pts = [for (final l in [...sure, ...guess]) ...l];
    // Over the edge of the map the parts are laid beside each other first.
    mainCamera.fit([for (final p in pts) p.translate((pts.first.dx - p.dx).roundToDouble(), 0)], side: 70);
  }
}
