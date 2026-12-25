// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart' hide Step;
import 'package:flutter/services.dart';

import '../i18n.dart';
import '../app.dart';
import '../geo.dart';
import '../journey.dart';
import '../live.dart';
import '../looks.dart';
import '../map_view.dart';
import '../offline.dart';
import '../photo.dart';
import '../store.dart';
import '../widgets.dart';
import '../world.dart';
import 'airport.dart';
import 'facts.dart';
import 'family.dart';
import 'map_screen.dart';
import 'onboard.dart';
import 'spot.dart';
import 'sky.dart';

/// Airline flights are followed by flight number, everything else by the
/// aircraft's registration.
(FavKind, String)? favOf(Aircraft a) => offline.airlineOf(a.callsign) != null
    ? (FavKind.flight, a.callsign)
    : a.reg.isNotEmpty
        ? (FavKind.plane, a.reg)
        : null;

class EmergencyNote extends StatelessWidget {
  final String s;
  const EmergencyNote(this.s, {super.key});
  @override
  Widget build(BuildContext context) => Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
          color: const Color(0xFFFF8A5C), borderRadius: BorderRadius.circular(12)),
      child: Row(children: [
        const Icon(Icons.warning_rounded, color: Color(0xFF2B0F04)),
        const SizedBox(width: 10),
        Expanded(
            child: Text(tr('{0} from the aircraft. It can be sent by mistake.', [s]),
                style: txt(15, w: 600, c: const Color(0xFF2B0F04)))),
      ]));
}

class FlightScreen extends StatefulWidget {
  final Aircraft a;
  const FlightScreen(this.a, {super.key});
  @override
  State<FlightScreen> createState() => _FlightScreenState();
}

