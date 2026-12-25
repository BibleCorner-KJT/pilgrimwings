// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../app.dart';
import '../geo.dart';
import '../ground.dart';
import '../live.dart';
import '../map_view.dart';
import '../store.dart';
import '../widgets.dart';
import '../world.dart';
import 'gate.dart';
import 'lists.dart';
import 'trips.dart';

/// Minutes from the gate until people leave the plane, and before departure
/// when the door to the plane usually closes.
const leavePlane = 10, doorCloses = 15;

/// The arrival on the ticket; the day follows from the length of the flight.
DateTime? arrival(Trip t) {
  final a = offline.airport(t.from), b = offline.airport(t.to), d = departure(t);
  if (a == null || b == null || d == null || t.arr.isEmpty) return null;
  final air = Duration(minutes: (distanceKm(a.at, b.at) / 800 * 60 + 30).round());
  return ticketTime(b, t.arr, d.add(air));
}

/// Pairs of coming flights of the same traveller where one continues where
/// the other ends, within a day.
List<(Trip, Trip)> connectionsOf(Iterable<Trip> trips) {
  final l = [for (final t in trips) if (departure(t) != null) t]
    ..sort((a, b) => departure(a)!.compareTo(departure(b)!));
  return [
    for (final (i, a) in l.indexed)
      for (final b in l.skip(i + 1))
        if (a.to == b.from && a.who == b.who)
          if (departure(b)!.difference(arrival(a) ?? departure(a)!).inMinutes case final m
              when m > -120 && m < 24 * 60)
            (a, b)
  ];
}

/// Time between leaving one plane and the closing door of the next.
class Change {
  final Trip a, b;
  final Duration? time;

  /// Worked out from the live position of the first flight, not the ticket.
  final bool isLive;
  const Change(this.a, this.b, this.time, this.isLive);

  static Change of(Trip a, Trip b, DateTime now, {Aircraft? plane}) {
    var at = arrival(a);
    var isLive = false;
    if (plane != null && !plane.onGround) {
      final r = live.routeOf(plane);
      final left = r != null && r.to.icao == a.to ? r.timeLeft(plane, plane.atTime(now)) : null;
      if (left != null) {
        at = now.add(left + const Duration(minutes: 8));
        isLive = true;
      }
    }
    final d = departure(b);
    return Change(
        a,
        b,
        at == null || d == null
            ? null
            : d.difference(at) - const Duration(minutes: leavePlane + doorCloses),
        isLive);
  }

  String get text => time == null
      ? tr('Add the arrival time on your ticket')
      : time!.isNegative
          ? tr('Not enough time')
          : tr('You have {0}', [leftText(time!)]);
}

/// In plain words, with [walk] minutes on foot.
String changeAdvice(int minutes, int? walk) {
  final spare = minutes - (walk ?? 15);
  if (minutes <= 0) return tr('The next flight probably closes before you are out. Tell the crew or the airline now.');
  if (spare < 0) return tr('Too short on foot. Tell the crew or the airline now.');
  if (spare < 15) return tr('Very tight. Go straight to the gate.');
  if (spare < 40) return tr('Enough, if there is no long queue. Do not wait.');
  return tr('Comfortable. Still check the screens for your gate.');
}

class ConnectionScreen extends StatelessWidget {
  final String first, second;
  const ConnectionScreen(this.first, this.second, {super.key});

