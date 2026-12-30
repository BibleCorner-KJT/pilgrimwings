// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';

import 'metro.dart';
import 'rail.dart';
import '../rail.dart';
import '../app.dart';
import '../feasts.dart';
import '../geo.dart';
import '../i18n.dart';
import '../offline.dart';
import '../people.dart';
import '../store.dart';
import '../widgets.dart';
import '../world.dart';
import 'airport.dart';
import 'aloft.dart';
import 'churches.dart';
import 'city.dart';
import 'connect.dart';
import 'family.dart';
import 'gate.dart';
import 'lists.dart';
import 'official.dart';
import 'onboard.dart';
import 'people.dart';
import 'pilgrim.dart';
import 'road.dart';
import 'share.dart';
import 'trips.dart';
import 'way.dart';

/// Where a traveller is in a journey, by the clock.
enum Phase { before, soon, airport, air, arrived, over }

bool isAbroad(Trip t) => offline.airport(t.from)?.country != offline.airport(t.to)?.country;

/// Between the countries of the Schengen area nobody looks at the passport.
const _schengen = {
  'AT', 'BE', 'BG', 'CH', 'CZ', 'DE', 'DK', 'EE', 'ES', 'FI', 'FR', 'GR', 'HR', 'HU', 'IS', 'IT', 'LI', 'LT', 'LU', 'LV', 'MT', 'NL', 'NO', 'PL', 'PT', 'RO', 'SE', 'SI', 'SK' //
};
bool passportBetween(Trip t) =>
    isAbroad(t) && !(_schengen.contains(offline.airport(t.from)?.country) && _schengen.contains(offline.airport(t.to)?.country));

/// How long before departure to be at the airport: as chosen for this flight,
/// or for all, or as most airlines advise.
int leadMinutes(Trip t) => switch (t.lead ?? store.lead) { > 0 && final n => n, _ => usualLead(t) };
int usualLead(Trip t) => isAbroad(t) ? 180 : 120;

/// The way to the airport with the safety margin; null if it is not set.
int? roadMinutes(Trip t) => t.home == null ? null : t.home! + store.margin;

double distanceOf(Trip t) {
  final a = offline.airport(t.from), b = offline.airport(t.to);
  return a == null || b == null ? 0 : distanceKm(a.at, b.at);
}

/// The landing on the ticket, or worked out from the distance.
DateTime? landingOf(Trip t) {
  final d = departure(t), a = offline.airport(t.from), b = offline.airport(t.to);
  if (d == null || a == null || b == null) return null;
  // Seen beats said, and said beats planned.
  if (t.landed > 0) return DateTime.fromMillisecondsSinceEpoch(t.landed * 1000);
  if (t.off > 0 && t.due > 0) return DateTime.fromMillisecondsSinceEpoch(t.due * 1000);
  return (arrival(t) ?? d.add(airTime(distanceOf(t)) + const Duration(minutes: 20))).add(shiftOf(t));
}

Phase phaseOf(Trip t, DateTime now) {
  final d = departure(t), l = landingOf(t);
  if (d == null || l == null) return Phase.before;
  if (now.isAfter(l.add(const Duration(hours: 3)))) return Phase.over;
  switch (airOf(t, now)) {
    case Air.landed:
      return Phase.arrived;
    case Air.air:
      return Phase.air;
    default:
  }
  if (now.isAfter(d.subtract(Duration(minutes: leadMinutes(t) + 15)))) return Phase.airport;
  if (now.isAfter(d.subtract(const Duration(hours: 36)))) return Phase.soon;
  return Phase.before;
}

/// The flights that belong to one journey, in order.
List<Trip> journeyOf(Trip t) {
  // Legs that are over stay part of the journey until all of it is.
  final pairs = connectionsOf([...store.past, ...store.trips]);
  final out = [t];
  for (var more = true; more && out.length < 12;) {
    more = false;
    for (final (a, b) in pairs) {
      if (a.key == out.last.key && !out.any((x) => x.key == b.key)) {
        out.add(b);
        more = true;
      } else if (b.key == out.first.key && !out.any((x) => x.key == a.key)) {
        out.insert(0, a);
        more = true;
      }
    }
  }
  return out;
}

