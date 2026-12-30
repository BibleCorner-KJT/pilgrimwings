// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app.dart';
import '../geo.dart';
import '../i18n.dart';
import '../metro.dart';
import '../offline.dart';
import '../quiet.dart';
import '../store.dart';
import '../vehicles.dart';
import '../widgets.dart';
import '../world.dart';
import 'find.dart';
import 'journey.dart';
import 'rail.dart';
import 'metro_map.dart';
import 'ride.dart';
import 'take_me.dart';

/// White or black, whichever can be read on a line's colour.
Color onLine(int c) => Color(c).computeLuminance() > .42 ? const Color(0xFF101418) : Colors.white;

class LineBadge extends StatelessWidget {
  final MetroLine l;
  final double size;
  const LineBadge(this.l, {super.key, this.size = 15});
  @override
  Widget build(BuildContext context) => Container(
      constraints: BoxConstraints(minWidth: size * 1.9, maxWidth: 190),
      padding: EdgeInsets.symmetric(horizontal: size * .5, vertical: size * .16),
      decoration: BoxDecoration(color: Color(l.colour), borderRadius: BorderRadius.circular(size * .45), border: Border.all(color: pal.line, width: .8)),
      child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
        if (modeIcon(l.mode) case final i?) Padding(padding: EdgeInsetsDirectional.only(end: size * .22), child: Icon(i, size: size * 1.12, color: onLine(l.colour))),
        // A bus says that it is one; where there is little room its picture does.
        Flexible(
            child: Text(l.bus && size > 13 ? l.spoken : l.badge,
                textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: txt(size, w: 700, c: onLine(l.colour)))),
      ]));
}

/// "Bus 747 to Lionel-Groulx, then Metro 1 to Peel."
String sayWay(MetroCity c, MetroWay w) => [
      for (final l in w.legs)
        if (l.line case final x?) tr('{0} to {1}', [x.spoken, c.stops[l.stops.last].label])
    ].fold('', (a, b) => a.isEmpty ? b : tr('{0}, then {1}', [a, b]));

/// Every city with a map of its trains. Those of coming trips stand first.
class MetrosScreen extends StatefulWidget {
  const MetrosScreen({super.key});
  @override
  State<MetrosScreen> createState() => _MetrosScreenState();
}

class _MetrosScreenState extends State<MetrosScreen> {
  final c = TextEditingController();
  List<MetroEntry> l = const [];

  @override
  void initState() {
    super.initState();
    Metros.list().then((x) {
      if (mounted) setState(() => l = x);
    });
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  Widget _row(MetroEntry e) => InkWell(
      onTap: () => go(MetroScreen(e)),
      child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
          child: Row(children: [
            Flag(world.countryCode(e.country), width: 32),
            const SizedBox(width: 14),
            Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(tr(e.name), style: txt(17, w: 700)),
              Text([tr('{0} lines, {1} stations', [e.lines, e.stops]), if (e.buses) tr('and all city buses')].join(', '), style: txt(14, c: pal.muted)),
            ])),
            Icon(Icons.chevron_right_rounded, color: pal.muted),
          ])));

  @override
  Widget build(BuildContext context) {
    final q = plainStop(c.text.trim());
    final mine = {for (final t in store.trips) for (final a in [t.from, t.to]) offline.airport(a)?.iata ?? ''};
    final some = [for (final e in l) if (q.isEmpty || plainStop(tr(e.name)).contains(q) || plainStop(e.name).contains(q) || plainStop(world.country(e.country)).contains(q)) e];
    final soon = q.isEmpty ? [for (final e in some) if (e.airports.any(mine.contains)) e] : const <MetroEntry>[];
    return Page2('Trains and metro', [
      Text(tr('Which line, in which direction, and where to change. Everything is in the app: it works without internet, and nobody learns where you go.'), style: txt(16, c: pal.muted)),
      const SizedBox(height: 12),
      BigButton('Take me there', () => go(const TakeMe()), icon: Icons.near_me_rounded),
      const SizedBox(height: 10),
      BigButton('From city to city', () => go(const JourneyScreen()), quiet: true, icon: Icons.train_rounded),
      const SizedBox(height: 12),
      SearchField(c, tr('City or country'), (_) => setState(() {}), focus: false),
      if (soon.isNotEmpty) ...[const Heading('On your trips'), for (final e in soon) _row(e)],
      for (final g in const ['Canada', 'Europe', 'East Asia', 'Other cities'])
        if ([for (final e in some) if (Metros.groupOf(e) == g) e] case final x when x.isNotEmpty) ...[Heading(g), for (final e in x) _row(e)],
      const SizedBox(height: 16),
      Text(tr('Map data © OpenStreetMap contributors, ODbL.'), style: txt(14, c: pal.muted)),
    ]);
  }
}

