// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app.dart';
import '../geo.dart';
import '../i18n.dart';
import '../live.dart';
import '../offline.dart';
import '../store.dart';
import '../widgets.dart';
import 'aloft.dart';
import 'lists.dart';
import 'map_screen.dart';
import 'onboard.dart';

/// One tap: a plane that is heard is shown on the map, a silent one where it
/// should be by now, and one that nobody hears by its number is looked for.
void locate(Favourite f, {Trip? trip}) {
  final a = watcher.of(f);
  if (a == null) {
    go(LocateScreen(f, trip: trip));
  } else if (Watcher.quiet(a, DateTime.now())) {
    go(OnboardScreen(plane: a));
  } else {
    showOnMap(a);
  }
}

/// Could [a] be the flight of [airline] from one place to the other, although it
/// calls itself something else? Many airlines use another number on the radio.
bool couldBe(Aircraft a, String airline, Airport from, Airport to) {
  if (a.onGround || airline.length < 3 || !a.callsign.startsWith(airline.substring(0, 3))) return false;
  if (live.routeOf(a) case final r? when r.sure) return r.from.icao == from.icao && r.to.icao == to.icao;
  final whole = distanceKm(from.at, to.at), d1 = distanceKm(from.at, a.at), d2 = distanceKm(a.at, to.at);
  if (d1 + d2 - whole > math.max(120, whole * .08)) return false;
  // Close to an airport every direction is normal; far from it only the right one.
  return d2 < 120 || a.track == null || turn(a.track!, bearing(a.at, to.at)) < 35;
}

bool _listed(Aircraft a, Airport from, Airport to) {
  final l = offline.routes.find(a.callsign), i = l.indexOf(from.icao);
  return i >= 0 && l.indexOf(to.icao) > i;
}

/// The names under which this airline flies this way on the radio, by the list
/// in the app, the one of the last time first.
List<String> radioNames(String flight, Airport from, Airport to) {
  if (flight.length < 4) return const [];
  final last = store.onRadio[flight];
  return {
    if (last != null) last,
    ...offline.routes.between(from.icao, to.icao, line: flight.substring(0, 3), limit: 80),
  }.where((x) => x != flight).toList();
}

/// The one plane of [l] that must be the flight: high and fast, of the same
/// airline, on the same way, within [reach] km of where it should be. When a
/// second one is not much farther away nobody can say, so there is none.
Aircraft? pickMine(Iterable<Aircraft> l, String flight, Airport from, Airport to, LatLon likely, double reach, DateTime now) {
  final c = [
    for (final a in l)
      if ((a.altFt ?? 0) > 20000 && (a.speedKt ?? 0) > 300 && now.difference(a.seen).inMinutes.abs() < 2 && couldBe(a, flight, from, to))
        (distanceKm(a.atTime(now), likely), a)
  ]..sort((x, y) => x.$1.compareTo(y.$1));
  // Those that are listed for exactly this way beat those that only fly like it.
  if (c.any((x) => _listed(x.$2, from, to))) c.removeWhere((x) => !_listed(x.$2, from, to));
  if (c.where((x) => x.$2.callsign == store.onRadio[flight]).firstOrNull case final x? when x.$1 < reach * 1.5) return x.$2;
  if (c.isEmpty || c.first.$1 > reach || c.length > 1 && c[1].$1 < math.max(150, c.first.$1 * 2.5)) return null;
  return c.first.$2;
}

/// Where to look along the way: circles of 250 sea miles, the likely place first.
List<LatLon> lookAlong(Airport from, Airport to, {LatLon? likely, int most = 6}) {
  const reach = 440.0;
  final km = distanceKm(from.at, to.at), n = math.max(1, (km / (reach * 1.8)).ceil());
  final g = greatCircle(from.at, to.at, steps: 200);
  final l = [for (var i = 0; i < n; i++) unproject(g[((i + .5) / n * (g.length - 1)).round()])];
  if (likely != null) {
    l.removeWhere((p) => distanceKm(p, likely) < reach * .6);
    l.sort((a, b) => distanceKm(a, likely).compareTo(distanceKm(b, likely)));
    l.insert(0, likely);
  }
  return l.length > most ? l.sublist(0, most) : l;
}

class LocateScreen extends StatefulWidget {
  final Favourite f;
  final Trip? trip;
  const LocateScreen(this.f, {super.key, this.trip});
  @override
  State<LocateScreen> createState() => _LocateScreenState();
}

