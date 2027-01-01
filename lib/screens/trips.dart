// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:io';

import 'package:flutter/material.dart';

import 'rail.dart';
import '../rail.dart';
import '../app.dart';
import '../clash.dart';
import '../geo.dart';
import '../i18n.dart';
import '../live.dart';
import '../offline.dart';
import '../people.dart';
import '../store.dart';
import '../widgets.dart';
import '../way.dart';
import '../ticket.dart' show dayKey;
import '../world.dart';
import 'connect.dart';
import 'find.dart';
import 'flight.dart';
import 'gate.dart';
import 'map_screen.dart';
import 'history.dart';
import 'facts.dart';
import 'lists.dart';
import 'onboard.dart';
import 'people.dart';
import 'seats.dart';
import 'share.dart';
import 'ticket.dart';
import 'aloft.dart';
import 'timeline.dart';

/// Flight numbers of the same airline that usually bring the aircraft in
/// from the other end. Only given when the flight leaves from the far end,
/// because at its home airport an airline can use any of its aircraft.
List<String> inboundFor(Trip t) {
  final line = t.callsign.length < 3 ? '' : t.callsign.substring(0, 3);
  final r = offline.routes;
  if (r.calls(line, t.from) * 2 > r.calls(line, t.to)) return const [];
  return r.between(t.to, t.from, line: line, limit: 60);
}

DateTime? departure(Trip t) {
  final a = offline.airport(t.from);
  return a == null ? null : airportMoment(a, t.day, t.dep);
}

/// From six hours before departure until well after a long flight.
bool activeTrip(Trip t, DateTime now) {
  final d = departure(t);
  return d != null &&
      now.isAfter(d.subtract(const Duration(hours: 6))) &&
      now.isBefore(d.add(const Duration(hours: 22)));
}

String tripWhen(Trip t) {
  final d = DateTime.parse(t.day);
  final other = d.difference(DateTime.now()).inDays.abs() > 300;
  return '${shortDay(d)}${other ? ' ${d.year}' : ''}${t.dep.isEmpty ? '' : ', ${t.dep}'}';
}

/// What is known today about a flight that has not left yet.
class TripNews {
  final Aircraft? own, inbound;

  /// How late the flight may leave because its plane still has to come in.
  final Duration? late;

  /// The plane comes in early enough, and it is surely this one.
  final bool fine;
  const TripNews(this.own, this.inbound, [this.late, this.fine = false]);

  String get lateText => late == null ? '' : tr('You may leave about {0} late', [leftText(late!)]);

  String text(Trip t) {
    final here = offline.airport(t.from);
    if (here == null) return '';
    if (own != null) return tr('Your plane is at {0} ({1})', [here.place, own!.reg.isEmpty ? own!.type : own!.reg]);
    final a = inbound;
    if (a == null) return '';
    final n = offline.flightLabel(a.callsign);
    if (a.onGround) return tr('Probably your plane: {0} has landed at {1}', [n, here.place]);
    final left = live.routeOf(a)?.timeLeft(a, a.atTime(DateTime.now()));
    return tr('Probably your plane: {0}{1}{2}', [n, left == null ? '' : tr(', lands in about {0}', [leftText(left)]), late == null ? '' : '. $lateText']);
  }
}

/// The delay when the plane coming in lands too late to leave on time. Taxiing,
/// unloading, cleaning and boarding take some 50 minutes, or 80 for a large
/// aircraft. Small delays are not worth a warning.
Duration? lateBy(DateTime dep, DateTime landing, {bool large = false}) {
  final m = landing.add(Duration(minutes: large ? 80 : 50)).difference(dep).inMinutes;
  return m < 20 ? null : Duration(minutes: (m / 5).round() * 5);
}

/// Looks at the departure airport for the aircraft of a coming flight.
Future<TripNews> lookForPlane(Trip t, Set<String> inbound) async {
  final a = offline.airport(t.from)!;
  final l = await live.around(a.at, 220);
  Aircraft? own, coming;
  for (final p in l) {
    final near = distanceKm(p.at, a.at) < 9;
    if (p.callsign == t.callsign && p.onGround && near) own = p;
    if (inbound.contains(p.callsign) && (!p.onGround || near)) {
      final r = live.routeOf(p);
      if (r != null && r.to.icao != t.from && !p.onGround) continue;
      if (coming == null || distanceKm(p.at, a.at) < distanceKm(coming.at, a.at)) coming = p;
    }
  }
  if (own != null || coming?.onGround == true || inbound.isEmpty) return TripNews(own, coming);
  // Not close yet: the numbers that can bring the plane are looked for everywhere.
  final now = DateTime.now(), dep = departure(t);
  final far = <(Aircraft, DateTime)>[];
  for (final p in await live.byCallsigns(inbound)) {
    final r = live.routeOf(p);
    if (p.onGround || r == null || !r.sure || r.to.icao != t.from) continue;
    final left = r.timeLeft(p, p.atTime(now));
    if (left != null && dep != null && left < dep.difference(now) + const Duration(hours: 5)) {
      far.add((p, now.add(left)));
    }
  }
  if (far.isEmpty) return TripNews(own, coming);
  far.sort((x, y) => x.$2.compareTo(y.$2));
  // With two on the way it is unknown which one it will be, so no warning.
  return TripNews(null, far.first.$1,
      far.length > 1 ? null : lateBy(dep!, far.first.$2, large: far.first.$1.category == 'A5'), far.length == 1);
}