/// The trains of one city: the map, and the way from one station to another.
class MetroScreen extends StatefulWidget {
  final MetroEntry entry;

  /// Where the way begins or ends, when the page is opened from a trip.
  final LatLon? from, to;
  final MetroCity? ready;

  /// Where somebody is or wants to go, when it is not a station.
  final CitySpot? here, goal;

  /// The two ends of a journey, as a file and a name.
  final (String, String)? fromTown, toTown;

  /// Asks at once where to go.
  final bool ask;

  /// For the test pictures: the minute of the day.
  final int? leave;
  const MetroScreen(this.entry, {super.key, this.from, this.to, this.ready, this.here, this.goal, this.ask = false, this.leave, this.fromTown, this.toTown});
  @override
  State<MetroScreen> createState() => _MetroScreenState();
}

/// What somebody looks for in a city. The page and the large map share it.
class MetroPlan extends ChangeNotifier {
  /// The city, with the places added where somebody is and wants to go.
  MetroCity city;
  int? from, to;
  CitySpot? fromSpot, toSpot;

  /// A whole city as an end of a journey: any of its large stations.
  (String, String)? fromTown, toTown;

  /// When one leaves, in minutes of the day; null is now.
  int? leave;

  /// An airport as the beginning or the end, instead of one station.
  Airport? fromPort, toPort;
  List<MetroWay> ways = const [];
  int shown = 0;

  MetroPlan(this.city, {LatLon? a, LatLon? b, this.fromSpot, this.toSpot, this.leave, this.fromTown, this.toTown}) {
    Airport? port(LatLon p) => [for (final a in city.airports) if (offline.airport(a) case final x? when distanceKm(x.at, p) < 5) x].firstOrNull;
    // The metro counts more than the bus stop in front of it.
    int? stop(LatLon p) {
      final l = city.near(p, km: 6), rail = l.where((i) => city.linesAt[i].any((k) => !city.lines[k].quiet)).firstOrNull;
      return rail != null && distanceKm(city.stops[rail].at, p) < 1.2 ? rail : l.firstOrNull;
    }
    if (a case final p?) (fromPort = port(p)) ?? (from = stop(p));
    if (b case final p?) (toPort = port(p)) ?? (to = stop(p));
    _find();
  }

  List<int> _ends(int? s, Airport? a) => a != null ? city.atAirport(a.at).stops : s != null ? [s] : const [];
  List<int> get starts => city.begin != null ? [city.begin!] : fromTown != null ? city.gates[fromTown!.$1] ?? const [] : _ends(from, fromPort);
  List<int> get goals => city.end != null ? [city.end!] : toTown != null ? city.gates[toTown!.$1] ?? const [] : _ends(to, toPort);
  bool get hasFrom => from != null || fromPort != null || fromSpot != null || fromTown != null;
  bool get hasTo => to != null || toPort != null || toSpot != null || toTown != null;
  MetroWay? get way => ways.isEmpty ? null : ways[shown.clamp(0, ways.length - 1)];

  LatLon? get _a => fromSpot?.at ?? fromPort?.at ?? (from != null ? city.stops[from!].at : starts.isEmpty ? null : city.stops[starts.first].at);
  LatLon? get _b => toSpot?.at ?? toPort?.at ?? (to != null ? city.stops[to!].at : goals.isEmpty ? null : city.stops[goals.first].at);

  /// The straight way in kilometres, once both ends are known.
  double? get km => _a == null || _b == null ? null : distanceKm(_a!, _b!);