class _FlightScreenState extends State<FlightScreen> {
  late final MapCamera cam = MapCamera(widget.a.at, 6);
  Timer? _t, _w;
  (Airport, Weather)? below;
  Weather? there;
  Aircraft get a => widget.a;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _frame());
    _t = Timer.periodic(const Duration(seconds: 12), (_) => live.byHex(a.hex));
    _weather();
    _w = Timer.periodic(const Duration(minutes: 5), (_) => _weather());
  }

  Future<void> _weather() async {
    if (a.onGround && live.routeOf(a) == null) return;
    final b = await live.weatherBelow(a.atTime(DateTime.now()));
    final r = live.routeOf(a);
    final t = r == null || !r.sure ? null : await live.weather(r.to);
    if (mounted) {
      setState(() {
        below = b;
        there = t;
      });
    }
  }

  void _share() {
    final f = favOf(a);
    final who = f == null ? '' : store.fav(f.$1, f.$2)?.who ?? '';
    var named = false;
    showModalBottomSheet<void>(
        context: context,
        backgroundColor: pal.surface,
        showDragHandle: true,
        constraints: const BoxConstraints(maxWidth: 560),
        builder: (c) => StatefulBuilder(
            builder: (c, again) => SafeArea(
                child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                    child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(shareText(a, who: named ? who : ''), style: txt(17, h: 1.45)),
                          if (who.isNotEmpty)
                            SwitchListTile(
                                contentPadding: EdgeInsets.zero,
                                value: named,
                                onChanged: (v) => again(() => named = v),
                                title: Text(tr('Include the name {0}', [who]), style: txt(16, w: 700))),
                          const SizedBox(height: 14),
                          BigButton('Share this text', () async {
                            final menu = await Native.share(shareText(a, who: named ? who : ''));
                            if (!menu) say(tr('Copied. Paste it in a message'));
                            if (c.mounted) Navigator.of(c).pop();
                          }, icon: Icons.share_rounded),
                        ])))));
  }

  Widget _wx(String label, Weather w) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: Row(children: [
        SymbolIcon(w.icon, size: 34),
        const SizedBox(width: 12),
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: txt(14, c: pal.muted)),
          Text(weatherText(w), style: txt(16, w: 700)),
        ])),
      ]));

  /// Fits the whole route in the small map.
  void _frame() {
    if (!mounted) return;
    final r = live.routeOf(a);
    if (r == null) return cam.show(a.at, zoom: 7);
    final pts = greatCircle(r.from.at, r.to.at);
    var box = Rect.fromPoints(pts.first, pts.last);
    for (final p in pts) {
      box = box.expandToInclude(Rect.fromCenter(center: p, width: 0, height: 0));
    }
    var z = 10.0;
    while (z > MapCamera.minZoom) {
      final w = 256 * math.pow(2, z);
      if (box.width * w < cam.size.width - 90 && box.height * w < cam.size.height - 130) break;
      z -= .1;
    }
    // A little lower, clear of the buttons at the top.
    cam.look(box.center.translate(0, -26 / (256 * math.pow(2, z))), z);
  }

  @override
  void dispose() {
    _t?.cancel();
    _w?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([live, store]),
      builder: (context, _) {
        final now = DateTime.now(), here = a.atTime(now);
        final r = live.routeOf(a), line = offline.airlineOf(a.callsign);
        final left = r?.timeLeft(a, here);
        final f = favOf(a);
        final fav = f == null ? null : store.fav(f.$1, f.$2);
        final quiet = now.difference(a.seen).inSeconds;
        final top = MediaQuery.paddingOf(context).top;
        final steps = r == null ? const <Step>[] : timeline(r, a, here, now);
        final ticket = ticketFor(a, now);
        final group = classOf(a);
        return Scaffold(
            backgroundColor: pal.surface,
            body: ListView(padding: EdgeInsets.zero, children: [
              SizedBox(
                  height: 280 + top,
                  child: Stack(children: [
                    Positioned.fill(child: SmallMap(cam, a.callsign.isEmpty ? a.reg : offline.flightLabel(a.callsign), selected: a, only: true)),
                    Positioned(
                        left: 16, right: 16, top: top + 12,
                        child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              SquareButton(Icons.arrow_back_rounded, tr('Back'),
                                  () => Navigator.of(context).pop()),
                              SquareButton(Icons.map_outlined, tr('Show on the main map'),
                                  () => showOnMap(a)),
                            ])),
                  ])),
              Center(
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Row(children: [
                                  if (hasBadge(a.callsign)) ...[
                                    AirlineFin(a.callsign, size: 46),
                                    const SizedBox(width: 12),
                                  ],
                                  Expanded(
                                      child: Column(
                                          crossAxisAlignment: CrossAxisAlignment.start,
                                          children: [
                                        Text(
                                            a.callsign.isEmpty
                                                ? (a.reg.isEmpty ? a.hex.toUpperCase() : a.reg)
                                                : offline.flightLabel(a.callsign),
                                            style: txt(28, w: 700, h: 1.15)),
                                        if (line != null)
                                          Text(line.name, style: txt(16, c: pal.muted)),
                                        if (group != 'airliner')
                                          Text(tr(planeClasses[group]!.$1),
                                              style: txt(15, w: 700, c: classColor(group))),
                                      ])),
                                  if (f != null) FollowButton(f.$1, f.$2),
                                ]),
                                const SizedBox(height: 18),
                                if (a.emergency != null) EmergencyNote(a.emergency!),
                                if (r != null) ...[
                                  RouteLine(r, r.progress(here),
                                      offline.shapeFor(a.type, a.category),
                                      size: 40),
                                  const SizedBox(height: 14),
                                  Row(children: [
                                    Expanded(
                                        child: Text(
                                            left == null
                                                ? tr('{0} route', [distText(r.km)])
                                                : tr('Lands {0}', [landingText(r, a, here, now)]),
                                            style: txt(16, w: 700))),
                                    Text(tr('{0} to go', [distText(distanceKm(here, r.to.at))]),
                                        style: txt(15, c: pal.muted)),
                                  ]),
                                  if (ticket.isNotEmpty && left != null)
                                    Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text(lateText(r.to, ticket, now.add(left)),
                                            style: txt(16, w: 700, c: pal.accent))),
                                  const SizedBox(height: 4),
                                  Text(
                                      r.sure
                                          ? tr('Likely route, from a public list. The time is an estimate, not the airline\'s.')
                                          : tr('Uncertain route: the plane is not heading to {0}. The public list may be out of date.', [r.to.place]),
                                      style: txt(14, c: pal.muted)),
                                  if (steps.isNotEmpty) ...[
                                    const SizedBox(height: 14),
                                    TimelineView(steps),
                                  ],
                                  const SizedBox(height: 12),
                                  Row(children: [
                                    Expanded(
                                        child: BigButton(r.from.code,
                                            () => go(AirportScreen(r.from)),
                                            quiet: true, icon: Icons.flight_takeoff_rounded)),
                                    const SizedBox(width: 10),
                                    Expanded(
                                        child: BigButton(r.to.code,
                                            () => go(AirportScreen(r.to)),
                                            quiet: true, icon: Icons.flight_land_rounded)),
                                  ]),
                                ] else
                                  Text(
                                      line == null
                                          ? tr('No published route: this is not an airline flight.')
                                          : tr('The route of this flight is not in the public list.'),
                                      style: txt(15, c: pal.muted)),
                                const SizedBox(height: 10),
                                BigButton('Share this flight', _share,
                                    quiet: true, icon: Icons.share_rounded),
                                const SizedBox(height: 18),
                                Divider(color: pal.line, height: 1),
                                const SizedBox(height: 14),
                                Stats([
                                  (tr('Altitude'), a.onGround ? tr('On ground') : altText(a.altFt)),
                                  (tr('Speed'), speedText(a.speedKt)),
                                  (tr('Heading'),
                                      a.track == null ? '–' : '${a.track!.round()}° ${compass(a.track!)}'),
                                ]),
                                const SizedBox(height: 14),
                                Stats([
                                  (tr('Climb'), a.onGround ? '–' : climbText(a.climbFpm)),
                                  (tr('Squawk'), a.squawk.isEmpty ? '–' : a.squawk),
                                  (tr('Heard'), quiet < 5 ? tr('Now') : quiet < 120 ? tr('{0} s ago', [quiet]) : tr('{0} min ago', [quiet ~/ 60])),
                                ]),
                                if (!a.onGround && offline.cityNear(here) != null) ...[
                                  const SizedBox(height: 14),
                                  Text(tr('Flying near {0}', [offline.cityNear(here)]), style: txt(16, w: 700)),
                                ],
                                if (below case final b?)
                                  if (!a.onGround) _wx(tr('Weather on the ground below, at {0}', [b.$1.place]), b.$2),
                                if (there case final w?) _wx(tr('Weather in {0}', [r?.to.place ?? '']), w),
                                if (fav != null) ...[
                                  const Heading('Your tags'),
                                  TagPicker(fav),
                                  const SizedBox(height: 10),
                                  JourneySettings(fav),
                                  if (pickupText(fav, a, now) case final p
                                      when p.isNotEmpty)
                                    PickupNote(p),
                                ],
                                if (!a.onGround)
                                  Padding(
                                      padding: const EdgeInsets.only(top: 16),
                                      child: BigButton('On board: look out of the window', () => go(OnboardScreen(plane: a)),
                                          icon: Icons.airline_seat_recline_normal_rounded)),
                                if (!a.onGround)
                                  Padding(
                                      padding: const EdgeInsets.only(top: 10),
                                      child: BigButton('Find it in the sky', () => go(SkyScreen(plane: a)),
                                          quiet: true, icon: Icons.view_in_ar_rounded)),
                                FlightFacts.of(a, r),
                                const Heading('Aircraft'),
                                AircraftPhoto(a),
                                const SizedBox(height: 12),
                                Container(
                                    padding: const EdgeInsets.all(16),
                                    decoration: BoxDecoration(
                                        color: pal.raised,
                                        borderRadius: BorderRadius.circular(20)),
                                    child: Row(children: [
                                      PlaneIcon(offline.shapeFor(a.type, a.category),
                                          size: 96, color: pal.ink),
                                      const SizedBox(width: 16),
                                      Expanded(
                                          child: Column(
                                              crossAxisAlignment: CrossAxisAlignment.start,
                                              children: [
                                            Text(offline.typeName(a.type),
                                                style: txt(18, w: 700, h: 1.2)),
                                            const SizedBox(height: 6),
                                            if (a.reg.isNotEmpty)
                                              Text(tr('Registration {0}', [a.reg]), style: txt(15)),
                                            Text(tr('Radio code {0}', [a.hex.toUpperCase()]),
                                                style: txt(15, c: pal.muted)),
                                            if (a.military)
                                              Text(tr('Military'), style: txt(15, w: 700, c: pal.accent)),
                                          ])),
                                    ])),
                                const SizedBox(height: 12),
                                if (a.reg.isNotEmpty && f?.$1 != FavKind.plane)
                                  Row(children: [
                                    Expanded(
                                        child: Text(tr('Follow this aircraft on all its flights'),
                                            style: txt(15))),
                                    const SizedBox(width: 10),
                                    FollowButton(FavKind.plane, a.reg),
                                  ]),
                                const SizedBox(height: 12),
                                BigButton('Copy flight details', () {
                                  Clipboard.setData(ClipboardData(
                                      text: [
                                    '${line?.name ?? ''} ${offline.flightLabel(a.callsign)}'.trim(),
                                    if (r != null)
                                      tr('{0} ({1}) to {2} ({3})', [r.from.place, r.from.code, r.to.place, r.to.code]),
                                    '${offline.typeName(a.type)} ${a.reg}'.trim(),
                                    if (left != null) tr('Lands {0}', [landingText(r!, a, here, now)]),
                                  ].join('\n')));
                                  say(tr('Copied'));
                                }, quiet: true, icon: Icons.copy_rounded),
                              ])))),
            ]));
      });
}