/// The journey that matters now: one that is under way, or else the next.
/// The person's own flights come before those of others.
Trip? nextTrip(DateTime now) {
  Trip? best;
  int rank(Trip t) => (phaseOf(t, now).index >= Phase.airport.index ? 0 : 2) + (t.who.isEmpty ? 0 : 1);
  for (final t in store.trips) {
    if (departure(t) == null || phaseOf(t, now) == Phase.over) continue;
    if (best == null ||
        rank(t) < rank(best) ||
        rank(t) == rank(best) && departure(t)!.isBefore(departure(best)!)) {
      best = t;
    }
  }
  return best;
}

class Moment {
  final DateTime at;
  final Airport place;
  final String title, note;
  final IconData icon;

  /// From the ticket or seen live; otherwise a rule of thumb.
  final bool certain;
  final Widget Function()? page;

  /// The stretch of the journey it belongs to.
  final String part;
  final IconData partIcon;

  /// The step whose line is shown under it.
  final String way;
  const Moment(this.at, this.place, this.title, this.icon,
      {this.way = '', this.note = '', this.certain = false, this.page, this.part = '', this.partIcon = Icons.flight_rounded});
}

/// Every step of a journey from home to the last airport.
List<Moment> momentsOf(List<Trip> l, DateTime now) {
  final out = <Moment>[];
  for (final (i, t) in l.indexed) {
    final a = offline.airport(t.from), b = offline.airport(t.to), d = departure(t);
    var land = landingOf(t);
    if (a == null || b == null || d == null || land == null) continue;
    DateTime before(int m) => d.subtract(Duration(minutes: m));
    final name = offline.flightLabel(t.callsign), abroad = isAbroad(t), plane = watcher.of(watcher.asFav(t));
    final toPort = tr('To {0}', [a.shortName]), flight = '$name  ${a.code} – ${b.code}';
    if (i == 0) {
      final lead = leadMinutes(t);
      if (t.home != null) {
        out.add(Moment(before(lead + roadMinutes(t)!), a, tr('Leave home'), Icons.home_rounded, way: 'home',
            part: toPort, partIcon: Icons.local_taxi_rounded,
            note: tr('{0} to {1}', [leftText(Duration(minutes: roadMinutes(t)!)), a.shortName])));
      }
      out.add(Moment(before(lead), a, tr('Be at {0}', [a.shortName]), Icons.local_airport_rounded, way: 'port',
          part: toPort, partIcon: Icons.local_taxi_rounded,
          note: abroad ? tr('Luggage, security and passport') : tr('Luggage and security'), page: () => AirportScreen(a, startSide: 1)));
      out.add(Moment(before(abroad ? 60 : 40), a, tr('Luggage desk usually closes'), Icons.luggage_rounded, way: 'desk',
          part: toPort, partIcon: Icons.local_taxi_rounded));
    }
    out.add(Moment(before(abroad ? 45 : 30), a, tr('Boarding usually starts'), Icons.groups_rounded, way: 'board',
        part: flight,
        note: t.gate.isEmpty ? tr('Look for your gate') : tr('Gate {0}', [t.gate]),
        page: !world.mapped.contains(a.icao)
            ? null
            : () => GateScreen.trip(t)));
    out.add(Moment(before(doorCloses), a, tr('Gate usually closes'), Icons.door_front_door_outlined, part: flight, way: 'close'));
    // Not ticked off before it has really left.
    final air = airOf(t, now), left = offOf(t), held = left == null && !now.isBefore(d) && (air == Air.ground || air == Air.ask);
    final plan = tr('Planned {0}', [clock(zoneTime(a, d) ?? d)]);
    out.add(Moment(left ?? (held ? now.add(const Duration(minutes: 1)) : d), a,
        left != null ? tr('{0} took off from {1}', [name, a.place]) : tr('{0} leaves {1}', [name, a.place]), Icons.flight_takeoff_rounded,
        certain: true, part: flight, way: watcher.news[t.key]?.lateText.isNotEmpty ?? false ? 'late' : 'off',
        note: [
          if (left != null) plan else if (held) '$plan, ${tr('not taken off yet')}',
          if (t.seat.isNotEmpty) tr('Seat {0}', [t.seat]),
          if (watcher.news[t.key]?.lateText case final s? when s.isNotEmpty) s
        ].join('. '),
        page: () => OnboardScreen(trip: t)));
    var seen = false;
    if (plane != null && !plane.onGround) {
      final r = live.routeOf(plane);
      final left = r != null && r.to.icao == t.to ? r.timeLeft(plane, plane.atTime(now)) : null;
      if (left != null) {
        land = now.add(left);
        seen = true;
      }
    }
    out.add(Moment(land, b, tr('Arrive in {0}', [b.place]), Icons.flight_land_rounded,
        part: flight, way: i + 1 < l.length ? '' : 'land',
        certain: seen || t.arr.isNotEmpty,
        note: seen ? tr('By where the plane is now') : t.gateIn.isEmpty ? '' : tr('Gate {0}', [t.gateIn]),
        page: () => AirportScreen(b)));
    if (i + 1 < l.length) {
      final n = l[i + 1];
      final c = Change.of(t, n, now, plane: plane);
      out.add(Moment(land.add(const Duration(minutes: leavePlane)), b, tr('Change planes'),
          Icons.transfer_within_a_station_rounded, way: 'change',
          part: tr('Change in {0}', [b.place]), partIcon: Icons.transfer_within_a_station_rounded, note: c.text, page: () => ConnectionScreen(t.key, n.key)));
    } else {
      out.add(Moment(land.add(Duration(minutes: abroad ? 40 : 25)), b,
          abroad ? tr('Passport and luggage, usually done') : tr('Luggage, usually there'), Icons.luggage_rounded, way: 'bags',
          page: world.mapped.contains(b.icao) ? () => GateScreen.trip(t, arriving: true) : null,
          part: tr('In {0}', [b.place]), partIcon: Icons.place_rounded));
    }
  }
  return out;
}