  /// The moment one leaves, on the clock of the city: see [MetroCity.runs].
  (int, int, int)? get moment {
    if (!city.timed) return null;
    // A journey to another city is planned for the day, wherever it leads.
    if (city.journey) return (leave ?? 12 * 60, 0, 0);
    final port = city.airports.map(offline.airport).whereType<Airport>().firstOrNull;
    final now = DateTime.now(), t = (port == null ? null : zoneTime(port, now)) ?? now;
    int kind(int day) => day == DateTime.saturday ? 1 : day == DateTime.sunday ? 2 : 0;
    return (leave ?? t.hour * 60 + t.minute, kind(t.weekday), kind(t.weekday == 1 ? 7 : t.weekday - 1));
  }

  void _find() {
    shown = 0;
    city = city.withEnds(fromSpot, toSpot);
    ways = city.ways(starts, goals, now: moment);
  }

  void set(bool start, {int? stop, Airport? port, CitySpot? spot}) {
    if (start) {
      from = stop;
      fromPort = port;
      fromSpot = spot;
      fromTown = null;
    } else {
      to = stop;
      toPort = port;
      toSpot = spot;
      toTown = null;
    }
    _find();
    notifyListeners();
  }

  void leaveAt(int? minute) {
    leave = minute;
    _find();
    notifyListeners();
  }

  void show(int i) {
    shown = i;
    notifyListeners();
  }

  void turn() {
    final s = from, p = fromPort, x = fromSpot, t = fromTown;
    from = to;
    fromPort = toPort;
    fromSpot = toSpot;
    fromTown = toTown;
    to = s;
    toPort = p;
    toSpot = x;
    toTown = t;
    _find();
    notifyListeners();
  }
}

/// A station that was tapped: its lines, and whether the way begins or ends here.
void stationSheet(BuildContext context, MetroPlan plan, int s) {
  final c = plan.city;
  showModalBottomSheet<void>(
      context: context,
      backgroundColor: pal.surface,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 560),
      builder: (x) => SafeArea(
          child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(c.stops[s].label, style: txt(22, w: 700)),
                if (c.stops[s].foreign) Text(c.stops[s].name, style: txt(18, c: pal.muted)),
                const SizedBox(height: 10),
                Wrap(spacing: 6, runSpacing: 6, children: [for (final k in c.linesAt[s].take(14)) LineBadge(c.lines[k])]),
                const SizedBox(height: 16),
                Row(children: [
                  Expanded(child: BigButton('From here', () { Navigator.pop(x); plan.set(true, stop: s); })),
                  const SizedBox(width: 10),
                  Expanded(child: BigButton('To here', () { Navigator.pop(x); plan.set(false, stop: s); }, quiet: true)),
                ]),
              ]))));
}

class _MetroScreenState extends State<MetroScreen> {
  MetroPlan? plan;

  @override
  void initState() {
    super.initState();
    final r = widget.ready;
    r != null ? _open(r) : Metros.city(widget.entry).then((c) {
      if (mounted) setState(() => _open(c));
    });
  }

  void _open(MetroCity c) {
    plan = MetroPlan(c, a: widget.from, b: widget.to, fromSpot: widget.here, toSpot: widget.goal, leave: widget.leave, fromTown: widget.fromTown, toTown: widget.toTown)..addListener(_changed);
    if (widget.ask) WidgetsBinding.instance.addPostFrameCallback((_) => mounted ? _pick(false) : null);
  }
  void _changed() => setState(() {});

  @override
  void dispose() {
    plan?.dispose();
    super.dispose();
  }

  Future<void> _pick(bool start) async {
    final m = plan!;
    final r = await Navigator.of(context).push(MaterialPageRoute<Object>(builder: (_) => PickMetro(m.city.base ?? m.city, start ? tr('From') : tr('To'), entry: widget.entry)));
    if (!mounted) return;
    if (r is int) m.set(start, stop: r);
    if (r is Airport) m.set(start, port: r);
    if (r is CitySpot) m.set(start, spot: r);
  }