/// Which half of the trips page is open.
final pastTrips = ValueNotifier<bool>(false);

void openTrips({bool past = false}) {
  pastTrips.value = past;
  goHome();
  tab.value = tripsTab;
}

/// Every way to put a trip in, in one place.
/// Every way to add a flight. In the history, [past], typing one in means a
/// flight that is over; a ticket says itself when it was.
void addTrip(BuildContext context, {bool past = false}) => showModalBottomSheet<void>(
    context: context,
    backgroundColor: pal.surface,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (c) => SafeArea(
        child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final (icon, name, note, page) in <(IconData, String, String, Widget Function())>[
                (Icons.confirmation_number_outlined, tr('Read my ticket'), tr('From a PDF, a picture or a barcode'), () => const TicketScreen()),
                (Icons.mail_outline_rounded, tr('From a message'), tr('A trip that somebody shared with you, or a booking email'), () => const TicketScreen(paste: true)),
                if (!past) (Icons.edit_outlined, tr('Type a flight in'), tr('With the flight number'), () => const TripEdit()),
                if (!past) (Icons.train_rounded, tr('A train'), tr('Before, between or after your flights'), () => const RailEdit()),
                (Icons.history_rounded, tr('A flight I took before'), tr('For your passport and your history'), () => const TripEdit(past: true)),
              ])
                ListTile(
                    minTileHeight: 64,
                    leading: Icon(icon, color: pal.accent, size: 26),
                    title: Text(name, style: txt(17, w: 700)),
                    subtitle: Text(note, style: txt(14, c: pal.muted)),
                    onTap: () {
                      Navigator.of(c).pop();
                      go(page());
                    }),
            ]))));

/// The one place for the person's flights: those to come, and the history.
class TripsScreen extends StatelessWidget {
  const TripsScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([store, watcher, live, pastTrips]),
      builder: (context, _) {
        final now = DateTime.now(), past = pastTrips.value;
        final gone = {for (final t in flown(now)) t.key};
        final next = [for (final t in store.trips) if (!gone.contains(t.key)) t];
        final rails = [for (final r in store.rails) if (!railOver(r, now)) r];
        final current = [for (final t in store.trips) if (t.who.isEmpty && const {Phase.airport, Phase.air, Phase.arrived}.contains(phaseOf(t, now))) t]
          ..sort((a, b) => departure(a)!.compareTo(departure(b)!));
        final rest = [for (final t in next) if (!current.any((c) => identical(c, t) || c.together(t))) t];
        return Page2(past ? tr('My history') : tr('Trips'), [
          Segments([tr('My trips'), tr('Past flights')], past ? 1 : 0, (i) => pastTrips.value = i == 1),
          const SizedBox(height: 14),
          ClashCard(past ? flown(now) : next),
          if (past)
            const HistoryView()
          else ...[
            if (next.isEmpty && rails.isEmpty && current.isEmpty && store.called.isEmpty)
              Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 16),
                  child: Text(
                      tr('Add a flight from your ticket. You are reminded the evening before, and told when your plane is at the airport.'),
                      style: txt(17, c: pal.muted))),
            // What one is in the middle of comes first, as one card.
            if (current.isNotEmpty) const Heading('Now'),
            for (final t in current) ...[
              MyFlightCard(t, menu: TripMenu(t, [for (final x in store.trips) if (x.together(t)) x])),
              if (!current.any((x) => x != t && connectionsOf(store.trips).any((c) => c.$1.key == t.key && c.$2.key == x.key)))
                if ([for (final (x, y) in connectionsOf(store.trips)) if (x.key == t.key) y].firstOrNull case final y?) ChangeRow(t, y),
            ],
            for (final (t, all) in together(store.called)) CalledOff(t, all),
            if (current.isNotEmpty && (rest.isNotEmpty || rails.isNotEmpty)) const Heading('Next trips'),
            ...mixedRows(rest, rails),
            const SizedBox(height: 18),
            BigButton(tr('Add a trip'), () => addTrip(context), icon: Icons.add_rounded, quiet: next.isNotEmpty),
            if (next.length > 1) ...[
              const SizedBox(height: 10),
              BigButton(tr('Share all of these'), () => go(ShareTrips(next)), quiet: true, icon: Icons.share_rounded),
            ],
          ],
        ], action: SquareButton(Icons.add_rounded, past ? tr('Add a flight you took') : tr('Add a trip'), () => addTrip(context, past: past), on: true));
      });
}