/// Puts the trains of the journey between the moments of its flights. Each
/// train stays in one piece, where it leaves.
List<Moment> withRails(List<Moment> m, List<Trip> l) {
  final rails = railsOf(l);
  if (rails.isEmpty) return m;
  final out = [...m], first = railLeaves(rails.first)!;
  // Somebody who comes by train does not leave home for the airport.
  if (l.isNotEmpty && departure(l.first) != null && first.isBefore(departure(l.first)!)) out.removeWhere((x) => x.way == 'home');
  for (final r in rails) {
    final d = railLeaves(r)!, a = railArrives(r) ?? d, part = '${railName(r)}  ${r.from} – ${r.to}';
    final next = nextAfterRail(r, l, rails), before = flightBefore(r, l);
    final own = [
      Moment(d.subtract(const Duration(minutes: 15)), railFrom(r), tr('Be at the station {0}', [r.from]), Icons.directions_walk_rounded, part: part, partIcon: Icons.train_rounded,
          note: before == null ? tr('Look at the board for the platform') : before.$2.isNegative ? tr('Leaves before your flight has landed') : tr('{0} after your landing', [leftText(before.$2)])),
      Moment(d, railFrom(r), tr('{0} leaves {1}', [railName(r), r.from]), Icons.train_rounded, certain: true, part: part, partIcon: Icons.train_rounded,
          note: r.seat.isEmpty ? '' : tr('Seat {0}', [r.seat]), page: () => RailEdit(rail: r)),
      Moment(a, railTo(r), tr('Arrive in {0}', [r.to]), Icons.place_rounded, certain: r.arr.isNotEmpty, part: part, partIcon: Icons.train_rounded,
          note: next?.flight != null
              ? changeText(next!.time, next.flight!)
              : next?.rail != null ? tr('{0} until {1} leaves', [leftText(next!.time), railName(next.rail!)]) : ''),
    ];
    var at = out.indexWhere((x) => x.at.isAfter(d) && !x.at.isBefore(d));
    // Not into the middle of a flight or of another train.
    while (at > 0 && at < out.length && out[at].part == out[at - 1].part && out[at].partIcon != Icons.local_taxi_rounded) {
      at++;
    }
    out.insertAll(at < 0 ? out.length : at, own);
  }
  return out;
}

/// The times on the picture of a trip: those of the ticket, and once one has
/// taken off the real ones.
(String, String) bandTimes(Trip first, Trip last) {
  final a = offline.airport(first.from), b = offline.airport(last.to), off = offOf(first), land = landingOf(last);
  final up = off != null && (last.off > 0 || last.landed > 0);
  return (
    off == null || a == null ? first.dep : clock(zoneTime(a, off) ?? off),
    !up || b == null || land == null ? last.arr : clock(zoneTime(b, land) ?? land)
  );
}