  Widget _end(String label, int? s, Airport? a, CitySpot? x, bool start, [String? town]) => InkWell(
      onTap: () => _pick(start),
      child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
          child: Row(children: [
            Icon(a != null ? Icons.local_airport_rounded : x?.kind == 'me' ? Icons.my_location_rounded : start ? Icons.trip_origin_rounded : Icons.place_rounded, color: pal.accent),
            const SizedBox(width: 12),
            SizedBox(width: 52, child: Text(label, style: txt(15, c: pal.muted))),
            Expanded(
                child: Text(town ?? (x != null ? x.full : a != null ? '${a.shortName} (${a.code})' : s == null ? tr('Choose a place') : plan!.city.stops[s].full),
                    style: txt(17, w: 700, c: a == null && s == null && x == null && town == null ? pal.muted : pal.ink))),
          ])));

  /// One of the ways to choose from: how long, and by what.
  Widget _option(MetroPlan m, int i) {
    final w = m.ways[i], on = i == m.shown, first = m.ways.first;
    final name = w.rides == 0 ? 'On foot' : i == 0 ? 'Fastest' : w.rides < first.rides ? 'Fewer changes' : w.walked < first.walked - 3 ? 'Less walking' : 'Another way';
    return Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Semantics(
            button: true,
            selected: on,
            child: Material(
                color: on ? pal.raised : Colors.transparent,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: BorderSide(color: on ? pal.accent : pal.edge, width: on ? 2 : 1.2)),
                child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: () => m.show(i),
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 11),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Row(children: [
                            Expanded(child: Text(tr(name), style: txt(15, w: 700, c: on ? pal.accent : pal.muted))),
                            Text(minutesText(w.minutes), style: txt(16, w: 700)),
                          ]),
                          const SizedBox(height: 7),
                          Wrap(spacing: 5, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                            for (final (k, l) in w.legs.indexed) ...[
                              if (k > 0) Icon(Icons.chevron_right_rounded, size: 18, color: pal.muted),
                              if (l.line == null)
                                Row(mainAxisSize: MainAxisSize.min, children: [
                                  Icon(Icons.directions_walk_rounded, size: 20, color: pal.muted),
                                  Text(tr('{0} min', [math.max(1, l.minutes.round())]), style: txt(14, c: pal.muted)),
                                ])
                              else
                                LineBadge(l.line!),
                            ]
                          ]),
                        ]))))));
  }

  Widget _taxi(double km) => Padding(
      padding: const EdgeInsets.only(top: 6, bottom: 4),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 34, child: Icon(Icons.local_taxi_rounded, color: pal.muted, size: 26)),
        const SizedBox(width: 10),
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Or by taxi, {0}', [minutesText(taxiMinutes(km))]), style: txt(16, w: 700)),
          Text(tr('A rough time for about {0} km, without a traffic jam. Ask for the price before you get in.', [math.max(1, (km * 1.35).round())]), style: txt(14, c: pal.muted)),
        ])),
      ]));

  /// The long-distance trains of a journey as one entry among the trips. The
  /// day and the time stand on the ticket.
  void _keep(MetroPlan m, MetroWay w) {
    final l = [for (final x in w.legs) if (x.line?.far ?? false) x], c = m.city;
    final a = c.stops[l.first.stops.first], b = c.stops[l.last.stops.last];
    String clean(String s) => s.replaceAll('|', ' ');
    go(RailEdit(
        draft: Rail({for (final x in l) x.line!.badge}.join(', '), '', '', '', a.label, b.label, a.at.lat, a.at.lon, b.at.lat, b.at.lon,
            way: [m.fromTown!.$1, clean(m.fromTown!.$2), m.toTown!.$1, clean(m.toTown!.$2)].join('|'))));
  }

  Future<void> _when(MetroPlan m) async {
    if (m.leave != null) return m.leaveAt(null);
    final now = m.moment!.$1;
    final t = await showTimePicker(context: context, initialTime: TimeOfDay(hour: now ~/ 60 % 24, minute: now % 60));
    if (t != null && mounted) m.leaveAt(t.hour * 60 + t.minute);
  }

  Widget _way(MetroWay w) {
    final c = plan!.city;
    Widget dot(Color x, {bool ring = false}) => Container(
        width: 16, height: 16, decoration: BoxDecoration(shape: BoxShape.circle, color: ring ? pal.surface : x, border: Border.all(color: x, width: 4)));
    Widget stop(int i, Color x, {bool bold = true}) => Row(children: [
          SizedBox(width: 34, child: Center(child: dot(x, ring: true))),
          const SizedBox(width: 10),
          Expanded(child: Text(c.stops[i].full, style: txt(17, w: bold ? 700 : 500))),
        ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (k, l) in w.legs.indexed)
        if (l.line case final line?) ...[
          stop(l.stops.first, Color(line.colour)),
          IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(width: 34, child: Center(child: Container(width: 7, color: Color(line.colour)))),
            const SizedBox(width: 10),
            Expanded(
                child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        LineBadge(line, size: 17),
                        if (l.also.isNotEmpty) Text(tr('or'), style: txt(14, c: pal.muted)),
                        for (final o in l.also) LineBadge(o, size: 14),
                      ]),
                      const SizedBox(height: 6),
                      Text(
                          l.ring
                              ? tr('The ring line. The next station must be {0}', [c.stops[l.towards].full])
                              : tr('Direction {0}', [c.stops[l.towards].full]),
                          style: txt(16, w: 700, c: pal.accent)),
                      Text(
                          l.stops.length == 2
                              ? tr(line.mode == 'b' ? 'Get out at the next stop, {0}' : 'Get out at the next station, {0}', [minutesText(l.minutes)])
                              : tr(line.mode == 'b' ? 'Get out at the {0}. stop, {1}' : 'Get out at the {0}. station, {1}', [l.stops.length - 1, minutesText(l.minutes)]),
                          style: txt(15, c: pal.muted)),
                      if (l.stops.length > 2)
                        Text(tr(line.mode == 'b' ? 'The stop before: {0}' : 'The station before: {0}', [c.stops[l.stops[l.stops.length - 2]].label]), style: txt(14, c: pal.muted)),
                      if (line.far && line.daily > 0) Text(tr(line.daily == 1 ? 'One train a day' : 'About {0} trains a day', [line.daily]), style: txt(14, w: 600)),
                      if (line.mode == 'x') Text(tr('By metro, bus or taxi, as you like'), style: txt(14, w: 600)),
                      if (line.mode == 't' && c.timed && (line.wait ?? 0) >= 25) Text(tr('These trains run seldom. Look at the timetable before you go.'), style: txt(14, w: 600)),
                    ]))),
          ])),
          if (k == w.legs.length - 1 || w.legs[k + 1].line == null) stop(l.stops.last, Color(line.colour))
          else
            Padding(
                padding: const EdgeInsetsDirectional.only(start: 44, bottom: 10),
                child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                    decoration: BoxDecoration(color: pal.raised, borderRadius: BorderRadius.circular(14)),
                    child: Row(children: [
                      Expanded(child: Text(tr('Change here'), style: txt(16, w: 700))),
                      ConstrainedBox(constraints: const BoxConstraints(maxWidth: 96), child: LineBadge(line, size: 14)),
                      Padding(padding: const EdgeInsets.symmetric(horizontal: 7), child: Icon(Icons.arrow_forward_rounded, size: 19, color: pal.accent)),
                      ConstrainedBox(constraints: const BoxConstraints(maxWidth: 96), child: LineBadge(w.legs[k + 1].line!, size: 14)),
                    ]))),
        ] else
          Padding(
              padding: const EdgeInsets.fromLTRB(5, 10, 0, 10),
              child: Row(children: [
                Icon(Icons.directions_walk_rounded, color: pal.muted),
                const SizedBox(width: 15),
                Expanded(child: Text(tr('Walk to {0}, {1}', [c.stops[l.stops.last].full, minutesText(l.minutes)]), style: txt(15, w: 600))),
              ])),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final m = plan, e = widget.entry;
    if (m == null) return Page2(tr(e.name), const [SizedBox(height: 40)]);
    final c = m.city, way = m.way, from = m.from, to = m.to, fromPort = m.fromPort, toPort = m.toPort;
    final none = m.starts.isEmpty && m.hasFrom ? fromPort : m.goals.isEmpty && m.hasTo ? toPort : null;
    final asked = m.hasFrom && m.hasTo, km = m.km;
    return Page2(tr(e.name), [
      ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: SizedBox(height: 340, child: MetroMap(c, way: way, from: m.starts.firstOrNull, to: m.goals.firstOrNull, onStop: (s) => stationSheet(context, m, s)))),
      const SizedBox(height: 6),
      Row(children: [
        Expanded(child: Text(tr('Tap a station, or choose below.'), style: txt(14, c: pal.muted))),
        TextButton.icon(
            onPressed: () => play(RidePage(m)),
            icon: Icon(Icons.open_in_full_rounded, color: pal.accent, size: 20),
            label: Text(tr('Large map'), style: txt(15, w: 700, c: pal.accent))),
      ]),
      _end(tr('From'), from, fromPort, m.fromSpot, true, m.fromTown?.$2),
      _end(tr('To'), to, toPort, m.toSpot, false, m.toTown?.$2),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        Chip2(tr('Turn around'), false, m.turn),
        if (c.timed && !c.journey) Chip2(m.leave == null ? tr('Leave now') : tr('Leave at {0}', [clock(DateTime(2000, 1, 1, 0, m.leave!))]), m.leave != null, () => _when(m)),
        if (!c.journey) for (final a in c.airports)
          if (offline.airport(a) case final p?)
            Chip2(tr('To the airport, {0}', [p.code]), toPort?.icao == p.icao, () => m.set(false, port: p)),
      ]),
      if (none != null) ...[
        const SizedBox(height: 16),
        Text(tr('No train of this map stops at {0}. Look for the airport bus, or ask at the station.', [none.shortName]), style: txt(16, w: 700)),
      ] else if (asked && way == null) ...[
        const SizedBox(height: 16),
        Text(c.timed && km != null && km > .4 ? tr(c.journey ? 'No train was found between these two.' : 'No line of this city goes there at this hour.') : tr('This is the same place, or no way was found.'), style: txt(16)),
      ],
      if (way == null && km != null && km > .4 && km < 60) _taxi(km),
      if (way != null) ...[
        if (m.ways.length > 1) ...[
          const Heading('Choose your way'),
          for (var i = 0; i < m.ways.length; i++) _option(m, i),
        ],
        Heading('${tr('Estimate: {0}', [minutesText(way.minutes)])}, ${way.rides == 0 ? tr('on foot') : way.changes == 0 ? tr('no change') : way.changes == 1 ? tr('1 change') : tr('{0} changes', [way.changes])}'),
        if (way.rides > 0) Padding(padding: const EdgeInsets.only(bottom: 14), child: Text(sayWay(c, way), style: txt(18, w: 650, h: 1.3))),
        BigButton('Watch the way', () => play(RidePage(m, start: RideMode.film)), icon: Icons.play_arrow_rounded),
        const SizedBox(height: 10),
        BigButton('Go with me', () => play(RidePage(m, start: RideMode.live)), quiet: true, icon: Icons.near_me_rounded),
        if (c.journey && m.fromTown != null && m.toTown != null && way.legs.any((l) => l.line?.far ?? false)) ...[
          const SizedBox(height: 10),
          BigButton('Put into My trips', () => _keep(m, way), quiet: true, icon: Icons.luggage_rounded),
        ],
        const SizedBox(height: 18),
        _way(way),
        if (km != null && km < 60) ...[const SizedBox(height: 8), _taxi(km)],
        for (final a in {fromPort, toPort}.whereType<Airport>())
          if (!c.atAirport(a.at).inside)
            Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(tr('This train passes near {0} but does not go into it. For the last part, ask at the station for the bus, or take a taxi.', [a.shortName]), style: txt(16, w: 700))),
        const SizedBox(height: 12),
        Text(tr(c.journey ? 'The app knows which trains run, not when, and not what they cost. Look up the departure and the ticket with the railway. The times are rough and count the usual wait.' : c.timed ? 'The app knows the lines and their hours, not the timetable of each stop. Times are usual ones. Look at the signs for closed stations and changed ways.' : 'The app knows the lines, not the timetable. Times are usual ones. Look at the signs for closed stations, the first and the last train, and for trains that do not stop everywhere.'),
            style: txt(14, c: pal.muted)),
      ],
      if (c.part) Padding(padding: const EdgeInsets.only(top: 10), child: Text(tr('Some bus companies here do not share their lines, so a bus can be missing.'), style: txt(14, w: 600))),
      if (!c.journey) ...[
        const SizedBox(height: 14),
        BigButton('To another city', () => go(JourneyScreen(from: e)), quiet: true, icon: Icons.train_rounded),
      ],
      if (!c.journey) const Heading('Lines'),
      if (!c.journey && c.lines.any((l) => l.quiet))
        Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: BigButton(tr('All {0} buses', [c.lines.where((l) => l.quiet).length]), () => go(BusesScreen(c)), quiet: true, icon: Icons.directions_bus_rounded)),
      for (final l in c.lines)
        if (!c.journey && !l.quiet) LineRow(c, l),
      const SizedBox(height: 14),
      Text('${tr('Map data © OpenStreetMap contributors, ODbL.')} ${dayText(DateTime.parse(c.date))}', style: txt(14, c: pal.muted)),
      if (c.thanks.isNotEmpty) Text(tr('Lines and hours: {0}', [c.thanks]), style: txt(14, c: pal.muted)),
    ]);
  }
}