/// All coming flights in order, with the change of planes between them.
List<Widget> tripRows(List<Trip> l) {
  final rows = together(l);
  final change = {for (final (a, b) in connectionsOf([for (final (t, _) in rows) t])) a.key: b};
  return [
    for (final (t, all) in rows) ...[
      TripRow(t, all),
      if (change[t.key] case final b?) ChangeRow(t, b),
    ]
  ];
}

/// Flights and trains in one list, in the order in which they leave.
List<Widget> mixedRows(List<Trip> l, List<Rail> rails) {
  if (rails.isEmpty) return tripRows(l);
  final rows = together(l), change = {for (final (a, b) in connectionsOf([for (final (t, _) in rows) t])) a.key: b};
  final journeys = {for (final (t, _) in rows) t.key: journeyOf(t)};
  final far = DateTime(9999);
  final all = <(DateTime, List<Widget>)>[
    for (final (t, who) in rows) (departure(t) ?? far, [TripRow(t, who), if (change[t.key] case final b?) ChangeRow(t, b)]),
    for (final r in rails)
      (railLeaves(r) ?? far, [RailRow(r, journeys.values.where((j) => railsOf(j).any((x) => x.key == r.key)).firstOrNull ?? const [])]),
  ]..sort((a, b) => a.$1.compareTo(b.$1));
  return [for (final (_, w) in all) ...w];
}

/// Removes a flight for everybody in it, with a way back.
void removeTrips(BuildContext context, List<Trip> l, {bool past = false}) {
  final keys = {for (final t in l) t.key};
  final was = store.trips, before = store.past;
  store.change(() {
    store.trips = [for (final t in was) if (!keys.contains(t.key)) t];
    store.past = [for (final t in before) if (!keys.contains(t.key)) t];
  });
  sayUndo(
      tr('Trip deleted'),
      () => store.change(() {
            store.trips = [...store.trips, for (final t in was) if (keys.contains(t.key)) t];
            store.past = [...store.past, for (final t in before) if (keys.contains(t.key)) t];
          }));
}

String _line(Trip t) => [
      if (t.callsign.isNotEmpty) offline.flightLabel(t.callsign),
      if (t.who.isNotEmpty) t.who,
      tripWhen(t),
      tr('{0} to {1}', [offline.airport(t.from)?.place ?? t.from, offline.airport(t.to)?.place ?? t.to]),
    ].join(', ');

/// Saves flights after a look at those already there. A flight that is there
/// is filled up instead of added again, and the answer says how many were.
/// Nothing is saved, and the answer is null, when somebody goes back.
Future<int?> saveChecked(BuildContext context, List<Trip> l, {Set<String> instead = const {}, bool over = false}) async {
  final r = fitIn(l, [for (final t in [...store.trips, ...store.past]) if (!instead.contains(t.key)) t]);
  if (r.against.isNotEmpty) {
    final yes = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                backgroundColor: pal.raised,
                scrollable: true,
                title: Text(tr('These flights are at the same time'), style: txt(20, w: 700)),
                content: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                  Text(tr('Nobody can take both. Check the day, the time and the traveller.'), style: txt(16)),
                  for (final (a, b) in r.against.take(4)) ...[
                    const SizedBox(height: 14),
                    Text(_line(a), style: txt(16, w: 700)),
                    const SizedBox(height: 4),
                    Text(_line(b), style: txt(16, w: 700)),
                  ],
                ]),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Save anyway'), style: txt(16, w: 700))),
                  TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Go back and check'), style: txt(16, w: 700, c: pal.accent))),
                ]));
    if (yes != true) return null;
  }
  store.saveTrips(r.add, instead: {...instead, for (final t in r.drop) t.key}, over: over);
  return r.doubles;
}

/// Doubles and impossible pairs that are already in the list.
class ClashCard extends StatelessWidget {
  final List<Trip> l;
  const ClashCard(this.l, {super.key});

  @override
  Widget build(BuildContext context) {
    final all = clashes(l);
    if (all.isEmpty) return const SizedBox.shrink();
    return Container(
        margin: const EdgeInsets.only(bottom: 16),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        decoration: BoxDecoration(
            color: pal.raised, borderRadius: BorderRadius.circular(18), border: Border.all(color: pal.accent, width: 2)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Check these flights'), style: txt(19, w: 700)),
          for (final (a, b, c) in all.take(3)) ...[
            const SizedBox(height: 12),
            Text(c == Clash.same ? tr('The same flight twice') : tr('Both at the same time, for one traveller'),
                style: txt(15, w: 700, c: pal.accent)),
            for (final t in [a, b]) Padding(padding: const EdgeInsets.only(top: 4), child: Text(_line(t), style: txt(16))),
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 8, children: [
              if (c == Clash.same)
                Chip2(tr('Make it one'), true, () {
                  final over = store.past.any((x) => x.key == a.key || x.key == b.key);
                  store.saveTrips([joinTrips(a, b)], instead: {a.key, b.key}, over: over);
                })
              else
                for (final t in [a, b])
                  Chip2(
                      tr('Delete {0}', [t.callsign.isEmpty ? '${offline.airport(t.from)?.iata}–${offline.airport(t.to)?.iata}' : offline.flightLabel(t.callsign)]),
                      false, () => removeTrips(context, [t])),
            ]),
          ],
        ]));
  }
}

