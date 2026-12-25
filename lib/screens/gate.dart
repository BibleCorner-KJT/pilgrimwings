// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../app.dart';
import '../ground.dart';
import '../map_view.dart';
import '../offline.dart';
import '../widgets.dart';
import '../world.dart';
import 'board.dart';
import 'map_screen.dart';
import 'timeline.dart';

/// Opens the main map on places inside an airport, joined by a line.
void showGround(Airport a, List<MapPin> pins) {
  selected.value = null;
  chosenAirport.value = null;
  following.value = false;
  tab.value = 0;
  nav.currentState!.popUntil((r) => r.isFirst);
  mainCamera.coveredBelow = 0;
  mapExtra.value = MapExtra(pins, lines: [
    if (pins.length > 1) [for (final p in pins) p.pos]
  ]);
  mainCamera.fit([for (final p in pins) p.pos], closest: 16.6);
}

/// Type a gate: where it is, how far, and what is close to it.
class GateScreen extends StatefulWidget {
  final Airport a;
  final String gate, from;

  /// Called with the gate that was found, to keep it with a coming flight.
  final ValueChanged<String>? keep;
  const GateScreen(this.a, {super.key, this.gate = '', this.from = '', this.keep});
  @override
  State<GateScreen> createState() => _GateScreenState();
}

class _GateScreenState extends State<GateScreen> {
  late final to = TextEditingController(text: widget.gate);
  late final from = TextEditingController(text: widget.from);
  AirMap? m;
  bool read = false;
  (String, Offset)? picked, pickedFrom;
  Airport get a => widget.a;

  @override
  void initState() {
    super.initState();
    m = world.airMap(a.icao, () {});
    if (m != null) {
      read = true;
    } else {
      world.readMap(a.icao).then((x) {
        if (mounted) setState(() { m = x; read = true; });
      });
    }
  }

  @override
  void dispose() {
    to.dispose();
    from.dispose();
    super.dispose();
  }

  (String, Offset)? _one((String, Offset)? chosen, List<(String, Offset)> l) =>
      chosen != null && l.contains(chosen) ? chosen : l.length == 1 ? l.first : null;

  Widget _field(TextEditingController c, String label, bool main) => TextField(
      controller: c,
      autofocus: main && c.text.isEmpty,
      autocorrect: false,
      enableSuggestions: false,
      textCapitalization: TextCapitalization.characters,
      onChanged: (_) => setState(() => main ? picked = null : pickedFrom = null),
      style: figure(main ? 28 : 20),
      decoration: InputDecoration(
          labelText: label, labelStyle: txt(15, c: pal.muted), hintText: main ? 'B23' : ''));

  Widget _choices(List<(String, Offset)> l, bool main) => l.length < 2
      ? const SizedBox.shrink()
      : Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Wrap(spacing: 8, runSpacing: 8, children: [
            for (final g in l.take(24))
              Chip2([g.$1, m!.terminalAt(g.$2)].where((s) => s.isNotEmpty).join(', '),
                  g == (main ? picked : pickedFrom),
                  () => setState(() => main ? picked = g : pickedFrom = g)),
          ]));

  @override
  Widget build(BuildContext context) {
    final x = m;
    final l = x == null ? const <(String, Offset)>[] : findGates(x, to.text);
    final lf = x == null ? const <(String, Offset)>[] : findGates(x, from.text);
    final g = _one(picked, l), f = _one(pickedFrom, lf);
    if (g != null && widget.keep != null && to.text.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) => widget.keep!(g.$1));
    }
    final close = g == null || x == null ? const <(GroundPlace, double)>[] : closestPlaces(a, x, g.$2);
    MapPin gatePin((String, Offset) q) => MapPin(q.$2, tr('Gate {0}', [q.$1]), Icons.flight_rounded);
    return Page2('Find my gate', [
      Text('${a.shortName} (${a.code})', style: txt(16, w: 600, c: pal.muted)),
      const SizedBox(height: 8),
      MapLevel(a),
      const SizedBox(height: 10),
      if (!read)
        const SizedBox.shrink()
      else if (x == null || x.gates.isEmpty) ...[
        Text(
            x == null
                ? tr('There is no map of this airport yet.')
                : tr('The gate numbers of this airport are not on the free map yet. The terminals are.'),
            style: txt(17)),
        const SizedBox(height: 14),
        BigButton('Show the airport', () => showGround(a, [MapPin(a.pos, a.code, Icons.local_airport_rounded)]),
            icon: Icons.map_outlined),
      ] else ...[
        _field(to, tr('Gate'), true),
        _choices(l, true),
        if (to.text.isNotEmpty && l.isEmpty)
          Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(tr('That gate is not on the map. Check the airport screens.'), style: txt(16))),
        if (g != null) ...[
          const SizedBox(height: 16),
          if (x.terminalAt(g.$2) case final t when t.isNotEmpty) Text(t, style: txt(18, w: 700)),
          const SizedBox(height: 4),
          _field(from, tr('Coming from gate (optional)'), false),
          _choices(lf, false),
          if (f != null && f != g) ...[
            const SizedBox(height: 14),
            Text(tr('About {0} min on foot', [walkBetween(a, x, f.$2, g.$2)]), style: figure(24)),
            Text(
                x.buildingAt(f.$2) == x.buildingAt(g.$2)
                    ? tr('In the same building.')
                    : tr('In another building. A train or bus, security or passport control can add time.'),
                style: txt(15, c: pal.muted)),
          ],
          const SizedBox(height: 16),
          BigButton('Show on the map',
              () => showGround(a, [if (f != null && f != g) gatePin(f), gatePin(g)]),
              icon: Icons.map_outlined),
          if (close.isNotEmpty) const Heading('Closest to this gate'),
          for (final (p, _) in close)
            InkWell(
                onTap: () => showGround(
                    a, [gatePin(g), MapPin(p.pos, p.title, groundKinds[p.kind]!.$2)]),
                child: Container(
                    constraints: const BoxConstraints(minHeight: 58),
                    decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
                    child: Row(children: [
                      Icon(groundKinds[p.kind]!.$2, color: pal.accent),
                      const SizedBox(width: 14),
                      Expanded(
                          child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(tr(groundKinds[p.kind]!.$1), style: txt(16, w: 700)),
                            if (p.name.isNotEmpty || p.level.isNotEmpty)
                              Text(
                                  [p.name, if (p.level.isNotEmpty) tr('level {0}', [p.level])]
                                      .where((s) => s.isNotEmpty)
                                      .join(', '),
                                  maxLines: 2,
                                  style: txt(14, c: pal.muted)),
                          ])),
                      const SizedBox(width: 10),
                      Text(tr('{0} min', [walkBetween(a, x, g.$2, p.pos)]), style: figure(16)),
                    ]))),
        ],
        const SizedBox(height: 16),
        Text(
            tr('Walking times are estimates. Gates can change until the last minute: always follow the airport screens.{0}', [world.mapsFrom == null ? '' : tr(' Map from {0}, © OpenStreetMap contributors.', [dayText(world.mapsFrom!)])]),
            style: txt(14, c: pal.muted)),
      ],
      Boards(a),
    ]);
  }
}
