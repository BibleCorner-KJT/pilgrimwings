// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../app.dart';
import '../feasts.dart';
import '../geo.dart';
import '../map_view.dart';
import '../pilgrim.dart';
import '../widgets.dart';
import 'churches.dart';
import 'family.dart' show PrayerScreen;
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
  say(tr(w.own == null ? 'The line joins the places that Scripture names. The exact road is not known.' : 'The line on the map joins the places. It is not the path itself: take a walking map or a guide with you.'));
  // A walk of some kilometres is looked at closely, with room for the names.
  mainCamera.fit(pts, closest: w.own == null ? 9 : 14, side: w.own == null ? 50 : 100);
}

/// Holy places on the map, and the journeys of the Bible.
class PilgrimScreen extends StatefulWidget {
  const PilgrimScreen({super.key});
  @override
  State<PilgrimScreen> createState() => _PilgrimScreenState();
}

class _PilgrimScreenState extends State<PilgrimScreen> {
  /// Several kinds can be chosen; none means all. The map shows the same.
  void _choose(String? k) {
    final l = {...store.holy};
    if (k == null) {
      l.clear();
    } else if (!l.remove(k)) {
      l.add(k);
    }
    store.change(() => store.holy = l.length == Holy.kinds.length ? {} : l);
    mapRedraw.value++;
  }

  void _layer(String k, bool on) {
    store.change(() => on ? store.layers.add(k) : store.layers.remove(k));
    mapRedraw.value++;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final catholic = store.layers.contains('catholic'), some = store.holy, now = DateTime.now();
        List<Holy> sorted(Iterable<Holy> l) => l.toList()..sort((a, b) => a.country == b.country ? a.title.compareTo(b.title) : a.country.compareTo(b.country));
        Widget row(Holy h) => _Row(CrossIcon(size: 26, latin: h.latin), h.title, world.countryNamed(h.country), () => go(HolyScreen(h)), done: store.visited.contains(h.name));
        return Page2('Pilgrim Mode', [
          AlsoHere([('Prayers', () => go(const PrayerScreen('')))]),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: store.layers.contains('pilgrim'),
              onChanged: (v) => _layer('pilgrim', v),
              title: Text(tr('Show holy places on the map'), style: txt(17, w: 700)),
              subtitle: Text(tr('Crosses to tap, also under On board when you fly past one'), style: txt(14, c: pal.muted))),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: catholic,
              onChanged: (v) => _layer('catholic', v),
              title: Text(tr('Show Catholic holy places too'), style: txt(17, w: 700)),
              subtitle: Text(tr('Assisi, Loreto, Guadalupe and others, with a plain cross'), style: txt(14, c: pal.muted))),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: store.layers.contains('churches'),
              onChanged: (v) => _layer('churches', v),
              title: Text(tr('Show Orthodox churches on the map'), style: txt(17, w: 700)),
              subtitle: Text(tr('Every church of our directory, when you look closely'), style: txt(14, c: pal.muted))),
          const SizedBox(height: 6),
          BigButton('Find an Orthodox church', () => go(const ChurchFinder()), icon: Icons.church_outlined),
          const Heading('Coming feasts'),
          for (final (f, d) in {
            // The same feast is kept in many places: the first one stands for all.
            for (final x in Feast.coming(catholic ? pilgrim.all : pilgrim.places, now).reversed) x.$1.name: x
          }.values.toList().reversed.take(4)) FeastRow(f, d),
          const Heading('Holy places'),
          Text(tr('Choose one kind or several. The map shows the same.'), style: txt(15, c: pal.muted)),
          const SizedBox(height: 10),
          Wrap(spacing: 8, runSpacing: 8, children: [
            Chip2(tr('All'), some.isEmpty, () => _choose(null)),
            for (final k in Holy.kinds.entries) Chip2(k.value, some.contains(k.key), () => _choose(k.key)),
          ]),
          for (final k in Holy.kinds.entries)
            if (some.isEmpty || some.contains(k.key)) ...[
              Heading(k.value),
              if (k.key == 'council')
                for (final c in Council.all)
                  if (pilgrim.places.where((h) => h.name == c.place).firstOrNull case final h?)
                    _Row(Text('${c.year}', style: figure(17, c: pal.accent)), '${c.which}: ${h.title.split(RegExp('[,(،]')).first.trim()}', c.faith, () => go(HolyScreen(h))),
              for (final h in sorted(pilgrim.places.where((h) => h.sorts.contains(k.key)))) row(h),
            ],
          if (catholic) ...[
            const Heading('Catholic holy places'),
            for (final h in sorted(pilgrim.catholic)) row(h),
          ],
          const Heading('Walks of the pilgrims'),
          Text(tr('The line on the map joins the places. It is not the path itself: take a walking map or a guide with you.'), style: txt(15, c: pal.muted)),
          for (final w in [...pilgrim.paths, if (catholic) ...pilgrim.walks]) _Row(const Icon(Icons.hiking_rounded), w.title, w.words, () => showWay(w)),
          const Heading('Journeys of the Bible'),
          Text(tr('The line joins the places that Scripture names. The exact road is not known.'), style: txt(15, c: pal.muted)),
          for (final w in pilgrim.ways)
            _Row(const Icon(Icons.route_rounded), w.title, '${w.passage}\n${w.words}', () => showWay(w)),
          const SizedBox(height: 14),
          Text(tr('Positions are for finding your way on a map. Check opening times and rules before you visit.'),
              style: txt(14, c: pal.muted)),
        ]);
      });
}

/// The feast of a holy place: what, where and when.
class FeastRow extends StatelessWidget {
  final Feast f;
  final DateTime day;
  const FeastRow(this.f, this.day, {super.key});

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now(), n = DateTime.utc(day.year, day.month, day.day).difference(DateTime.utc(now.year, now.month, now.day)).inDays;
    return _Row(CrossIcon(size: 26, latin: f.place.latin), f.name,
        '${f.place.title}\n${dayText(day)}, ${n == 0 ? tr('today') : n == 1 ? tr('tomorrow') : tr('in {0} days', [n])}', () => go(HolyScreen(f.place)));
  }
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
          // The same place in the other list has its own words.
          if (pilgrim.other(h) case final o? when store.layers.contains('catholic')) ...[const SizedBox(height: 10), Text(o.words, style: txt(17, h: 1.45, c: pal.muted))],
          if (Feast.of(h) case final f?) ...[
            const Heading('Its feast'),
            Text(f.name, style: txt(18, w: 700, c: pal.accent)),
            Text(dayText(f.next(DateTime.now())), style: txt(16)),
            if (f.kind == 'o') Text(tr('Kept there by the old calendar, 13 days later.'), style: txt(14, c: pal.muted)),
          ],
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
          const SizedBox(height: 10),
          BigButton('Orthodox churches nearby', () => go(ChurchesScreen(h.at, h.title)), quiet: true, icon: Icons.church_outlined),
          const Heading('Closest large airports'),
          for (final a in port.take(3)) AirportRow(a, note: distText(distanceKm(a.at, h.at))),
        ]);
      });
}