/// Change, share or delete, behind the three dots of a flight.
/// A flight that the airline called off: one quiet line, until the new one is in.
class CalledOff extends StatelessWidget {
  final Trip t;
  final List<Trip> all;
  const CalledOff(this.t, this.all, {super.key});

  Future<void> _new() async {
    final x = await Navigator.of(nav.currentContext!).push(MaterialPageRoute<Trip>(
        builder: (_) => TripEdit(draft: Trip('', t.day, '', '', t.from, t.to, who: t.who, alert: t.alert, home: t.home, lead: t.lead, ref: t.ref), people: [for (final x in all) x.who])));
    if (x != null) store.replaced(all, x);
  }

  @override
  Widget build(BuildContext context) {
    final who = whoText(all);
    return Container(
        margin: const EdgeInsets.only(top: 10),
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(18), border: Border.all(color: pal.line, width: 1.5)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr('Cancelled: {0} to {1}', [offline.airport(t.from)?.place ?? t.from, offline.airport(t.to)?.place ?? t.to]), style: txt(17, w: 700, c: pal.muted)),
          Text([offline.flightLabel(t.callsign), tripWhen(t), if (who.isNotEmpty) who].join(', '), style: txt(15, c: pal.muted)),
          Wrap(spacing: 4, children: [
            TextButton(onPressed: _new, child: Text(tr('Put in my new flight'), style: txt(15, w: 700, c: pal.accent))),
            TextButton(
                onPressed: () {
                  final was = store.called, keys = {for (final x in all) x.key};
                  store.change(() => store.called = [for (final x in was) if (!keys.contains(x.key)) x]);
                  sayUndo(tr('Removed'), () => store.change(() => store.called = was));
                },
                child: Text(tr('Remove'), style: txt(15, w: 700, c: pal.muted))),
          ]),
        ]));
  }
}

class TripMenu extends StatelessWidget {
  final Trip t;
  final List<Trip> all;
  final bool past;
  const TripMenu(this.t, this.all, {super.key, this.past = false});

  void _off() {
    store.callOff(all);
    sayUndo(tr('Off the map, without reminders'), () => store.change(() {
          final keys = {for (final x in all) x.key};
          store.called = [for (final x in store.called) if (!keys.contains(x.key)) x];
          store.trips = [...store.trips, ...all];
        }));
  }

  @override
  Widget build(BuildContext context) => PopupMenuButton<int>(
      tooltip: tr('Change, share or delete'),
      color: pal.raised,
      icon: Icon(Icons.more_vert_rounded, color: pal.muted),
      onSelected: (i) => switch (i) {
            0 => go(TripEdit(trip: t, past: past)),
            1 => go(ShareTrips(all)),
            3 => _off(),
            4 => MyWay.show([for (final x in all) if (x.who.isEmpty) x].firstOrNull ?? t),
            _ => removeTrips(context, all, past: past),
          },
      itemBuilder: (_) => [
            for (final (i, icon, s) in [
              (0, Icons.edit_outlined, tr('Change')),
              (1, Icons.share_rounded, tr('Share')),
              if (MyWay.count([for (final x in all) if (x.who.isEmpty) x].firstOrNull ?? t) > 1) (4, Icons.route_rounded, tr('Watch your flight again')),
              if (!past) (3, Icons.event_busy_rounded, tr('Cancelled by the airline')),
              (2, Icons.delete_outline_rounded, tr('Delete')),
            ])
              PopupMenuItem(
                  value: i,
                  child: Row(children: [
                    Icon(icon, color: pal.accent, size: 22),
                    const SizedBox(width: 12),
                    Text(s, style: txt(16, w: 600)),
                  ])),
          ]);
}

class TripRow extends StatelessWidget {
  final Trip t;

  /// The same flight for each person who takes it.
  final List<Trip> all;
  const TripRow(this.t, this.all, {super.key});

