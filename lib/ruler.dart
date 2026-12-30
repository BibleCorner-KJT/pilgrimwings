// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';

import 'app.dart';
import 'geo.dart';
import 'i18n.dart';
import 'offline.dart';
import 'pilgrim.dart';
import 'road.dart';
import 'screens/onboard.dart' show airTime;
import 'world.dart';

/// A place the ruler goes through; the name is empty in open country.
typedef Mark = (LatLon at, String name);

/// The ruler on the map: the places touched so far, or null when it is put away.
final ruler = ValueNotifier<List<Mark>?>(null);

/// The ways between the places, the shortest over the round Earth.
List<double> rulerLegs(List<Mark> l) => [for (var i = 1; i < l.length; i++) distanceKm(l[i - 1].$1, l[i].$1)];

String kmText(double km) => km < 10 ? '${km.toStringAsFixed(1)} km' : '${thousands(km)} km';

/// What lies under the finger: a holy place, a city or an airport if one is
/// close, or the place itself. [far] tells how far a place is on the screen.
Mark rulerMark(LatLon at, double Function(Offset pos) far, bool Function(Airport) shown) {
  Mark best = (at, '');
  var near = 24.0;
  void look(Offset pos, LatLon Function() p, String Function() name) {
    final d = far(pos);
    if (d < near) {
      near = d;
      best = (p(), name());
    }
  }

  for (final q in offline.places) {
    if (q.capital || q.rank < 5) look(q.pos, () => unproject(q.pos), () => q.name);
  }
  // A city is meant before its airport.
  near -= best.$2.isEmpty ? 0 : 8;
  for (final a in offline.airports) {
    if (shown(a)) look(a.pos, () => a.at, () => '${a.place} (${a.code})');
  }
  return best;
}

/// The card below the map while one measures.
class RulerCard extends StatelessWidget {
  /// Round or flat, where the button for it has no other place.
  final bool? globe;
  final VoidCallback? turn;
  const RulerCard({super.key, this.globe, this.turn});

  Future<void> _type(BuildContext context) async {
    final m = await showModalBottomSheet<Mark>(context: context, isScrollControlled: true, backgroundColor: pal.surface, showDragHandle: true, builder: (_) => const _PlaceSheet());
    if (m != null && ruler.value != null) ruler.value = [...ruler.value!, m];
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
      valueListenable: ruler,
      builder: (context, l, _) {
        if (l == null) return const SizedBox.shrink();
        final legs = rulerLegs(l), km = legs.fold(0.0, (a, b) => a + b);
        final names = [for (final m in l) m.$2.isEmpty ? tr('a place') : m.$2];
        return Material(
            color: pal.surface,
            elevation: 12,
            shadowColor: Colors.black,
            borderRadius: BorderRadius.circular(24),
            child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 14, 10, 12),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(Icons.straighten_rounded, color: pal.accent),
                    const SizedBox(width: 10),
                    Expanded(
                        child: l.length < 2
                            ? Text(l.isEmpty ? tr('Tap two places on the map') : tr('From {0}. Now tap the other place', [names.first]), style: txt(17, w: 700))
                            : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(kmText(km), style: figure(28, c: pal.accent)),
                                Text(tr('{0} miles, {1} sea miles', [thousands(km / 1.609344), thousands(km / 1.852)]), style: txt(15, w: 600)),
                                if (km > 250) Text(tr('About {0} by plane', [leftText(airTime(km))]), style: txt(15)),
                                if (l.any((m) => m.$2.isNotEmpty)) Text(l.length == 2 ? tr('{0} to {1}', names) : names.join(' – '), maxLines: 2, overflow: TextOverflow.ellipsis, style: txt(14, c: pal.muted)),
                              ])),
                    IconButton(onPressed: () => ruler.value = null, tooltip: tr('Put the ruler away'), icon: Icon(Icons.close_rounded, color: pal.muted)),
                  ]),
                  Wrap(children: [
                    TextButton.icon(style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)), onPressed: () => _type(context), icon: Icon(Icons.search_rounded, size: 20, color: pal.accent), label: Text(tr('Type a place'), style: txt(15, w: 700, c: pal.accent))),
                    if (l.isNotEmpty)
                      TextButton.icon(style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)), onPressed: () => ruler.value = l.sublist(0, l.length - 1), icon: Icon(Icons.undo_rounded, size: 20, color: pal.accent), label: Text(tr('Undo'), style: txt(15, w: 700, c: pal.accent))),
                    if (turn != null)
                      TextButton.icon(style: TextButton.styleFrom(padding: const EdgeInsets.symmetric(horizontal: 8)), onPressed: turn, icon: Icon(globe! ? Icons.map_outlined : Icons.public_rounded, size: 20, color: pal.accent), label: Text(tr(globe! ? 'Flat map' : 'Globe'), style: txt(15, w: 700, c: pal.accent))),
                  ]),
                ])));
      });
}

class _PlaceSheet extends StatefulWidget {
  const _PlaceSheet();
  @override
  State<_PlaceSheet> createState() => _PlaceSheetState();
}

class _PlaceSheetState extends State<_PlaceSheet> {
  List<(Mark, String)> found = const [];
  String _now = '';

  Future<void> _find(String s) async {
    _now = s;
    final towns = await Roads.towns(s), k = plain(s.trim());
    if (!mounted || s != _now) return;
    setState(() => found = [
          for (final t in towns.take(6)) ((t.at, t.name), world.country(t.country)),
          if (k.length > 2)
            for (final h in pilgrim.all.where((h) => plain(h.title).contains(k)).take(4)) ((h.at, h.title), tr(h.about)),
          if (k.length > 2)
            for (final a in offline.searchAirports(s).take(4)) ((a.at, '${a.place} (${a.code})'), a.shortName),
        ]);
  }

  @override
  Widget build(BuildContext context) => Padding(
      padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + MediaQuery.viewInsetsOf(context).bottom),
      child: SizedBox(
          height: 380,
          child: ListView(children: [
            TextField(autofocus: true, onChanged: _find, style: txt(18), decoration: InputDecoration(hintText: tr('Town, holy place or airport'), prefixIcon: Icon(Icons.search_rounded, color: pal.muted))),
            for (final (m, note) in found)
              ListTile(contentPadding: EdgeInsets.zero, title: Text(m.$2, style: txt(17, w: 700)), subtitle: Text(note, style: txt(14, c: pal.muted)), onTap: () => Navigator.of(context).pop(m)),
          ])));
}
