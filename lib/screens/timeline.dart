import 'package:flutter/material.dart';

import '../app.dart';
import '../geo.dart';
import '../offline.dart';
import '../store.dart';
import '../widgets.dart';
import '../world.dart';
import 'airport.dart';
import 'connect.dart';
import 'gate.dart';
import 'lists.dart';
import 'onboard.dart';
import 'trips.dart';

/// Where a traveller is in a journey, by the clock.
enum Phase { before, soon, airport, air, arrived, over }

bool isAbroad(Trip t) => offline.airport(t.from)?.country != offline.airport(t.to)?.country;

/// How long before departure to be at the airport.
int leadMinutes(Trip t) => isAbroad(t) ? 180 : 120;

double distanceOf(Trip t) {
  final a = offline.airport(t.from), b = offline.airport(t.to);
  return a == null || b == null ? 0 : distanceKm(a.at, b.at);
}

/// The landing on the ticket, or worked out from the distance.
DateTime? landingOf(Trip t) {
  final d = departure(t), a = offline.airport(t.from), b = offline.airport(t.to);
  if (d == null || a == null || b == null) return null;
  return arrival(t) ?? d.add(airTime(distanceOf(t)) + const Duration(minutes: 20));
}

Phase phaseOf(Trip t, DateTime now) {
  final d = departure(t), l = landingOf(t);
  if (d == null || l == null) return Phase.before;
  if (now.isAfter(l.add(const Duration(hours: 3)))) return Phase.over;
  if (now.isAfter(l)) return Phase.arrived;
  if (now.isAfter(d.add(const Duration(minutes: 15)))) return Phase.air;
  if (now.isAfter(d.subtract(Duration(minutes: leadMinutes(t) + 15)))) return Phase.airport;
  if (now.isAfter(d.subtract(const Duration(hours: 36)))) return Phase.soon;
  return Phase.before;
}

