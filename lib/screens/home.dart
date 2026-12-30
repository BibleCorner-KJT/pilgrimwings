// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../i18n.dart';
import '../live.dart';
import '../map_view.dart';
import '../offline.dart';
import '../people.dart';
import '../feasts.dart';
import '../pilgrim.dart';
import '../store.dart';
import '../facts.dart';
import '../ground.dart';
import '../planet.dart';
import '../widgets.dart';
import '../world.dart';
import 'city.dart';
import 'connect.dart';
import 'family.dart';
import 'find.dart';
import 'flight.dart';
import 'games.dart';
import 'aloft.dart';
import 'gate.dart';
import 'history.dart';
import 'lists.dart';
import 'map_screen.dart';
import 'note.dart';
import 'official.dart';
import 'onboard.dart';
import 'passport.dart';
import 'road.dart';
import 'pilgrim.dart';
import 'rail.dart';
import 'people.dart';
import 'sky.dart';
import 'timeline.dart';
import 'trips.dart';

/// "in 5 days", "tomorrow", "in 3 h 20 min"
String untilText(DateTime at, DateTime now) {
  final d = at.difference(now);
  if (d.inHours >= 48) return tr('in {0} days', [(d.inHours / 24).round()]);
  if (d.inHours >= 24) return tr('in {0} hours', [d.inHours]);
  return d.isNegative ? tr('now') : tr('in {0}', [leftText(d)]);
}