/// Whether the journey has begun: from then on there is nothing to prepare.
bool underway(List<Trip> l, DateTime now) => l.any((t) => const {Phase.air, Phase.arrived, Phase.over}.contains(phaseOf(t, now)));

/// A journey in two halves: what to prepare, and every step of the way.
class TimelineScreen extends StatefulWidget {
  final String tripKey;
  const TimelineScreen(this.tripKey, {super.key});
  @override
  State<TimelineScreen> createState() => _TimelineScreenState();
}

class _TimelineScreenState extends State<TimelineScreen> {
  int? half;

  /// Parts of the way that are over are folded up until they are tapped.
  final open = <int>{};

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([store, watcher]),
      builder: (context, _) {
        final t = [...store.trips, ...store.past].where((x) => x.key == widget.tripKey).firstOrNull;
        if (t == null) return Page2(tr('Prepare the Way'), const [SizedBox.shrink()]);
        final l = journeyOf(t), now = DateTime.now(), first = l.first;
        final from = offline.airport(first.from), to = offline.airport(l.last.to), d = departure(first);
        final at = half ?? (d != null && d.difference(now).inHours < 24 ? 1 : 0);
        final (done, all) = preparation(l, now);
        final going = underway(l, now), church = churchText(l);
        final everybody = [for (final x in [...store.trips, ...store.past]) if (l.any(x.together)) x];
        final who = whoText([for (final x in everybody) if (x.together(first)) x]);
        final refs = {for (final x in everybody) if (x.ref.isNotEmpty) x.ref};
        final over = l.every((t) => phaseOf(t, now) == Phase.over);
        return Page2(over ? tr('{0} to {1}', [from?.place ?? first.from, to?.place ?? l.last.to]) : tr(going ? 'On the way' : 'Prepare the Way'), [
          if (!going) Text(tr('What to do before and during your trip'), style: txt(16, c: pal.muted)),
          const SizedBox(height: 10),
          if (from != null && to != null && CityBand.has(from, to))
            Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: ClipRRect(
                    borderRadius: BorderRadius.circular(22),
                    child: CityBand(from, to, bandTimes(first, l.last).$1, bandTimes(first, l.last).$2, const Icon(Icons.east_rounded, color: Colors.white, size: 30), height: 178)))
          else
            Text(tr('{0} to {1}', [from?.place ?? first.from, to?.place ?? l.last.to]), style: txt(23, w: 700)),
          Text([tripWhen(first), if (l.length > 1) tr('{0} flights', [l.length]), if (who.isNotEmpty) who].join(', '),
              style: txt(16, c: pal.muted)),
          if (refs.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 6),
                child: SelectableText(tr('Booking reference {0}', [refs.join(', ')]), style: figure(17))),
          // In the air: how far, how fast, at once.
          if (AloftNow.of(now) case final n? when l.any((t) => t.key == n.trip.key)) const Padding(padding: EdgeInsets.only(top: 12), child: AloftStrip()),
          const SizedBox(height: 14),
          if (!going) ...[
            Segments([tr('Get Ready'), tr('Step by Step')], at, (i) => setState(() => half = i)),
            const SizedBox(height: 16),
          ],
          if (at == 0 && !going) ..._ready(l, now, done, all) else ..._way(l, now),
          for (final r in railsOf(l)) ...[
            if (nextAfterRail(r, l, const [])?.flight case final f?)
              if (offline.airport(f.from) case final p?) RailToPort(LatLon(r.lat2, r.lon2), p, toPort: true),
            if (flightBefore(r, l) case (final f, _)?)
              if (offline.airport(f.to) case final p?) RailToPort(LatLon(r.lat, r.lon), p, toPort: false),
          ],
          if (from != null) MetroButton(from, to: true),
          if (to != null) MetroButton(to),
          if (to != null) DoorButton(to),
          if (to != null && church.isEmpty) ...[const SizedBox(height: 10), BigButton('Orthodox churches nearby', () => go(churchesAt(to)), quiet: true, icon: Icons.church_outlined)],
          if (to != null && church.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Material(
                    color: pal.raised,
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => go(churchesAt(to)),
                        child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Row(children: [
                              const CrossIcon(size: 28),
                              const SizedBox(width: 12),
                              Expanded(child: Text(church, style: txt(16, w: 600))),
                              Icon(Icons.chevron_right_rounded, color: pal.muted),
                            ]))))),
          for (final (f, d, _) in feastsAround(now, trips: [l.last], home: false).take(3)) FeastRow(f, d),
          const SizedBox(height: 10),
          BigButton('Add a train', () => go(const RailEdit()), quiet: true, icon: Icons.train_rounded),
        ], action: Row(mainAxisSize: MainAxisSize.min, children: [
          TripStar(l, () => go(TripEdit(trip: l.first))),
          const SizedBox(width: 6),
          SquareButton(Icons.share_rounded, tr('Share'), () => go(ShareTrips(l))),
        ]));
      });

  List<Widget> _ready(List<Trip> l, DateTime now, int done, int all) {
    final d = departure(l.first);
    final days = d?.difference(now).inDays ?? 0;
    return [
      Row(children: [
        SizedBox.square(
            dimension: 62,
            child: Stack(alignment: Alignment.center, children: [
              SizedBox.expand(
                  child: CircularProgressIndicator(
                      value: all == 0 ? 0 : done / all, strokeWidth: 6, color: pal.accent, backgroundColor: pal.line)),
              Text('$done/$all', style: figure(15)),
            ])),
        const SizedBox(width: 16),
        Expanded(
            child: Text(
                done == all
                    ? tr('Everything is ready')
                    : '${days > 1 ? tr('{0} days to go', [days]) : tr('Almost time to go')}\n${tr('{0} of {1} things are ready', [done, all])}',
                style: txt(19, w: 700))),
      ]),
      // The word for the night comes in the evening before, not in the morning.
      WayLine(d != null && d.difference(now).inHours < 24 && now.hour >= 17 ? 'night' : 'pack', seed: l.first.key),
      for (final t in l)
        if (t.callsign.isNotEmpty) ...[
          DelayCard(t, key: ValueKey('d${t.key}')),
          if (store.dataKey.isNotEmpty || t.key == l.first.key) OfficialCard(t, key: ValueKey(t.key)),
        ],
      Heading(tr('Checked for you')),
      for (final (ok, text, page) in checksOf(l, now))
        InkWell(
            onTap: page == null ? null : () => go(page()),
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 50),
                child: Row(children: [
                  Icon(ok ? Icons.check_circle_rounded : Icons.error_outline_rounded, color: ok ? pal.accent : emergencyInk),
                  const SizedBox(width: 14),
                  Expanded(child: Text(text, style: txt(16, w: ok ? 500 : 700))),
                  if (page != null) Icon(Icons.chevron_right_rounded, color: pal.muted),
                ]))),
      if (l.any(isAbroad)) WayLine('pass', seed: l.first.key),
      PackingList(l.first.key),
      ReachCard(l.first),
    ];
  }

  List<Widget> _way(List<Trip> l, DateTime now) {
    final m = withRails(momentsOf(l, now), l);
    // One card for each stretch: to the airport, each flight, each change.
    final parts = <(String, IconData, List<Moment>)>[];
    for (final x in m) {
      if (parts.isEmpty || x.part != parts.last.$1) {
        parts.add((x.part, x.partIcon, [x]));
      } else {
        parts.last.$3.add(x);
      }
    }
    final next = m.where((x) => x.at.isAfter(now)).firstOrNull;
    String day = '';
    return [
      for (final (i, (title, icon, steps)) in parts.indexed) ...[
        if (_day(steps.first) != day)
          if ((day = _day(steps.first)).isNotEmpty) Heading(day),
        () {
          final over = !steps.last.at.isAfter(now), here = steps.contains(next), shown = !over || open.contains(i);
          return Container(
              margin: const EdgeInsets.only(bottom: 12),
              decoration: BoxDecoration(
                  color: pal.raised,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: here ? pal.accent : pal.raised, width: 2)),
              child: Column(children: [
                InkWell(
                    borderRadius: BorderRadius.circular(22),
                    onTap: !over ? null : () => setState(() => open.contains(i) ? open.remove(i) : open.add(i)),
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                        child: Row(children: [
                          Icon(over ? Icons.check_circle_rounded : icon, color: over ? pal.muted : pal.accent, size: 26),
                          const SizedBox(width: 12),
                          Expanded(child: Text(title, style: txt(18, w: 700, c: over ? pal.muted : pal.ink))),
                          if (over)
                            Icon(shown ? Icons.expand_less_rounded : Icons.expand_more_rounded, color: pal.muted)
                          else
                            Text(clock(zoneTime(steps.first.place, steps.first.at) ?? steps.first.at),
                                style: figure(15, c: pal.muted)),
                        ]))),
                if (shown)
                  Padding(
                      padding: const EdgeInsets.fromLTRB(14, 0, 12, 8),
                      child: Column(children: [
                        for (final (k, x) in steps.indexed)
                          _step(x, k == 0, k == steps.length - 1, !x.at.isAfter(now), x == next),
                      ])),
              ]));
        }(),
      ],
      if (store.prayers) ...[
        if (!underway(l, now)) BigButton('Prayer before a journey', () => go(const PrayerScreen('')), quiet: true),
        const PrayFor(),
        const SizedBox(height: 16),
      ],
      const SizedBox(height: 6),
      Text(
          tr('Times are on the clock of each place. Those in bold are on your ticket or seen live; the rest is what is usual, and your airline can ask for more time.'),
          style: txt(14, c: pal.muted)),
    ];
  }

  static String _day(Moment x) {
    final z = zoneTime(x.place, x.at);
    return z == null ? '' : tripWhen(Trip('', '${z.year}-${'${z.month}'.padLeft(2, '0')}-${'${z.day}'.padLeft(2, '0')}', '', '', '', ''));
  }

  Widget _step(Moment x, bool first, bool last, bool done, bool now) {
    final z = zoneTime(x.place, x.at) ?? x.at;
    final c = done ? pal.edge : pal.accent;
    return InkWell(
        onTap: x.page == null ? null : () => go(x.page!()),
        child: IntrinsicHeight(
            child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          SizedBox(
              width: 62,
              child: Padding(
                  padding: const EdgeInsets.only(top: 13),
                  child: Text(clock(z), style: figure(17, c: done ? pal.muted : pal.ink, bold: x.certain)))),
          SizedBox(
              width: 40,
              child: Stack(alignment: Alignment.topCenter, children: [
                Positioned(
                    top: first ? 22 : 0, bottom: last ? null : 0, height: last ? 22 : null,
                    child: Container(width: 3, color: pal.line)),
                Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Container(
                        width: 34, height: 34,
                        decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: now ? pal.accent : pal.surface,
                            border: Border.all(color: c, width: 2)),
                        child: Icon(done ? Icons.check_rounded : x.icon,
                            size: 19, color: now ? pal.onAccent : c))),
              ])),
          const SizedBox(width: 12),
          Expanded(
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(0, 11, 0, 15),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(x.title, style: txt(17, w: x.certain || now ? 700 : 600, c: done ? pal.muted : pal.ink)),
                    if (x.note.isNotEmpty) Text(x.note, style: txt(15, c: pal.muted)),
                    if (!done && x.way.isNotEmpty) WayLine(x.way, seed: x.title),
                  ]))),
          if (x.page != null) Center(child: Icon(Icons.chevron_right_rounded, color: pal.muted)),
        ])));
  }
}

