// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';

import '../app.dart';
import '../geo.dart';
import '../i18n.dart';
import '../map_view.dart';
import '../people.dart';
import '../store.dart';
import '../widgets.dart';
import '../world.dart';
import 'passport.dart';
import 'spot.dart';
import 'trips.dart';

/// Sums over a list of flights.
class Flown {
  final int flights;
  final double km;
  final Duration time;
  final Set<String> airports, countries;
  final (Trip, double)? longest;
  const Flown(this.flights, this.km, this.time, this.airports, this.countries, this.longest);

  factory Flown.of(Iterable<Trip> l) {
    var n = 0, km = 0.0, min = 0;
    final ports = <String>{}, lands = <String>{};
    (Trip, double)? far;
    for (final t in l) {
      final a = offline.airport(t.from), b = offline.airport(t.to);
      if (a == null || b == null) continue;
      final d = distanceKm(a.at, b.at);
      n++;
      km += d;
      min += (d / 800 * 60 + 30).round();
      ports.addAll([a.icao, b.icao]);
      lands.addAll([a.country, b.country]);
      if (far == null || d > far.$2) far = (t, d);
    }
    return Flown(n, km, Duration(minutes: min), ports, lands, far);
  }
}

class HistoryView extends StatefulWidget {
  const HistoryView({super.key});
  @override
  State<HistoryView> createState() => _HistoryViewState();
}

class _HistoryViewState extends State<HistoryView> {
  final cam = MapCamera(const LatLon(30, 15), 2);
  final extra = ValueNotifier<MapExtra?>(null);
  int _n = -1;

  @override
  void dispose() {
    extra.dispose();
    super.dispose();
  }

  void _draw(List<Trip> l) {
    final lines = <String, List<Offset>>{};
    final dots = <Offset>{};
    for (final t in l) {
      final a = offline.airport(t.from), b = offline.airport(t.to);
      if (a == null || b == null) continue;
      dots.addAll([a.pos, b.pos]);
      final k = ([a.icao, b.icao]..sort()).join();
      lines[k] ??= greatCircle(a.at, b.at);
    }
    extra.value = MapExtra(const [], lines: lines.values.toList(), dots: dots.toList());
    cam.fit([for (final x in lines.values) ...x], closest: 7, side: 30);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final all = flown(DateTime.now())..sort((a, b) => '${b.day}${b.dep}'.compareTo('${a.day}${a.dep}'));
        final mine = [for (final t in all) if (t.who.isEmpty) t];
        final s = Flown.of(mine);
        if (_n != mine.length) {
          _n = mine.length;
          WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _draw(mine); });
        }
        final laps = s.km / 40075;
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(tr('Travel map and flights'), style: txt(16, c: pal.muted)),
          const SizedBox(height: 12),
          if (all.isEmpty)
            Text(tr('Your coming flights move here when they are over. You can also add flights from the past.'),
                style: txt(17, c: pal.muted)),
          if (mine.isNotEmpty) ...[
            ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: SizedBox(height: 260, child: SmallMap(cam, tr('My history'), extra: extra, only: true))),
            const SizedBox(height: 16),
            Stats([
              (tr('Flights'), '${s.flights}'),
              (tr('Distance'), distText(s.km)),
              (tr('In the air'), '${s.time.inHours} h'),
            ]),
            const SizedBox(height: 12),
            Stats([
              (tr('Countries'), '${s.countries.length}'),
              (tr('Airports'), '${s.airports.length}'),
              (tr('Around the earth'), laps < 10 ? tr('{0} times', [laps.toStringAsFixed(1)]) : tr('{0} times', [laps.round()])),
            ]),
            const SizedBox(height: 14),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final c in s.countries)
                if (world.countryCode(c) case final f?) Flag(f, width: 32),
            ]),
            if (s.longest case final l?)
              Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Text(
                      tr('Longest: {0} to {1}, {2}', [offline.airport(l.$1.from)!.place, offline.airport(l.$1.to)!.place, distText(l.$2)]),
                      style: txt(16, w: 600))),
          ],
          const SizedBox(height: 16),
          BigButton('My passport', () => go(const PassportScreen()), quiet: true, icon: Icons.import_contacts_rounded),
          if (all.isNotEmpty) const Heading('All flights'),
          for (final (t, people) in together(all).reversed)
            InkWell(
                onTap: () => go(TripEdit(trip: t, past: store.past.any((x) => x.key == t.key))),
                child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
                    child: Row(children: [
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(tr('{0} to {1}', [offline.airport(t.from)?.place ?? t.from, offline.airport(t.to)?.place ?? t.to]),
                            style: txt(16, w: 700)),
                        Text(
                            [whoText(people), offline.flightLabel(t.callsign), dayText(DateTime.parse(t.day))]
                                .where((s) => s.isNotEmpty)
                                .join(', '),
                            style: txt(14, c: pal.muted)),
                      ])),
                      if (world.countryCode(offline.airport(t.to)?.country) case final c?) Flag(c, width: 32),
                      TripStar([t], () => go(TripEdit(trip: t, past: store.past.any((x) => x.key == t.key)))),
                      TripMenu(t, people, past: store.past.any((x) => x.key == t.key)),
                    ]))),
          const SizedBox(height: 16),
          BigButton('Add a flight you took', () => addTrip(context, past: true), icon: Icons.add_rounded),
          const SizedBox(height: 16),
          Text(
              tr('Kept encrypted on this device and in your own backups, and on your other devices if you use My devices. Times in the air are worked out from the distance.'),
              style: txt(14, c: pal.muted)),
        ]);
      });
}