class LineRow extends StatelessWidget {
  final MetroCity c;
  final MetroLine l;
  const LineRow(this.c, this.l, {super.key});
  @override
  Widget build(BuildContext context) => InkWell(
            onTap: () => go(LineScreen(c, l)),
            child: Container(
                constraints: const BoxConstraints(minHeight: 54),
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
                child: Row(children: [
                  SizedBox(width: 104, child: Align(alignment: AlignmentDirectional.centerStart, child: LineBadge(l))),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Text(tr('{0} to {1}', [c.stops[l.paths.first.first].label, c.stops[l.paths.first.last].label]),
                          maxLines: 2, overflow: TextOverflow.ellipsis, style: txt(15))),
                  Icon(Icons.chevron_right_rounded, color: pal.muted),
                ])));
}

/// Every bus of a city, to look for by its number, its name or a stop.
class BusesScreen extends StatefulWidget {
  final MetroCity c;
  const BusesScreen(this.c, {super.key});
  @override
  State<BusesScreen> createState() => _BusesScreenState();
}

class _BusesScreenState extends State<BusesScreen> {
  final t = TextEditingController();

  @override
  void dispose() {
    t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c, q = plainStop(t.text.trim());
    final l = [
      for (final l in c.lines)
        if (l.quiet && (q.isEmpty || plainStop(l.ref).startsWith(q) || plainStop(l.name).contains(q) || q.length > 3 && l.paths.first.any((i) => c.stops[i].fits(q)))) l
    ];
    return Page2('City buses', [
      SearchField(t, tr('Number, name or street'), (_) => setState(() {}), focus: false),
      for (final x in l) LineRow(c, x),
    ]);
  }
}