const emergencyInk = Color(0xFFE8793F);

/// What the app can check by itself: whether it holds, in words, and the page
/// that puts it right.
List<(bool, String, Widget Function()?)> checksOf(List<Trip> l, DateTime now) {
  final all = [for (final x in store.trips) if (l.any(x.together)) x];
  final abroad = l.any(isAbroad);
  return [
    if (abroad)
      for (final who in {for (final x in all) x.who})
        () {
          final p = personOf(who), last = l.last.day;
          Widget page() => p == null && who.isNotEmpty ? const PeopleScreen() : PersonEdit(p ?? const Traveller('', 'me'));
          if (p == null || p.until.isEmpty) return (false, tr('{0}: add when the passport ends', [nameOf(who)]), page);
          return lastsFor(p.until, last)
              ? (true, tr('{0}: passport valid long enough', [nameOf(who)]), page)
              : (false, tr('{0}: passport ends {1}, too soon for many countries', [nameOf(who), dayText(DateTime.parse(p.until))]), page);
        }(),
    (l.every((t) => t.dep.isNotEmpty && t.arr.isNotEmpty),
        l.every((t) => t.dep.isNotEmpty && t.arr.isNotEmpty) ? tr('Times are complete') : tr('Add the times on your ticket'),
        () => TripEdit(trip: l.firstWhere((t) => t.dep.isEmpty || t.arr.isEmpty, orElse: () => l.first))),
    (l.every((t) => t.alert), l.every((t) => t.alert) ? tr('Reminders are on') : tr('Reminders are off'),
        () => TripEdit(trip: l.firstWhere((t) => !t.alert, orElse: () => l.first))),
  ];
}