/// What matters today: the next journey, or the world when there is none.
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  Timer? _t;
  final Map<String, Weather?> _wx = {};

  @override
  void initState() {
    super.initState();
    _t = Timer.periodic(const Duration(seconds: 30), (_) { if (mounted) setState(() {}); });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Weather? _weather(Airport a) {
    if (!_wx.containsKey(a.icao)) {
      _wx[a.icao] = null;
      live.weather(a).then((w) { if (mounted) setState(() => _wx[a.icao] = w); });
    }
    return _wx[a.icao];
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([store, watcher, tab, mainCamera]),
      builder: (context, _) {
        final now = DateTime.now(), t = nextTrip(now);
        final others = [
          for (final f in store.favs)
            if (f.kind != FavKind.airport)
              // One's own flight has its card above.
              if (t == null || f.id != t.callsign)
                if (watcher.of(f) case final a? when !a.onGround) (f, a)
        ];
        return Page2('KJT PilgrimWings™\u200E', [
          const UpdateNote(),
          if (store.askNetwork)
            _card([
              Text(tr('Find more planes, faster?'), style: txt(18, w: 700)),
              const SizedBox(height: 6),
              Text(tr('A mistake in the app may have switched the second plane network off. With it, planes load faster and more of them are seen. adsb.fi then learns the same as adsb.lol: which part of the map you look at, and which flights you follow.'), style: txt(15, c: pal.muted)),
              const SizedBox(height: 12),
              BigButton('Use both networks', () => store.network(true)),
              const SizedBox(height: 8),
              BigButton('Only one', () => store.network(false), quiet: true),
            ]),
          for (final p in store.people)
            if (passportText(p, now) case final x when x.isNotEmpty)
              _card([
                Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Icon(Icons.import_contacts_rounded, color: emergencyInk),
                  const SizedBox(width: 12),
                  Expanded(child: Text(x, style: txt(16, w: 700))),
                ])
              ], on: () => go(PersonEdit(p))),
          if (t != null) _journey(t, now) else _noTrip(),
          for (final (f, a) in others.take(3)) _flying(f, a, now),
          if (feastsAround(now) case final l when l.isNotEmpty) ...[
            const Heading('Feasts on your way'),
            for (final (f, d, _) in l.take(3)) FeastRow(f, d),
          ],
          const SizedBox(height: 18),
          _actions(),
          if (t == null || phaseOf(t, now) == Phase.before) ..._world(now),
        ], back: false);
      });

  Widget _card(List<Widget> l, {VoidCallback? on, Color? color, Widget? top}) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Material(
          color: color ?? pal.raised,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
              onTap: on,
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (top != null) top,
                Padding(
                    padding: EdgeInsets.fromLTRB(20, top == null ? 20 : 16, 20, 20),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: l)),
              ]))));

  Widget _port(Airport a, String time, bool right) => Expanded(
      child: Column(crossAxisAlignment: right == (Directionality.of(context) == TextDirection.ltr) ? CrossAxisAlignment.end : CrossAxisAlignment.start, children: [
        Text(a.code, style: figure(38, h: 1.1)),
        Text(a.place, maxLines: 1, overflow: TextOverflow.ellipsis, style: txt(15, c: pal.muted)),
        if (time.isNotEmpty) Text(time, style: figure(19)),
      ]));

  Widget _journey(Trip t, DateTime now) {
    final a = offline.airport(t.from)!, b = offline.airport(t.to)!;
    final d = departure(t)!, land = landingOf(t)!, p = phaseOf(t, now);
    final plane = watcher.of(watcher.asFav(t));
    final everybody = whoText([for (final x in store.trips) if (x.together(t)) x]);
    final head = switch (p) {
      Phase.before || Phase.soon => '${offline.flightLabel(t.callsign)} ${untilText(d, now)}',
      Phase.airport => d.isAfter(now) ? tr('Leaves {0}', [untilText(d, now)]) : t.who.isEmpty ? tr('You are on this flight') : tr('Leaving now'),
      Phase.air => tr('In the air'),
      _ => tr('Arrived in {0}', [b.place]),
    };
    final news = watcher.news[t.key]?.text(t) ?? '';
    final next = [for (final (x, y) in connectionsOf(store.trips)) if (x.key == t.key) y].firstOrNull;
    final wa = _weather(a), wb = _weather(b);
    Widget sky(Airport x, Weather? w) => Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(children: [
          if (w != null) SymbolIcon(w.icon, size: 28),
          const SizedBox(width: 10),
          Expanded(child: Text('${x.place}: ${w == null ? tr('no weather report') : weatherText(w)}', style: txt(15))),
        ]));
    final shape = offline.shapeFor(plane?.type ?? '', plane?.category ?? 'A3'), seen = CityBand.has(a, b);
    return _card(top: seen ? CityBand(a, b, t.dep, t.arr, PlaneIcon(shape, size: 38, turn: 90, color: Colors.white)) : null, [
      Text(head, style: txt(26, w: 700, h: 1.15, c: pal.accent)),
      // The number is always there: it is what one needs at the airport.
      if (p != Phase.before && p != Phase.soon) Text(offline.flightLabel(t.callsign), style: figure(22)),
      Text(tripWhen(t), style: txt(16, c: pal.muted)),
      if (everybody.isNotEmpty) Text(everybody, style: txt(16, w: 600)),
      if (!seen) ...[
        const SizedBox(height: 14),
      // Flights are written from left to right in every language.
      Row(textDirection: TextDirection.ltr, crossAxisAlignment: CrossAxisAlignment.start, children: [
        _port(a, t.dep, false),
        Padding(
            padding: const EdgeInsets.only(top: 6),
            child: PlaneIcon(shape,
                size: 38, turn: 90, color: pal.accent)),
        _port(b, t.arr, true),
      ]),
      ],
      TakeOffCard(t),
      if (t.ref.isNotEmpty)
        Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text(tr('Booking reference {0}', [t.ref]), style: figure(16))),
      if (p == Phase.soon || p == Phase.airport)
        DayCard(t, a, d, p, key: ValueKey('day ${t.key}'))
      else if (t.seat.isNotEmpty || t.gate.isNotEmpty)
        Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Text([if (t.gate.isNotEmpty) tr('Gate {0}', [t.gate]), if (t.seat.isNotEmpty) tr('Seat {0}', [t.seat])].join(', '),
                style: figure(18))),
      if (news.isNotEmpty && p != Phase.air && p != Phase.arrived)
        Padding(padding: const EdgeInsets.only(top: 10), child: Text(news, style: txt(16, w: 700, c: pal.accent))),
      ...switch (p) {
        Phase.before => const <Widget>[],
        Phase.soon => [
            const SizedBox(height: 4),
            sky(a, wa),
            sky(b, wb),
          ],
        Phase.airport => [
            const SizedBox(height: 14),
            if (now.isAfter(d) && t.who.isEmpty) ...[
              BigButton('On board', () => go(OnboardScreen(trip: t)), icon: Icons.airline_seat_recline_normal_rounded),
              const SizedBox(height: 10),
            ],
            if (world.mapped.contains(a.icao))
              BigButton(t.gate.isEmpty ? tr('Find my gate') : tr('Way to gate {0}', [t.gate]),
                  () => go(GateScreen.trip(t)),
                  quiet: now.isAfter(d) && t.who.isEmpty, icon: Icons.door_front_door_outlined),
            sky(b, wb),
          ],
        Phase.air => [
            const SizedBox(height: 10),
            Text(tr('Lands {0}{1}', [untilText(land, now), zoneTime(b, now) == null ? '' : tr('. It is {0} there', [clock(zoneTime(b, now)!)])]),
                style: txt(17, w: 600)),
            const SizedBox(height: 14),
            BigButton(t.who.isEmpty ? tr('Where am I?') : tr('See the flight'),
                () => go(t.who.isEmpty || plane == null ? OnboardScreen(trip: t) : FlightScreen(plane)),
                icon: Icons.public_rounded),
          ],
        _ => [
            const SizedBox(height: 14),
            if (t.who.isEmpty)
              BigButton('Tell them I arrived safely', () async {
                if (!await Native.share(tr('I have arrived safely in {0}. Thank God.', [b.place]))) say(tr('Copied. Paste it in a message.'));
              }, icon: Icons.send_rounded),
            if (next == null && world.mapped.contains(b.icao)) ...[
              const SizedBox(height: 10),
              BigButton('Luggage and exit', () => go(GateScreen.trip(t, arriving: true)), quiet: true, icon: Icons.luggage_rounded),
            ],
            if (t.who.isEmpty) DoorButton(b, now: true),
          ],
      },
      if (store.dataKey.isNotEmpty && p != Phase.before && t.callsign.isNotEmpty) OfficialCard(t, key: ValueKey(t.key)),
      if (next != null) ChangeRow(t, next),
      const SizedBox(height: 12),
      BigButton(tr('Prepare the Way'), () => go(TimelineScreen(t.key)),
          quiet: true, icon: Icons.timeline_rounded),
    ]);
  }

  Widget _noTrip() => Padding(
      padding: const EdgeInsets.only(top: 8),
      child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: SizedBox(
              height: 270,
              child: Stack(children: [
                // The same map as on its own page, only to look at here.
                if (tab.value == homeTab) IgnorePointer(child: MapView(_little, key: ValueKey(mainCamera.mid))),
                Positioned.fill(
                    child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                            onTap: () => tab.value = 0,
                            child: Semantics(button: true, label: tr('Open the map'))))),
                Positioned(
                    left: 14, bottom: 14,
                    child: IgnorePointer(
                        child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                            decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(12)),
                            child: ListenableBuilder(
                                listenable: Listenable.merge([live, planet]),
                                builder: (_, __) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(
                                    live.planes.isEmpty
                                        ? tr('Open the map')
                                        : tr('{0} planes in the air on your map', [thousands(live.planes.values.where((a) => !a.onGround).length)]),
                                    style: txt(15, w: 700)),
                                  const WorldCount(),
                                ]))))),
              ]))));