/// The flights that belong to one journey, in order.
List<Trip> journeyOf(Trip t) {
  final pairs = connectionsOf(store.trips);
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
  const Moment(this.at, this.place, this.title, this.icon, {this.note = '', this.certain = false, this.page});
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
    if (i == 0) {
      final lead = leadMinutes(t);
      if (t.home != null) {
        out.add(Moment(before(lead + t.home!), a, 'Leave home', Icons.home_rounded,
            note: '${leftText(Duration(minutes: t.home!))} to ${a.shortName}'));
      }
      out.add(Moment(before(lead), a, 'Be at ${a.shortName}', Icons.local_airport_rounded,
          note: 'Luggage, security${abroad ? ' and passport' : ''}', page: () => AirportScreen(a, startSide: 1)));
      out.add(Moment(before(abroad ? 60 : 40), a, 'Luggage desk usually closes', Icons.luggage_rounded));
    }
    out.add(Moment(before(abroad ? 45 : 30), a, 'Boarding usually starts', Icons.groups_rounded,
        note: t.gate.isEmpty ? 'Look for your gate' : 'Gate ${t.gate}',
        page: !world.mapped.contains(a.icao)
            ? null
            : () => GateScreen(a, gate: t.gate,
                keep: (s) => store.setTrip((store.trips.where((x) => x.key == t.key).firstOrNull ?? t).withGates(gate: s)))));
    out.add(Moment(before(doorCloses), a, 'Gate usually closes', Icons.door_front_door_outlined));
    out.add(Moment(d, a, '$name leaves ${a.place}', Icons.flight_takeoff_rounded,
        certain: true,
        note: [
          if (t.seat.isNotEmpty) 'Seat ${t.seat}',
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
    out.add(Moment(land, b, 'Arrive in ${b.place}', Icons.flight_land_rounded,
        certain: seen || t.arr.isNotEmpty,
        note: seen ? 'By where the plane is now' : t.gateIn.isEmpty ? '' : 'Gate ${t.gateIn}',
        page: () => AirportScreen(b)));
    if (i + 1 < l.length) {
      final n = l[i + 1];
      final c = Change.of(t, n, now, plane: plane);
      out.add(Moment(land.add(const Duration(minutes: leavePlane)), b, 'Change planes',
          Icons.transfer_within_a_station_rounded, note: c.text, page: () => ConnectionScreen(t.key, n.key)));
    } else {
      out.add(Moment(land.add(Duration(minutes: abroad ? 40 : 25)), b,
          abroad ? 'Passport and luggage, usually done' : 'Luggage, usually there', Icons.luggage_rounded));
    }
  }
  return out;
}

/// The whole journey on one page, step by step.
class TimelineScreen extends StatelessWidget {
  final String tripKey;
  const TimelineScreen(this.tripKey, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([store, watcher]),
      builder: (context, _) {
        final t = store.trips.where((x) => x.key == tripKey).firstOrNull;
        if (t == null) return const Page2('My journey', [SizedBox.shrink()]);
        final l = journeyOf(t), now = DateTime.now(), first = l.first;
        final m = momentsOf(l, now);
        final next = m.indexWhere((x) => x.at.isAfter(now));
        final from = offline.airport(first.from), to = offline.airport(l.last.to);
        String day = '';
        return Page2('My journey', [
          Text('${from?.place ?? first.from} to ${to?.place ?? l.last.to}', style: txt(20, w: 700)),
          const SizedBox(height: 14),
          for (final (i, x) in m.indexed) ...[
            if (_day(x) != day) ...[
              if ((day = _day(x)).isNotEmpty) Heading(day),
            ],
            _step(x, i == 0, i == m.length - 1, next >= 0 && i < next || next < 0, i == next),
          ],
          const SizedBox(height: 20),
          Text('How long does it take you to reach the airport?', style: txt(16, w: 700)),
          Row(children: [
            Expanded(
                child: Slider(
                    value: (first.home ?? 0).toDouble().clamp(0, 240),
                    max: 240,
                    divisions: 48,
                    activeColor: pal.accent,
                    onChanged: (v) => store.setTrip(first.copy(home: v.round())))),
            SizedBox(
                width: 82,
                child: Text(first.home == null ? 'Not set' : leftText(Duration(minutes: first.home!)),
                    textAlign: TextAlign.right, style: figure(15))),
          ]),
          const SizedBox(height: 12),
          Text(
              'Times are on the clock of each place. Only what is on your ticket or seen live is certain; the rest is what is usual, and your airline can ask for more time.',
              style: txt(14, c: pal.muted)),
          PackingList(first.key),
        ]);
      });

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
                  ]))),
          if (x.page != null) Center(child: Icon(Icons.chevron_right_rounded, color: pal.muted)),
        ])));
  }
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
            const Heading('To take along'),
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
                        title: Text(p, style: txt(16)))),
                IconButton(
                    tooltip: 'Remove $p',
                    onPressed: () => store.change(() => store.packing = [for (final x in store.packing) if (x != p) x]),
                    icon: Icon(Icons.close_rounded, size: 20, color: pal.muted)),
              ]),
            const SizedBox(height: 6),
            BigButton('Add something', () async {
              final s = await askText(context, 'What do you take along?', ok: 'Add');
              if (s != null && s.trim().isNotEmpty && !store.packing.contains(s.trim())) {
                store.change(() => store.packing = [...store.packing, s.trim()]);
              }
            }, quiet: true, icon: Icons.add_rounded),
          ]));
}

/// How much is known about the inside of an airport.
(int, String, String) mapLevel(Airport a, AirMap? m) => m == null
    ? (0, 'No airport map yet', 'Only the runways are known.')
    : m.gates.length >= 4 && m.places.length >= 4
        ? (3, 'Detailed map', 'Terminals, ${m.gates.length} gates and ${m.places.length} places.')
        : m.gates.isNotEmpty || m.places.length >= 4
            ? (2, 'Partly mapped', '${m.gates.length} gates and ${m.places.length} places; some are missing.')
            : (1, 'Basic map', 'Buildings and taxiways, but no gate numbers yet.');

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