class TagPicker extends StatelessWidget {
  final Favourite fav;
  const TagPicker(this.fav, {super.key});

  @override
  Widget build(BuildContext context) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final t in store.tagNames)
          Chip2(t, fav.tags.contains(t), () => store.change(() {
                if (!fav.tags.remove(t)) fav.tags.add(t);
              })),
        Chip2('New tag', false, () async {
          final t = (await askText(context, tr('New tag'), hint: tr('Name')))?.trim();
          if (t == null || t.isEmpty) return;
          store.change(() {
            if (!store.tagNames.contains(t)) store.tagNames.add(t);
            fav.tags.add(t);
          });
        }),
      ]);
}

/// Gate to landing, one line for each moment.
class TimelineView extends StatelessWidget {
  final List<Step> steps;
  const TimelineView(this.steps, {super.key});

  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 16, 10),
      decoration:
          BoxDecoration(color: pal.raised, borderRadius: BorderRadius.circular(18)),
      child: Column(children: [
        for (final (i, s) in steps.indexed)
          IntrinsicHeight(
              child: Row(children: [
            SizedBox(
                width: 22,
                child: Column(children: [
                  Expanded(
                      child: Container(
                          width: 3,
                          color: i == 0
                              ? Colors.transparent
                              : s.done ? pal.accent : pal.shore)),
                  Container(
                      width: 13,
                      height: 13,
                      decoration: BoxDecoration(
                          color: s.done ? pal.accent : pal.raised,
                          border: Border.all(color: s.done ? pal.accent : pal.edge, width: 2.5),
                          shape: BoxShape.circle)),
                  Expanded(
                      child: Container(
                          width: 3,
                          color: i == steps.length - 1
                              ? Colors.transparent
                              : steps[i + 1].done ? pal.accent : pal.shore)),
                ])),
            const SizedBox(width: 10),
            Expanded(
                child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 7),
                    child: Text(s.label,
                        style: txt(16, w: s.done ? 700 : 500, c: s.done ? pal.ink : pal.muted)))),
            Text(s.time, style: txt(15, w: 600, c: s.done ? pal.ink : pal.muted)),
          ])),
        const SizedBox(height: 4),
        Align(
            alignment: Alignment.centerLeft,
            child: Text(tr('On the clock in {0}', [steps.last.place.place]),
                style: txt(13, c: pal.muted))),
      ]));
}