MapCamera? _small;
  Offset? _at;

  /// Always the place where the person left the big map.
  MapCamera get _little {
    if (_small == null || _at != mainCamera.mid) {
      _at = mainCamera.mid;
      _small = MapCamera(mainCamera.centre, (mainCamera.zoom + .5).clamp(3, 9).toDouble());
    }
    return _small!;
  }


  Widget _flying(Favourite f, Aircraft a, DateTime now) {
    final r = live.routeOf(a), left = r?.timeLeft(a, a.atTime(now)), pickup = pickupText(f, a, now);
    return _card([
      Text('${f.who.isNotEmpty ? f.who : f.kind == FavKind.flight ? offline.flightLabel(f.id) : f.id}${left == null ? tr(' is in the air') : tr(' lands in about {0}', [leftText(left)])}',
          style: txt(18, w: 700)),
      if (r != null) ...[
        const SizedBox(height: 10),
        RouteLine(r, r.progress(a.atTime(now)), offline.shapeFor(a.type, a.category), size: 26),
      ],
      if (pickup.isNotEmpty) PickupNote(pickup),
    ], on: () => go(FlightScreen(a)));
  }

  Widget _actions() {
    final l = <(IconData, String, VoidCallback)>[
      (Icons.add_rounded, tr('Add a trip'), () => addTrip(context)),
      (Icons.door_front_door_outlined, tr('Find my gate'), () => go(const PickAirport('Which airport?', gates: true))),
      (Icons.airline_seat_recline_normal_rounded, tr('On board'), () => go(const OnboardScreen())),
      (Icons.import_contacts_rounded, tr('My passport'), () => go(const PassportScreen())),
      (Icons.view_in_ar_rounded, tr('Sky view'), () => go(const SkyScreen())),
      (Icons.church_outlined, tr('Pilgrim Mode'), () => go(const PilgrimScreen())),
      (Icons.extension_rounded, tr('Games'), () => go(const GamesScreen())),
    ];
    return LayoutBuilder(builder: (_, b) {
      final w = (b.maxWidth - 10) / 2;
      return Wrap(spacing: 10, runSpacing: 10, children: [
        for (final (icon, name, on) in l)
          SizedBox(
              width: name == l.last.$2 && l.length.isOdd ? b.maxWidth : w,
              child: Material(
                  color: pal.raised,
                  borderRadius: BorderRadius.circular(20),
                  child: InkWell(
                      borderRadius: BorderRadius.circular(20),
                      onTap: on,
                      child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Icon(icon, color: pal.accent, size: 28),
                            const SizedBox(height: 10),
                            Text(tr(name), style: txt(16, w: 700)),
                          ]))))),
      ]);
    });
  }

  List<Widget> _world(DateTime now) {
    // The most unusual first, and not five of the same kind.
    final rare = <(Aircraft, Special, String)>[
      for (final a in live.planes.values)
        if (!a.onGround)
          if (specialOf(a) case (final k, final why)?) (a, k, why)
    ]..sort((x, y) => x.$2.index - y.$2.index);
    final some = <(Aircraft, Special, String)>[];
    for (final x in rare) {
      if (some.where((y) => y.$2 == x.$2).length < (x.$2 == Special.military ? 1 : 2)) some.add(x);
      if (some.length == 5) break;
    }
    final own = flown(now, who: ''), f = Flown.of(own);
    // On the feast of a holy place, that place is the one of the day.
    final feast = Feast.coming(pilgrim.places, now, days: 1).where((x) => x.$2 == DateTime(now.year, now.month, now.day)).firstOrNull?.$1;
    final h = feast?.place ?? (pilgrim.places.isEmpty ? null : pilgrim.ofDay(now));
    return [
      if (some.isNotEmpty) const Heading('Special planes near your map'),
      for (final (a, k, why) in some) PlaneRow(a, right: specialName(k), note: why),
      if (h != null) ...[
        const Heading('Place of the day'),
        InkWell(
            onTap: () => go(HolyScreen(h)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Padding(padding: EdgeInsets.only(top: 4), child: CrossIcon(size: 32)),
              const SizedBox(width: 14),
              Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(h.title, style: txt(17, w: 700)),
                if (feast != null) Text(tr('Today is the feast: {0}', [feast.name]), style: txt(15, w: 650, c: pal.accent)),
                Text(h.words, maxLines: 3, overflow: TextOverflow.ellipsis, style: txt(15, c: pal.muted)),
              ])),
            ])),
      ],
      if (f.flights > 0) ...[
        const Heading('Your travels'),
        InkWell(
            onTap: () => go(const PassportScreen()),
            child: Stats([
              (tr('Flights'), '${f.flights}'), (tr('Countries'), '${f.countries.length}'), (tr('Distance'), distText(f.km)),
            ])),
      ],
    ];
  }
}