(int, int) preparation(List<Trip> l, DateTime now) {
  final c = checksOf(l, now), k = l.first.key;
  return (
    c.where((x) => x.$1).length + store.packing.where((p) => store.packed.contains('$k|$p')).length,
    c.length + store.packing.length
  );
}

/// What to take along. The list is the same for every journey; the ticks
/// belong to one.
class PackingList extends StatelessWidget {
  final String tripKey;
  const PackingList(this.tripKey, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Heading(tr('To take along')),
            for (final p in store.packing)
              Row(children: [
                Expanded(
                    child: CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        activeColor: pal.accent,
                        checkColor: pal.onAccent,
                        value: store.packed.contains('$tripKey|$p'),
                        onChanged: (v) => store.change(() => v == true
                            ? store.packed.add('$tripKey|$p')
                            : store.packed.remove('$tripKey|$p')),
                        title: Text(tr(p), style: txt(16)))),
                IconButton(
                    tooltip: tr('Remove {0}', [p]),
                    onPressed: () {
                      final was = store.packing;
                      store.change(() => store.packing = [for (final x in was) if (x != p) x]);
                      sayUndo(tr('Removed'), () => store.change(() => store.packing = was));
                    },
                    icon: Icon(Icons.close_rounded, size: 20, color: pal.muted)),
              ]),
            const SizedBox(height: 6),
            BigButton('Add something', () async {
              final s = await askText(context, tr('What do you take along?'), ok: tr('Add'));
              if (s != null && s.trim().isNotEmpty && !store.packing.contains(s.trim())) {
                store.change(() => store.packing = [...store.packing, s.trim()]);
              }
            }, quiet: true, icon: Icons.add_rounded),
          ]));
}

