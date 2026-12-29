// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../app.dart';
import '../geo.dart';
import '../map_view.dart';
import '../pilgrim.dart';
import '../widgets.dart';
import '../world.dart';
import 'map_screen.dart';

class CrossIcon extends StatelessWidget {
  final double size;
  final Color? color;
  final bool latin;
  const CrossIcon({super.key, this.size = 28, this.color, this.latin = false});
  @override
  Widget build(BuildContext context) => CustomPaint(
      size: Size.square(size), painter: _CrossPainter(color ?? pal.accent, latin));
}

class _CrossPainter extends CustomPainter {
  final Color c;
  final bool latin;
  _CrossPainter(this.c, this.latin);
  @override
  void paint(Canvas canvas, Size s) => paintCross(canvas, s.center(Offset.zero), s.width, c, latin: latin);
  @override
  bool shouldRepaint(_CrossPainter o) => o.c != c || o.latin != latin;
}

void _toMap() {
  selected.value = null;
  chosenAirport.value = null;
  following.value = false;
  tab.value = 0;
  goHome();
  mainCamera.coveredBelow = 0;
}

void showHoly(Holy h) {
  _toMap();
  mapExtra.value = MapExtra(const [], named: [(h.pos, h.title)]);
  mainCamera.look(h.pos, 8);
}

void showWay(HolyWay w) {
  _toMap();
  final pts = [for (final (_, p) in w.stops) project(p.lat, p.lon)];
  final seen = <String>{};
  mapExtra.value = MapExtra(const [], lines: [pts], named: [
    for (final (i, (n, _)) in w.stops.indexed)
      if (seen.add(n)) (pts[i], '${i + 1}  ${HolyWay.stop(n)}')
  ]);
  mainCamera.fit(pts, closest: 9, side: 50);
}

/// Holy places on the map, and the journeys of the Bible.
class PilgrimScreen extends StatefulWidget {
  const PilgrimScreen({super.key});
  @override
  State<PilgrimScreen> createState() => _PilgrimScreenState();
}

class _PilgrimScreenState extends State<PilgrimScreen> {
  String kind = 'bible';

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final catholic = store.layers.contains('catholic');
        if (!catholic && kind == 'catholic') kind = 'bible';
        final l = [for (final h in catholic ? pilgrim.all : pilgrim.places) if (h.kind == kind) h]
          ..sort((a, b) => a.country == b.country ? a.title.compareTo(b.title) : a.country.compareTo(b.country));
        return Page2('Pilgrim Mode', [
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: store.layers.contains('pilgrim'),
              onChanged: (v) {
                store.change(() => v ? store.layers.add('pilgrim') : store.layers.remove('pilgrim'));
                mapRedraw.value++;
              },
              title: Text(tr('Show holy places on the map'), style: txt(17, w: 700)),
              subtitle: Text(tr('Also under On board, when you fly past one'), style: txt(14, c: pal.muted))),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: catholic,
              onChanged: (v) {
                if (v) kind = 'catholic';
                store.change(() => v ? store.layers.add('catholic') : store.layers.remove('catholic'));
                mapRedraw.value++;
              },
              title: Text(tr('Show Catholic holy places too'), style: txt(17, w: 700)),
              subtitle: Text(tr('Lourdes, Fatima, Santiago and many more, with a plain cross'), style: txt(14, c: pal.muted))),
          const Heading('Journeys of the Bible'),
          for (final w in pilgrim.ways)
            _Row(const Icon(Icons.route_rounded), w.title, '${w.passage}\n${w.words}', () => showWay(w)),
          const Heading('Holy places'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in Holy.kinds.entries)
              Chip2(k.value, kind == k.key, () => setState(() => kind = k.key)),
            if (catholic) Chip2('Catholic holy places', kind == 'catholic', () => setState(() => kind = 'catholic')),
          ]),
          const SizedBox(height: 6),
          if (kind == 'catholic')
            for (final w in pilgrim.walks) _Row(const Icon(Icons.route_rounded), w.title, w.words, () => showWay(w)),
          for (final h in l)
            _Row(CrossIcon(size: 26, latin: h.latin), h.title, world.countryNamed(h.country), () => go(HolyScreen(h)),
                done: store.visited.contains(h.name)),
          const SizedBox(height: 14),
          Text(tr('Positions are for finding your way on a map. Check opening times and rules before you visit.'),
              style: txt(14, c: pal.muted)),
        ]);
      });
}

class _Row extends StatelessWidget {
  final Widget icon;
  final String title, note;
  final VoidCallback on;
  final bool done;
  const _Row(this.icon, this.title, this.note, this.on, {this.done = false});

  @override
  Widget build(BuildContext context) => InkWell(
      onTap: on,
      child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
          child: Row(children: [
            IconTheme(data: IconThemeData(color: pal.accent, size: 26), child: icon),
            const SizedBox(width: 14),
            Expanded(
                child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(title, style: txt(16, w: 700)),
                  Text(note, style: txt(14, c: pal.muted)),
                ])),
            if (done) Icon(Icons.check_circle_rounded, color: pal.accent),
          ])));
}

class HolyScreen extends StatelessWidget {
  final Holy h;
  const HolyScreen(this.h, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final been = store.visited.contains(h.name);
        final port = [for (final a in offline.airports) if (a.size == 3) a]
          ..sort((a, b) => distanceKm(a.at, h.at).compareTo(distanceKm(b.at, h.at)));
        return Page2(h.title, [
          Row(children: [
            CrossIcon(size: 40, latin: h.latin),
            const SizedBox(width: 12),
            Expanded(child: Text('${world.countryNamed(h.country)}. ${tr(h.about)}', style: txt(16, c: pal.muted))),
          ]),
          const SizedBox(height: 14),
          Text(h.words, style: txt(19, h: 1.5)),
          if (h.scripture.isNotEmpty) ...[
            const Heading('In the Bible'),
            Text(h.passage, style: txt(18, w: 700, c: pal.accent)),
          ],
          const SizedBox(height: 20),
          BigButton('Show on the map', () => showHoly(h), icon: Icons.map_outlined),
          const SizedBox(height: 10),
          BigButton(been ? tr('I have been here') : tr('I was here: stamp my passport'),
              () => store.change(() => been ? store.visited.remove(h.name) : store.visited.add(h.name)),
              quiet: true, icon: been ? Icons.check_circle_rounded : Icons.approval_rounded),
          const Heading('Closest large airports'),
          for (final a in port.take(3)) AirportRow(a, note: distText(distanceKm(a.at, h.at))),
        ]);
      });
}
