// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';

import '../app.dart';
import '../facts.dart';
import '../i18n.dart';
import '../live.dart';
import '../offline.dart';
import '../widgets.dart';
import '../world.dart';
import 'pilgrim.dart';
import 'spot.dart';
import 'way.dart';
import '../geo.dart';
import '../pilgrim.dart';

/// First, fastest, largest, and why things are as they are.
class CoolFacts extends StatefulWidget {
  const CoolFacts({super.key});
  @override
  State<CoolFacts> createState() => _CoolFactsState();
}

class _CoolFactsState extends State<CoolFacts> {
  @override
  Widget build(BuildContext context) {
    final f = Facts.now(() { if (mounted) setState(() {}); });
    return Page2('Facts about planes', [
      const SizedBox(height: 6),
      for (final (t, s) in f?.cool ?? const <(String, String)>[])
        Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: pal.raised, borderRadius: BorderRadius.circular(20)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t, style: txt(19, w: 700, h: 1.2)),
              const SizedBox(height: 6),
              Text(s, style: txt(16, h: 1.4)),
            ])),
    ]);
  }
}

/// About a flight: its plane, its airline, the way, and both ends of it.
class FlightFacts extends StatefulWidget {
  final String callsign, type;
  final Airport? from, to;
  const FlightFacts({super.key, this.callsign = '', this.type = '', this.from, this.to});

  FlightFacts.of(Aircraft a, FlightRoute? r, {super.key})
      : callsign = a.callsign, type = a.type, from = r?.from, to = r?.to;
  @override
  State<FlightFacts> createState() => _FlightFactsState();
}

class _FlightFactsState extends State<FlightFacts> {
  Widget _fact(Widget lead, String title, String text, {VoidCallback? on}) => InkWell(
      onTap: on,
      borderRadius: BorderRadius.circular(14),
      child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 9),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(width: 44, child: Align(alignment: AlignmentDirectional.topStart, child: lead)),
            const SizedBox(width: 10),
            Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: txt(16, w: 700)),
              Text(text, style: txt(15, h: 1.4)),
            ])),
            if (on != null) Icon(Icons.chevron_right_rounded, color: pal.muted),
          ])));

  /// A country's picture and what is close to the airport.
  List<Widget> _place(Airport a, Facts f) {
    final land = world.countryEnglish(a.country);
    final e = world.emblems.where((s) => s.name == land).firstOrNull;
    Spot? mark;
    var near = 60.0;
    for (final s in world.landmarks) {
      final d = distanceKm(unproject(s.pos), a.at);
      if (d < near) {
        near = d;
        mark = s;
      }
    }
    final holy = pilgrim.near(a.at, 70, store.layers.contains('catholic') ? pilgrim.all : null).firstOrNull;
    return [
      if (mark != null)
        _fact(SymbolIcon(world.iconName(mark.icon), size: 38), '${a.place}: ${spotName(mark, f)}', f.landmark(mark.land).$2, on: () => showSpot(context, mark!))
      else if (e != null)
        _fact(SymbolIcon(world.iconName(e.icon), size: 38), '${a.place}, ${world.country(a.country)}', f.emblem(e.emblem), on: () => showSpot(context, e)),
      if (holy != null)
        _fact(CrossIcon(size: 30, latin: holy.$1.latin), holy.$1.title, tr('{0} from {1}', [distText(holy.$2), a.shortName]), on: () => go(HolyScreen(holy.$1))),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final f = Facts.now(() { if (mounted) setState(() {}); });
    if (f == null) return const SizedBox.shrink();
    final a = widget.from, b = widget.to, line = offline.airlineOf(widget.callsign);
    final plane = widget.type.isEmpty ? '' : f.plane(widget.type), airline = line == null ? '' : f.airline(widget.callsign);
    final way = a == null || b == null ? const <String>[] : wayFacts(a, b);
    final l = <Widget>[
      if (plane.isNotEmpty)
        _fact(PlaneIcon(offline.shapeFor(widget.type, 'A3'), size: 36, color: pal.accent), offline.typeName(widget.type), plane),
      if (airline.isNotEmpty) _fact(AirlineBadge(widget.callsign.substring(0, 3), size: 34), line!.name, airline),
      if (way.isNotEmpty)
        _fact(Icon(Icons.alt_route_rounded, color: pal.accent, size: 30), tr('{0} to {1}', [a!.place, b!.place]), way.join(' ')),
      if (b != null) ..._place(b, f),
      if (a != null) ..._place(a, f),
    ];
    return l.isEmpty ? const SizedBox.shrink() : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Heading(tr('Did you know?')), ...l]);
  }
}