/// The day of the journey at a glance: when to leave, boarding, the gate, the
/// walk to it and the seat. Each part opens its own page.
class DayCard extends StatefulWidget {
  final Trip t;
  final Airport a;
  final DateTime leaves;
  final Phase phase;
  const DayCard(this.t, this.a, this.leaves, this.phase, {super.key});
  @override
  State<DayCard> createState() => _DayCardState();
}

class _DayCardState extends State<DayCard> {
  AirMap? m;

  @override
  void initState() {
    super.initState();
    if (!world.mapped.contains(widget.a.icao)) return;
    m = world.airMap(widget.a.icao, () {});
    if (m == null) world.readMap(widget.a.icao).then((x) { if (mounted) setState(() => m = x); });
  }

  /// Minutes from security, or else from the door, to the gate.
  (int, String)? get _walk {
    final x = m;
    if (x == null || widget.t.gate.isEmpty) return null;
    final g = findGates(x, widget.t.gate);
    if (g.length != 1) return null;
    final l = closestPlaces(widget.a, x, g.first.$2);
    for (final k in const ['check', 'exit']) {
      for (final (p, _) in l) {
        if (p.kind == k) return (walkBetween(widget.a, x, p.pos, g.first.$2), k);
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.t, a = widget.a, d = widget.leaves;
    String at(int before) => clock(zoneTime(a, d.subtract(Duration(minutes: before))) ?? d);
    void gate() => go(GateScreen.trip(t));
    final mapped = world.mapped.contains(a.icao);
    final l = <(IconData, String, String, VoidCallback?)>[
      if (widget.phase == Phase.soon)
        t.home == null
            ? (Icons.route_rounded, tr('Leave home'), tr('Work it out'), () => go(RoadScreen(t.key)))
            : (Icons.home_rounded, tr('Leave home'), at(leadMinutes(t) + roadMinutes(t)!), () => go(TimelineScreen(t.key))),
      (Icons.groups_rounded, tr('Boarding'), tr('about {0}', [at(isAbroad(t) ? 45 : 30)]), () => go(TimelineScreen(t.key))),
      (Icons.door_front_door_outlined, tr('Gate'), t.gate.isEmpty ? (mapped ? tr('Find') : tr('Not known yet')) : t.gate, mapped ? gate : null),
      if (_walk case (final n, final k)?)
        (Icons.directions_walk_rounded, k == 'check' ? tr('From security') : tr('From the entrance'), tr('{0} min', [n]), gate),
      if (t.seat.isNotEmpty) (Icons.airline_seat_recline_normal_rounded, tr('Seat'), t.seat, null),
    ];
    return Padding(
        padding: const EdgeInsets.only(top: 14, bottom: 4),
        child: LayoutBuilder(builder: (_, b) {
          final w = (b.maxWidth - 8) / 2;
          return Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (i, (icon, name, value, on)) in l.indexed)
              SizedBox(
                  width: l.length.isOdd && i == 0 ? b.maxWidth : w,
                  child: Material(
                      color: pal.surface,
                      borderRadius: BorderRadius.circular(16),
                      child: InkWell(
                          borderRadius: BorderRadius.circular(16),
                          onTap: on,
                          child: Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              child: Row(children: [
                                Icon(icon, color: pal.accent, size: 24),
                                const SizedBox(width: 10),
                                Expanded(
                                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                  Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: txt(13, w: 600, c: pal.muted)),
                                  FittedBox(fit: BoxFit.scaleDown, child: Text(value, style: figure(19, h: 1.25))),
                                ])),
                              ]))))),
          ]);
        }));
  }
}