  @override
  Widget build(BuildContext context) {
    final a = offline.airport(t.from), b = offline.airport(t.to), now = DateTime.now();
    final plane = activeTrip(t, now) ? watcher.of(watcher.asFav(t)) : null;
    final r = plane == null || plane.onGround ? null : live.routeOf(plane);
    final left = r?.timeLeft(plane!, plane.atTime(now));
    final news = r != null
        ? left == null
            ? tr('In the air')
            : t.arr.isEmpty ? tr('Lands in about {0}', [leftText(left)]) : lateText(r.to, t.arr, now.add(left))
        : activeTrip(t, now) ? watcher.news[t.key]?.text(t) ?? '' : '';
    final who = whoText(all);
    final seats = [for (final x in all) if (x.seat.isNotEmpty) all.length > 1 ? '${nameOf(x.who)} ${x.seat}' : x.seat];
    final refs = {for (final x in all) if (x.ref.isNotEmpty) x.ref};
    return InkWell(
        onTap: () => go(TimelineScreen(t.key)),
        child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Flag(world.countryCode(b?.country), width: 32)),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('{0} to {1}', [a?.place ?? t.from, b?.place ?? t.to]), style: txt(18, w: 700)),
                Text([offline.flightLabel(t.callsign), tripWhen(t)].where((s) => s.isNotEmpty).join(', '), style: txt(15)),
                if (who.isNotEmpty) Text(who, style: txt(15, w: 600)),
                if (refs.isNotEmpty)
                  Text(tr('Booking reference {0}', [refs.join(', ')]), style: figure(15)),
                if (seats.isNotEmpty) Text(tr('Seat {0}', [seats.join(', ')]), style: txt(15, c: pal.muted)),
                if (news.isNotEmpty) Text(news, style: txt(15, w: 700, c: pal.accent)),
                const SizedBox(height: 8),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  if (r != null) Chip2(tr('See this flight'), true, () => go(FlightScreen(plane!))),
                  if (a != null && world.mapped.contains(a.icao))
                    Chip2(t.gate.isEmpty ? tr('Find my gate') : tr('Gate {0}', [t.gate]), false, () => go(GateScreen.trip(t))),
                  if (phaseOf(t, now) == Phase.arrived && world.mapped.contains(offline.airport(t.to)?.icao))
                    Chip2(tr('Luggage and exit'), true, () => go(GateScreen.trip(t, arriving: true))),
                  if (t.seat.isEmpty) Chip2(tr('Where to sit'), false, () => go(SeatScreen(trip: t))),
                  if (activeTrip(t, now)) Chip2(tr('On board'), false, () => go(OnboardScreen(trip: t))),
                ]),
              ])),
              Column(children: [
                TripMenu(t, all),
                TripStar([t], () => go(TripEdit(trip: t))),
              ]),
            ])));
  }
}

class TripEdit extends StatefulWidget {
  final Trip? trip;

  /// For a flight that is over.
  final bool past;
  /// What was read from a ticket; not saved yet.
  final Trip? draft;

  /// Everybody who takes it, when that is known already.
  final List<String>? people;
  const TripEdit({super.key, this.trip, this.past = false, this.draft, this.people});
  @override
  State<TripEdit> createState() => _TripEditState();
}

class _TripEditState extends State<TripEdit> {
  Trip? get _t => widget.trip ?? widget.draft;
  /// The same flight of everybody else in it.
  late final List<Trip> group = widget.trip == null
      ? const []
      : [for (final x in widget.past ? store.past : store.trips) if (x.together(widget.trip!)) x];
  late Set<String> people = widget.people != null ? {...widget.people!} : widget.trip == null ? {_t?.who ?? ''} : {for (final x in group) x.who, widget.trip!.who};
  final Map<String, TextEditingController> _seats = {};
  TextEditingController _seat(String who) => _seats[who] ??= TextEditingController(
      text: [for (final x in group) if (x.who == who) x.seat].firstOrNull ?? (who == _t?.who ? _t?.seat ?? '' : ''));
  late final ref = TextEditingController(text: _t?.ref ?? '');
  late final number = TextEditingController(
      text: _t == null ? '' : offline.flightLabel(_t!.callsign));
  late String callsign = _t?.callsign ?? '';
  late DateTime day = DateTime.tryParse(_t?.day ?? '') ??
      DateTime.now().add(Duration(days: widget.past ? -1 : 1));
  late String dep = _t?.dep ?? '', arr = _t?.arr ?? '';
  late Airport? from = _t == null ? null : offline.airport(_t!.from);
  late Airport? to = _t == null ? null : offline.airport(_t!.to);
  late bool alert = _t?.alert ?? true;

  /// What is known of the flight itself stays, while its times stay.
  bool get _same => _t != null && _t!.dep == dep && _t!.callsign == callsign && _t!.day == dayKey(day);

  @override
  void dispose() {
    number.dispose();
    ref.dispose();
    for (final c in _seats.values) {
      c.dispose();
    }
    super.dispose();
  }

  /// The built-in list usually knows where a flight number goes.
  void _number(String s) => setState(() {
        final l = offline.callsignsFor(s);
        callsign = l.isEmpty ? '' : l.first;
        for (final c in l) {
          final stops = offline.routes.find(c);
          if (stops.length < 2) continue;
          callsign = c;
          from = offline.airport(stops.first);
          // An out-and-back number is taken for its first leg.
          to = offline.airport(stops.last == stops.first ? stops[1] : stops.last);
          return;
        }
      });