  Trip? _trip(String k) {
    for (final t in store.trips) {
      if (t.key == k) return t;
    }
    return null;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([store, watcher, live]),
      builder: (context, _) {
        final a = _trip(first), b = _trip(second), port = a == null ? null : offline.airport(a.to);
        if (a == null || b == null || port == null) {
          return const Page2('Change of planes', [SizedBox.shrink()]);
        }
        final c = Change.of(a, b, DateTime.now(), plane: watcher.of(watcher.asFav(a)));
        final m = world.airMap(port.icao, () => mapRedraw.value++);
        final g = m == null ? null : findGates(m, a.gateIn), h = m == null ? null : findGates(m, b.gate);
        final both = g != null && h != null && g.isNotEmpty && h.isNotEmpty;
        final walk = both ? walkBetween(port, m!, g.first.$2, h.first.$2) : null;
        return Page2('Change of planes', [
          Text(tr('{0}, between {1} and {2}', [port.place, offline.flightLabel(a.callsign), offline.flightLabel(b.callsign)]),
              style: txt(16, c: pal.muted)),
          const SizedBox(height: 18),
          Text(c.text, style: figure(30)),
          if (c.time != null) ...[
            const SizedBox(height: 4),
            Text(
                tr('From the door of the plane until the next gate closes, {0}.', [c.isLive ? tr('by where your first flight is now') : tr('by your tickets')]),
                style: txt(15, c: pal.muted)),
          ],
          if (walk != null) ...[
            const SizedBox(height: 14),
            Text(tr('About {0} min on foot', [walk]), style: figure(22)),
          ],
          if (c.time != null) ...[
            const SizedBox(height: 14),
            Text(changeAdvice(c.time!.inMinutes, walk), style: txt(18, w: 700, c: pal.accent)),
          ],
          const SizedBox(height: 18),
          for (final (label, gate, on) in [
            (tr('You arrive at'), a.gateIn, () => go(GateScreen(port, gate: a.gateIn,
                keep: (s) => store.setTrip((_trip(first) ?? a).withGates(gateIn: s))))),
            (tr('You leave from'), b.gate, () => go(GateScreen(port, gate: b.gate, from: a.gateIn,
                keep: (s) => store.setTrip((_trip(second) ?? b).withGates(gate: s))))),
          ])
            InkWell(
                onTap: on,
                child: Container(
                    constraints: const BoxConstraints(minHeight: 60),
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
                    child: Row(children: [
                      Icon(Icons.door_front_door_outlined, color: pal.accent),
                      const SizedBox(width: 12),
                      Expanded(child: Text(label, style: txt(16))),
                      Text(gate.isEmpty ? tr('Choose the gate') : tr('Gate {0}', [gate]),
                          style: txt(16, w: 700, c: gate.isEmpty ? pal.muted : pal.ink)),
                    ]))),
          if (both) ...[
            const SizedBox(height: 14),
            BigButton('Show both gates on the map', () => showGround(port, [
                  MapPin(g.first.$2, tr('Gate {0}', [g.first.$1]), Icons.flight_land_rounded),
                  MapPin(h.first.$2, tr('Gate {0}', [h.first.$1]), Icons.flight_takeoff_rounded)
                ]), icon: Icons.map_outlined),
          ],
          const SizedBox(height: 16),
          Text(
              tr('An estimate. Passport control, security and a late gate change can add a lot of time. If both flights are on one ticket, the airline has to help you when you miss the second.'),
              style: txt(14, c: pal.muted)),
        ]);
      });
}

/// One line between two coming flights.
class ChangeRow extends StatelessWidget {
  final Trip a, b;
  const ChangeRow(this.a, this.b, {super.key});

  @override
  Widget build(BuildContext context) {
    final c = Change.of(a, b, DateTime.now(), plane: watcher.of(watcher.asFav(a)));
    return InkWell(
        onTap: () => go(ConnectionScreen(a.key, b.key)),
        child: Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: pal.raised, borderRadius: BorderRadius.circular(16)),
            child: Row(children: [
              Icon(Icons.transfer_within_a_station_rounded, color: pal.accent),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('Change in {0}', [offline.airport(a.to)?.place ?? a.to]), style: txt(16, w: 700)),
                Text(c.text, style: txt(15, c: pal.muted)),
              ])),
              Icon(Icons.chevron_right_rounded, color: pal.muted),
            ])));
  }
}
