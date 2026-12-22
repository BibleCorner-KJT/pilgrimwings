import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../airline_colors.dart';
import '../app.dart';
import '../geo.dart';
import '../live.dart';
import '../map_view.dart';
import '../photo.dart';
import '../store.dart';
import '../widgets.dart';
import 'airport.dart';
import 'family.dart';
import 'map_screen.dart';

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
            child: Text('$s from the aircraft. It can be sent by mistake.',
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
  Timer? _t;
  Aircraft get a => widget.a;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _frame());
    _t = Timer.periodic(const Duration(seconds: 12), (_) => live.byHex(a.hex));
  }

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
        return Scaffold(
            backgroundColor: pal.surface,
            body: ListView(padding: EdgeInsets.zero, children: [
              SizedBox(
                  height: 280 + top,
                  child: Stack(children: [
                    Positioned.fill(child: MapView(cam, selected: a, onlySelected: true)),
                    Positioned(
                        left: 16, right: 16, top: top + 12,
                        child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              SquareButton(Icons.arrow_back_rounded, 'Back',
                                  () => Navigator.of(context).pop()),
                              SquareButton(Icons.map_outlined, 'Show on the main map',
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
                                  if (airlineColors(a.callsign) != null) ...[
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
                                                ? '${distText(r.km)} route'
                                                : 'Lands ${landingText(r, a, here, now)}',
                                            style: txt(16, w: 700))),
                                    Text('${distText(distanceKm(here, r.to.at))} to go',
                                        style: txt(15, c: pal.muted)),
                                  ]),
                                  const SizedBox(height: 4),
                                  Text(
                                      r.sure
                                          ? 'Likely route, from a public list. The time is an estimate, not the airline\'s.'
                                          : 'Uncertain route: the plane is not heading to ${r.to.place}. The public list may be out of date.',
                                      style: txt(14, c: pal.muted)),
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
                                          ? 'No published route: this is not an airline flight.'
                                          : 'The route of this flight is not in the public list.',
                                      style: txt(15, c: pal.muted)),
                                const SizedBox(height: 18),
                                Divider(color: pal.line, height: 1),
                                const SizedBox(height: 14),
                                Stats([
                                  ('Altitude', a.onGround ? 'On ground' : altText(a.altFt)),
                                  ('Speed', speedText(a.speedKt)),
                                  ('Heading',
                                      a.track == null ? '–' : '${a.track!.round()}° ${compass(a.track!)}'),
                                ]),
                                const SizedBox(height: 14),
                                Stats([
                                  ('Climb', a.onGround ? '–' : climbText(a.climbFpm)),
                                  ('Squawk', a.squawk.isEmpty ? '–' : a.squawk),
                                  ('Heard', quiet < 5 ? 'Now' : quiet < 120 ? '$quiet s ago' : '${quiet ~/ 60} min ago'),
                                ]),
                                if (!a.onGround && offline.cityNear(here) != null) ...[
                                  const SizedBox(height: 14),
                                  Text('Flying near ${offline.cityNear(here)}', style: txt(16, w: 700)),
                                ],
                                if (fav != null) ...[
                                  const Heading('Your tags'),
                                  TagPicker(fav),
                                  const SizedBox(height: 10),
                                  JourneySettings(fav),
                                  if (pickupText(fav, a, now) case final p
                                      when p.isNotEmpty)
                                    PickupNote(p),
                                ],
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
                                              Text('Registration ${a.reg}', style: txt(15)),
                                            Text('Radio code ${a.hex.toUpperCase()}',
                                                style: txt(15, c: pal.muted)),
                                            if (a.military)
                                              Text('Military', style: txt(15, w: 700, c: pal.accent)),
                                          ])),
                                    ])),
                                const SizedBox(height: 12),
                                if (a.reg.isNotEmpty && f?.$1 != FavKind.plane)
                                  Row(children: [
                                    Expanded(
                                        child: Text('Follow this aircraft on all its flights',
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
                                      '${r.from.place} (${r.from.code}) to ${r.to.place} (${r.to.code})',
                                    '${offline.typeName(a.type)} ${a.reg}'.trim(),
                                    if (left != null) 'Lands ${landingText(r!, a, here, now)}',
                                  ].join('\n')));
                                  say('Copied');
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
          final t = (await askText(context, 'New tag', hint: 'Name'))?.trim();
          if (t == null || t.isEmpty) return;
          store.change(() {
            if (!store.tagNames.contains(t)) store.tagNames.add(t);
            fav.tags.add(t);
          });
        }),
      ]);
}