  Future<void> _time(bool leaving) async {
    final now = leaving ? dep : arr;
    final m = RegExp(r'^(\d+):(\d+)$').firstMatch(now);
    final t = await showTimePicker(
        context: context,
        initialTime: m == null
            ? const TimeOfDay(hour: 12, minute: 0)
            : TimeOfDay(hour: int.parse(m[1]!), minute: int.parse(m[2]!)));
    if (t == null) return;
    final s = '${'${t.hour}'.padLeft(2, '0')}:${'${t.minute}'.padLeft(2, '0')}';
    setState(() => leaving ? dep = s : arr = s);
  }

  Widget _row(IconData i, String label, String value, VoidCallback tap) => InkWell(
      onTap: tap,
      child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
          child: Row(children: [
            Icon(i, color: pal.accent),
            const SizedBox(width: 12),
            Expanded(child: Text(label, style: txt(16))),
            const SizedBox(width: 12),
            Flexible(
                child: Text(value.isEmpty ? tr('Choose') : value,
                    textAlign: TextAlign.right,
                    style: txt(16, w: 700, c: value.isEmpty ? pal.muted : pal.ink))),
          ])));

  Future<void> _port(bool leaving) async {
    final a = await Navigator.of(context).push(MaterialPageRoute<Airport>(
        builder: (_) => PickAirport(leaving ? tr('Leaves from') : tr('Goes to'))));
    if (a != null) setState(() => leaving ? from = a : to = a);
  }

  Future<void> _save() async {
    if (callsign.isEmpty && !widget.past) return say(tr('Type the flight number first'));
    if (from == null || to == null) return say(tr('Choose both airports'));
    if (dep.isEmpty && !widget.past) return say(tr('Choose the departure time on your ticket'));
    final d = '${day.year}-${'${day.month}'.padLeft(2, '0')}-${'${day.day}'.padLeft(2, '0')}';
    final l = [
      for (final who in people)
        () {
          final old = [for (final x in group) if (x.who == who) x].firstOrNull ?? widget.trip;
          return Trip(callsign, d, dep, arr, from!.icao, to!.icao,
              who: who, alert: alert, gate: old?.gate ?? '', gateIn: old?.gateIn ?? '',
              seat: _seat(who).text.trim().toUpperCase(), home: _t?.home, lead: _t?.lead, term: _t?.term ?? '', termIn: _t?.termIn ?? '',
              ref: ref.text.trim().toUpperCase(),
              off: _same ? _t!.off : 0, due: _same ? _t!.due : 0, landed: _same ? _t!.landed : 0, wait: _same ? _t!.wait : 0, said: _same && _t!.said);
        }()
    ];
    final out = {for (final x in group) x.key, if (widget.trip != null) widget.trip!.key, for (final x in l) x.key};
    final n = await saveChecked(context, l, instead: out, over: widget.past);
    if (n == null || !mounted) return;
    if (n > 0) say(tr('Already there, so not added twice'));
    if (alert && !widget.past) Native.askNotify();
    Navigator.of(context).pop(l.first);
  }

  @override
  Widget build(BuildContext context) =>
      Page2(widget.draft != null ? tr('Check your flight') : widget.trip == null ? tr('Add a flight') : tr('Flight'), [
        const SizedBox(height: 10),
        TextField(
            controller: number,
            autofocus: callsign.isEmpty && !widget.past,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.characters,
            onChanged: _number,
            style: figure(22),
            decoration: InputDecoration(
                labelText: widget.past ? tr('Flight number (optional)') : tr('Flight number'), labelStyle: txt(15, c: pal.muted), hintText: 'ME 212')),
        const SizedBox(height: 8),
        _row(Icons.calendar_today_rounded, tr('Day'),
            widget.past ? dayText(day) : tripWhen(Trip('', day.toIso8601String().substring(0, 10), '', '', '', ''))
                .replaceAll(', ', ''), () async {
          final now = DateTime.now();
          final d = await showDatePicker(
              context: context,
              initialDate: widget.past ? (day.isAfter(now) ? now : day) : day,
              firstDate: DateTime(1950),
              lastDate: widget.past ? now : now.add(const Duration(days: 400)));
          if (d != null) setState(() => day = d);
        }),
        _row(Icons.flight_takeoff_rounded, tr('Leaves from'),
            from == null ? '' : '${from!.place} (${from!.code})', () => _port(true)),
        _row(Icons.flight_land_rounded, tr('Goes to'),
            to == null ? '' : '${to!.place} (${to!.code})', () => _port(false)),
        if (!widget.past) _row(Icons.schedule_rounded, tr('Departure on the ticket'), dep, () => _time(true)),
        if (!widget.past) _row(Icons.schedule_rounded, tr('Arrival on the ticket'), arr, () => _time(false)),
        const SizedBox(height: 8),
        Heading(tr('Who is travelling?')),
        WhoPicker(people, (v) => setState(() => people = v)),
        const SizedBox(height: 8),
        for (final who in people)
          TextField(
              key: ValueKey('seat $who'),
              controller: _seat(who),
              autocorrect: false,
              textCapitalization: TextCapitalization.characters,
              style: txt(16),
              decoration: InputDecoration(
                  labelText: people.length > 1 ? tr('Seat of {0} (optional)', [nameOf(who)]) : tr('Seat (optional)'),
                  labelStyle: txt(15, c: pal.muted), hintText: '14A')),
        const SizedBox(height: 8),
        TextField(
            controller: ref,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.characters,
            style: figure(17),
            decoration: InputDecoration(
                labelText: tr('Booking reference (optional)'), labelStyle: txt(15, c: pal.muted), hintText: 'K7XQ2M')),
        const SizedBox(height: 8),
        if (!widget.past) SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: alert,
            onChanged: (v) => setState(() => alert = v),
            title: Text(tr('Remind and alert me'), style: txt(16, w: 700)),
            subtitle: Text(
                Platform.isAndroid && store.background
                    ? tr('The evening before, when your plane is at the airport, at take-off and at landing.')
                    : Platform.isIOS && store.background
                        ? tr('The evening before and on the day. Take-off and landing while PilgrimWings is open.')
                        : tr('Works while PilgrimWings is open'),
                style: txt(14, c: pal.muted))),
        const SizedBox(height: 6),
        if (!widget.past) Text(
            tr('Kept only on this device, encrypted. Which aircraft will fly is not public in advance, so the app tells you when it really sees your flight number at the airport. Always follow the airline and the airport screens for changes.'),
            style: txt(14, c: pal.muted)),
        const SizedBox(height: 18),
        BigButton('Save', _save),
        if (widget.trip != null) ...[
          const SizedBox(height: 10),
          BigButton(tr('Share'), () => go(ShareTrips([widget.trip!])), quiet: true, icon: Icons.share_rounded),
          const SizedBox(height: 10),
          BigButton(tr('Delete this trip'), () {
            removeTrips(context, group.isEmpty ? [widget.trip!] : group, past: widget.past);
            Navigator.of(context).pop();
          }, quiet: true, icon: Icons.delete_outline_rounded),
        ],
      ]);
}