/// How much is known about the inside of an airport.
(int, String, String) mapLevel(Airport a, AirMap? m) => m == null
    ? (0, tr('No airport map yet'), tr('Only the runways are known.'))
    : m.gates.length >= 4 && m.places.length >= 4
        ? (3, tr('Detailed map'), tr('Terminals, {0} gates and {1} places.', [m.gates.length, m.places.length]))
        : m.gates.isNotEmpty || m.places.length >= 4
            ? (2, tr('Partly mapped'), tr('{0} gates and {1} places; some are missing.', [m.gates.length, m.places.length]))
            : (1, tr('Basic map'), tr('Buildings and taxiways, but no gate numbers yet.'));

class MapLevel extends StatefulWidget {
  final Airport a;
  const MapLevel(this.a, {super.key});
  @override
  State<MapLevel> createState() => _MapLevelState();
}

class _MapLevelState extends State<MapLevel> {
  @override
  Widget build(BuildContext context) {
    final a = widget.a;
    final m = world.airMap(a.icao, () { if (mounted) setState(() {}); });
    if (m == null && world.mapped.contains(a.icao)) return const SizedBox(height: 24);
    final (n, name, note) = mapLevel(a, m);
    return Semantics(
        label: '$name. $note',
        child: ExcludeSemantics(
            child: Row(children: [
          for (var i = 0; i < 3; i++)
            Container(
                width: 6, height: 10.0 + i * 5,
                margin: const EdgeInsets.only(right: 3),
                decoration: BoxDecoration(
                    color: i < n ? pal.accent : pal.line, borderRadius: BorderRadius.circular(2))),
          const SizedBox(width: 8),
          Expanded(
              child: Text.rich(TextSpan(children: [
            TextSpan(text: '$name. ', style: txt(15, w: 700)),
            TextSpan(text: note, style: txt(15, c: pal.muted)),
          ]))),
        ])));
  }
}