/// All stations of a line, for each way its trains run.
class LineScreen extends StatelessWidget {
  final MetroCity c;
  final MetroLine l;
  const LineScreen(this.c, this.l, {super.key});
  @override
  Widget build(BuildContext context) => Page2(l.mode == 'b' ? '${l.spoken}  ${l.quiet ? l.name : ''}'.trim() : l.title, [
        for (final p in l.paths) ...[
          Heading(tr('{0} to {1}', [c.stops[p.first].label, c.stops[p.last].label])),
          for (final (i, s) in p.indexed)
            IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(
                  width: 28,
                  child: Stack(alignment: Alignment.center, children: [
                    Positioned(top: i == 0 ? 20 : 0, bottom: i == p.length - 1 ? 20 : 0, child: Container(width: 6, color: Color(l.colour))),
                    Container(width: 13, height: 13, decoration: BoxDecoration(shape: BoxShape.circle, color: pal.surface, border: Border.all(color: Color(l.colour), width: 3))),
                  ])),
              const SizedBox(width: 12),
              Expanded(
                  child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        Text(c.stops[s].full, style: txt(16, w: 600)),
                        for (final k in {for (final k in c.linesAt[s]) if (c.lines[k].badge != l.badge) c.lines[k].badge: k}.values.take(6)) LineBadge(c.lines[k], size: 11),
                      ]))),
            ])),
        ]
      ]);
}

/// Opens the trains of the city of an airport; nothing where there are none.
class MetroButton extends StatelessWidget {
  final Airport a;

  /// Whether the way leads to the airport or away from it.
  final bool to;
  const MetroButton(this.a, {super.key, this.to = false});
  @override
  Widget build(BuildContext context) => FutureBuilder(
      future: Metros.forAirport(a.iata),
      builder: (_, s) => s.data == null
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: 10),
              child: BigButton(tr('Trains and metro in {0}', [tr(s.data!.name)]), () => go(MetroScreen(s.data!, from: to ? null : a.at, to: to ? a.at : null)),
                  quiet: true, icon: Icons.directions_subway_rounded)));
}