/// Every listed flight from one airport to another, and which are flying now.
class RouteScreen extends StatefulWidget {
  final Airport? from, to;
  const RouteScreen({super.key, this.from, this.to});
  @override
  State<RouteScreen> createState() => _RouteScreenState();
}

class _RouteScreenState extends State<RouteScreen> {
  late Airport? from = widget.from, to = widget.to;
  List<String> found = const [];
  bool all = false;

  @override
  void initState() {
    super.initState();
    _look();
  }

  void _look() {
    found = from == null || to == null
        ? const []
        : offline.routes.between(from!.icao, to!.icao);
    all = false;
    WidgetsBinding.instance.addPostFrameCallback((_) { if (mounted) _flying(); });
  }

  Future<void> _pick(bool leaving) async {
    final a = await Navigator.of(context).push(MaterialPageRoute<Airport>(
        builder: (_) => PickAirport(leaving ? tr('From') : tr('To'))));
    if (a == null) return;
    setState(() {
      leaving ? from = a : to = a;
      _look();
    });
  }

  Widget _end(String label, Airport? a, bool leaving) => Expanded(
      child: Material(
          color: pal.raised,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _pick(leaving),
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(label, style: txt(14, c: pal.muted)),
                    Text(a?.code ?? '···', style: figure(26)),
                    Text(a?.place ?? tr('Choose an airport'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: txt(14, c: pal.muted)),
                  ])))));

  final Map<String, Aircraft> now = {};
  bool looking = false;
  int _n = 0;

  /// Which of these flights are in the air. All are asked in one question.
  Future<void> _flying() async {
    final mine = ++_n, l = found.take(120).toSet();
    now.clear();
    if (l.isEmpty) return;
    setState(() => looking = true);
    final got = await live.byCallsigns(l);
    if (!mounted || mine != _n) return;
    setState(() {
      looking = false;
      for (final a in got) {
        final r = live.routeOf(a);
        if (!a.onGround && (r == null || r.to.icao == to?.icao)) now[a.callsign] = a;
      }
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([live, store]),
      builder: (context, _) {
        final byLine = <String, List<String>>{};
        for (final c in found) {
          (byLine[c.substring(0, 3)] ??= []).add(c);
        }
        final lines = byLine.keys.toList()
          ..sort((a, b) => byLine[b]!.length.compareTo(byLine[a]!.length));
        return Page2('Search by route', [
          const SizedBox(height: 12),
          Row(children: [
            _end(tr('From'), from, true),
            const SizedBox(width: 8),
            _end(tr('To'), to, false),
          ]),
          const SizedBox(height: 10),
          BigButton('Turn around', () => setState(() {
                final t = from;
                from = to;
                to = t;
                _look();
              }), quiet: true, icon: Icons.swap_horiz_rounded),
          if (from != null && to != null) ...[
            Heading(found.isEmpty
                ? tr('No direct flight in the list')
                : '${lines.length} ${lines.length == 1 ? 'airline' : 'airlines'}, ${distText(distanceKm(from!.at, to!.at))}'),
            if (found.isNotEmpty) ...[
              Text(tr('Tap a flight to follow it or add it to your trips.'), style: txt(16)),
              Heading(tr('In the air now')),
              if (looking) Text(tr('Searching live flights'), style: txt(15, c: pal.muted)),
              if (!looking && now.isEmpty) Text(tr('None at this moment'), style: txt(15, c: pal.muted)),
              for (final a in now.values)
                Row(children: [
                  Expanded(
                      child: PlaneRow(a,
                          right: switch (live.routeOf(a)?.timeLeft(a, a.atTime(DateTime.now()))) {
                            final d? => tr('lands in {0}', [leftText(d)]),
                            _ => null
                          })),
                  StarButton(FavKind.flight, a.callsign),
                ]),
              const SizedBox(height: 12),
              BigButton(tr('Watch this route on the map'), () {
                filter.set(() {
                  filter.clear();
                  filter.from = from;
                  filter.to = to;
                });
                selected.value = null;
                tab.value = 0;
                goHome();
                mainCamera.fit(greatCircle(from!.at, to!.at), closest: 7, side: 50);
              }, quiet: true, icon: Icons.map_outlined),
              FlightFacts(from: from, to: to),
              Heading(tr('All flights on this route')),
            ],
            for (final l in lines.take(all ? 100 : 12)) ...[
              const SizedBox(height: 14),
              Row(children: [
                AirlineBadge(l, size: 30),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(offline.airlines[l]?.name ?? l, style: txt(16, w: 700))),
              ]),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final c in byLine[l]!.take(all ? 200 : 14))
                  Chip2(offline.flightLabel(c), now.containsKey(c), () => go(RouteFlight(c, from!, to!, now[c]))),
              ]),
            ],
            if (lines.length > 12 || byLine.values.any((v) => v.length > 14))
              Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: BigButton(all ? tr('Show fewer') : tr('Show all'),
                      () => setState(() => all = !all), quiet: true)),
            const SizedBox(height: 14),
            Text(
                world.routesFrom == null
                    ? tr('From the built-in public list, which may include seasonal or ended flights.')
                    : tr('From the built-in public list of {0}, which may include seasonal or ended flights.', [dayText(world.routesFrom!)]),
                style: txt(14, c: pal.muted)),
          ],
        ]);
      });
}