class _LocateScreenState extends State<LocateScreen> {
  String step = '';
  bool busy = true;
  List<Aircraft> maybe = const [];
  Here? should;
  Airport? from, to;

  @override
  void initState() {
    super.initState();
    _look();
  }

  Future<void> _look() async {
    final f = widget.f, t = widget.trip, now = DateTime.now();
    final l = f.kind == FavKind.flight ? offline.routes.find(f.id) : const <String>[];
    from = offline.airport(t?.from ?? (l.length == 2 ? l.first : ''));
    to = offline.airport(t?.to ?? (l.length == 2 ? l.last : ''));
    if (t != null && airOf(t, now) == Air.air) should = placeOf(t, now);
    setState(() {
      busy = true;
      maybe = const [];
      step = tr('Asking for the flight by its number');
    });
    final a = f.kind == FavKind.flight ? await live.byCallsign(f.id) : await live.byReg(f.id);
    if (!mounted) return;
    if (a != null) {
      watcher.take(f, a);
      setState(() => busy = false);
      return;
    }
    final p = from, q = to;
    if (p != null && q != null && live.problem == null) {
      final seen = <String, Aircraft>{};
      for (final a in await live.byCallsigns(radioNames(f.id, p, q))) {
        if (couldBe(a, f.id, p, q)) seen[a.hex] = a;
      }
      final where = lookAlong(p, q, likely: should?.at);
      for (var i = 0; i < where.length && mounted && seen.isEmpty; i++) {
        setState(() => step = tr('Looking along the way: {0} of {1}', [i + 1, where.length]));
        for (final a in await live.around(where[i], 250)) {
          if (couldBe(a, f.id, p, q)) seen[a.hex] = a;
        }
        if (seen.isNotEmpty) break;
        await Future<void>.delayed(const Duration(milliseconds: 1200));
      }
      if (!mounted) return;
      maybe = seen.values.toList();
      if (should case final h?) maybe.sort((a, b) => distanceKm(a.at, h.at).compareTo(distanceKm(b.at, h.at)));
    }
    setState(() => busy = false);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([watcher, live]),
      builder: (context, _) {
        final f = widget.f, a = watcher.of(f), h = should;
        final name = f.kind == FavKind.flight ? offline.flightLabel(f.id) : f.id;
        return Page2(name, [
          if (from != null && to != null) Text(tr('{0} to {1}', [from!.place, to!.place]), style: txt(18, c: pal.muted)),
          const SizedBox(height: 14),
          if (busy) ...[
            Row(children: [const SizedBox.square(dimension: 24, child: CircularProgressIndicator(strokeWidth: 3)), const SizedBox(width: 14), Expanded(child: Text(step, style: txt(17)))]),
          ] else if (a != null) ...[
            Text(a.onGround ? tr('On the ground') : tr('In the air'), style: txt(23, w: 700, c: pal.accent)),
            const SizedBox(height: 14),
            BigButton('Show on the map', () => showOnMap(a), icon: Icons.map_outlined),
          ] else if (maybe.isNotEmpty) ...[
            Text(tr(maybe.length == 1 ? 'Probably this one' : 'One of these may be it'), style: txt(21, w: 700)),
            const SizedBox(height: 4),
            Text(tr('Nobody hears this number, but these planes of the same airline fly the same way. Airlines often use another number on the radio.'), style: txt(15, c: pal.muted)),
            const SizedBox(height: 8),
            for (final m in maybe.take(5))
              PlaneRow(m, onTap: () {
                watcher.guess(f, m);
                heard(m, DateTime.now());
                showOnMap(m);
              }),
          ] else ...[
            Text(live.problem != null ? tr('No internet, so nobody can say') : tr('Nobody hears it now'), style: txt(21, w: 700)),
            const SizedBox(height: 6),
            Text(tr('It is on the ground, over the sea or over land without receivers. The app keeps looking and shows it as soon as it is heard.'), style: txt(16, c: pal.muted)),
          ],
          if (!busy && a == null && h != null) ...[
            const SizedBox(height: 16),
            Text(tr('By the time it left it is in the air and should be about here:'), style: txt(16)),
            const SizedBox(height: 10),
            BigButton('Where it should be', () => go(OnboardScreen(trip: widget.trip)), quiet: true, icon: Icons.flight_rounded),
          ],
          if (!busy && a == null) ...[
            const SizedBox(height: 10),
            BigButton('Look again', _look, quiet: true, icon: Icons.refresh_rounded),
          ],
        ]);
      });
}