/// One flight number of a route: follow it, add it to a trip, or see it now.
class RouteFlight extends StatelessWidget {
  final String cs;
  final Airport from, to;
  final Aircraft? now;
  const RouteFlight(this.cs, this.from, this.to, this.now, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final line = offline.airlineOf(cs), km = distanceKm(from.at, to.at), a = now;
        final left = a == null ? null : live.routeOf(a)?.timeLeft(a, a.atTime(DateTime.now()));
        return Page2(offline.flightLabel(cs), [
          Row(children: [
            AirlineBadge(cs.substring(0, 3), size: 40),
            const SizedBox(width: 12),
            Expanded(child: Text(line?.name ?? '', style: txt(18, w: 700))),
          ]),
          const SizedBox(height: 10),
          Text(tr('{0} to {1}', [from.place, to.place]), style: txt(20, w: 700)),
          Text('${distText(km)}, ${tr('about {0} in the air', [leftText(airTime(km))])}', style: txt(16, c: pal.muted)),
          const SizedBox(height: 12),
          Text(
              a == null
                  ? tr('Not in the air right now')
                  : left == null ? tr('In the air now') : tr('In the air now, lands in about {0}', [leftText(left)]),
              style: txt(17, w: 700, c: pal.accent)),
          const SizedBox(height: 18),
          if (a != null) ...[
            BigButton(tr('See this flight'), () => go(FlightScreen(a)), icon: Icons.flight_rounded),
            const SizedBox(height: 10),
          ],
          FollowButton(FavKind.flight, cs),
          const SizedBox(height: 10),
          BigButton(tr('Add to my trips'), () {
            final d = DateTime.now().add(const Duration(days: 1));
            go(TripEdit(draft: Trip(cs, d.toIso8601String().substring(0, 10), '', '', from.icao, to.icao)));
          }, quiet: true, icon: Icons.work_outline_rounded),
          const SizedBox(height: 10),
          BigButton(tr('Where to sit'), () => go(SeatScreen(type: a?.type ?? '', callsign: cs)), quiet: true,
              icon: Icons.airline_seat_recline_normal_rounded),
          const SizedBox(height: 14),
          FlightFacts(callsign: cs, type: a?.type ?? '', from: from, to: to),
          const SizedBox(height: 14),
          Text(tr('A flight that you follow is kept under Favourites. You can be told when it takes off and lands.'),
              style: txt(14, c: pal.muted)),
        ]);
      });
}
