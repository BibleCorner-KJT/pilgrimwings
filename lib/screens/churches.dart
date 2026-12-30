// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:io' show Platform;

import 'package:flutter/material.dart';

import '../app.dart';
import '../churches.dart';
import '../geo.dart';
import '../i18n.dart';
import '../map_view.dart';
import '../offline.dart';
import '../road.dart';
import '../widgets.dart';
import '../world.dart';
import 'map_screen.dart';
import 'pilgrim.dart' show CrossIcon;
import 'take_me.dart' show whereAmI;

/// "Su 10:00-12:00" with the days of the language of the app.
String churchTimes(String s) => s.replaceAllMapped(
    RegExp(r'\b(Mo|Tu|We|Th|Fr|Sa|Su|PH)\b'), (m) => m[1] == 'PH' ? tr('holidays') : tr(const {'Mo': 'Mon', 'Tu': 'Tue', 'We': 'Wed', 'Th': 'Thu', 'Fr': 'Fri', 'Sa': 'Sat', 'Su': 'Sun'}[m[1]]!));

String _source() => tr('From the church directory of Knowing Jesus Today. © OpenStreetMap contributors. Times of services change: ask the parish before you go.');

/// The Orthodox churches closest to a place.
class ChurchesScreen extends StatefulWidget {
  final LatLon at;
  final String title;
  const ChurchesScreen(this.at, this.title, {super.key});
  @override
  State<ChurchesScreen> createState() => _ChurchesScreenState();
}

class _ChurchesScreenState extends State<ChurchesScreen> {
  List<(Church, double)>? l;
  int jur = -1;

  @override
  void initState() {
    super.initState();
    Churches.near(widget.at).then((x) {
      if (mounted) setState(() => l = x);
    });
  }

  @override
  Widget build(BuildContext context) {
    final all = l, count = <int, int>{};
    for (final (c, _) in all ?? const <(Church, double)>[]) {
      count[c.jur] = (count[c.jur] ?? 0) + 1;
    }
    final kinds = count.keys.toList()..sort((a, b) => count[b]!.compareTo(count[a]!));
    return Page2('Orthodox churches', [
      Text(tr('Closest to {0}', [widget.title]), style: txt(17, c: pal.muted)),
      const SizedBox(height: 10),
      if (all == null)
        Text(tr('Looking in the directory'), style: txt(17, c: pal.muted))
      else if (all.isEmpty)
        Text(tr('The directory knows no Orthodox church within {0}.', [distText(400)]), style: txt(17))
      else ...[
        BigButton('Show on the map', () {
          store.change(() => store.layers.add('churches'));
          _toMap(widget.at, all.first.$2 > 25 ? 9 : 11);
        }, icon: Icons.map_outlined),
        if (kinds.length > 1) ...[
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            Chip2('All', jur < 0, () => setState(() => jur = -1)),
            for (final k in kinds) Chip2(tr(Church.jurs[k]), jur == k, () => setState(() => jur = jur == k ? -1 : k)),
          ]),
        ],
        const SizedBox(height: 6),
        for (final (c, d) in all)
          if (jur < 0 || c.jur == jur) _ChurchRow(c, d),
        const SizedBox(height: 14),
        Text(_source(), style: txt(14, c: pal.muted)),
      ],
    ]);
  }
}

void _toMap(LatLon at, double zoom, {String name = ''}) {
  selected.value = null;
  chosenAirport.value = null;
  following.value = false;
  tab.value = 0;
  goHome();
  mapExtra.value = name.isEmpty ? null : MapExtra(const [], named: [(project(at.lat, at.lon), name)]);
  mainCamera.look(project(at.lat, at.lon), zoom);
}

class _ChurchRow extends StatelessWidget {
  final Church c;
  final double d;
  const _ChurchRow(this.c, this.d);
  @override
  Widget build(BuildContext context) => InkWell(
      onTap: () => go(ChurchScreen(c)),
      child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(vertical: 9),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
          child: Row(children: [
            const CrossIcon(size: 30),
            const SizedBox(width: 12),
            Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.title, style: txt(16, w: 700)),
              if (c.english.isNotEmpty && c.name.isNotEmpty) Text(c.english, style: txt(14)),
              Text([if (c.name.isNotEmpty && c.kind > 0) tr(Church.kinds[c.kind.clamp(0, 4)]), if (c.city.isNotEmpty) c.city, c.belongs].join(', '), style: txt(14, c: pal.muted)),
              if (c.times.isNotEmpty) Text(churchTimes(c.times), maxLines: 2, overflow: TextOverflow.ellipsis, style: txt(14, w: 600, c: pal.accent)),
            ])),
            const SizedBox(width: 10),
            Text(distText(d), style: figure(15)),
          ])));
}

/// One church: what the directory knows of it.
class ChurchScreen extends StatelessWidget {
  final Church c;
  const ChurchScreen(this.c, {super.key});

  @override
  Widget build(BuildContext context) {
    Widget fact(String head, String s) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [Heading(head), SelectableText(s, style: txt(18, h: 1.4))]);
    final site = Uri.tryParse(c.web)?.host ?? '';
    return Page2(c.title, [
      Row(children: [
        const CrossIcon(size: 40),
        const SizedBox(width: 12),
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          if (c.english.isNotEmpty && c.name.isNotEmpty) Text(c.english, style: txt(18, w: 700)),
          Text('${tr(Church.kinds[c.kind.clamp(0, 4)])}. ${c.belongs}', style: txt(16, c: pal.muted)),
        ])),
      ]),
      if (c.jur == Church.africa) ...[
        const SizedBox(height: 10),
        Text(tr('The Exarchate of Africa was set up by the Moscow Patriarchate in 2021. The Patriarchate of Alexandria, to which the Orthodox Church in Africa belongs, does not recognise it.'), style: txt(15, c: pal.muted)),
      ],
      if (c.times.isNotEmpty) fact('Open or services, as noted', churchTimes(c.times)),
      fact('Address', [if (c.place.isNotEmpty) c.place, world.country(c.country)].join(', ')),
      if (c.phone.isNotEmpty) fact('Telephone', '\u2066${c.phone}\u2069'),
      const SizedBox(height: 20),
      BigButton('Show on the map', () {
        store.change(() => store.layers.add('churches'));
        _toMap(c.at, 13, name: c.title);
      }, icon: Icons.map_outlined),
      if (site.isNotEmpty) ...[
        const SizedBox(height: 10),
        BigButton('Website of the parish', () => leaveApp(context, c.web, site), quiet: true, icon: Icons.open_in_new_rounded),
      ],
      const SizedBox(height: 10),
      BigButton('Others nearby', () => go(ChurchesScreen(c.at, c.title)), quiet: true, icon: Icons.church_outlined),
      const SizedBox(height: 16),
      Text(_source(), style: txt(14, c: pal.muted)),
    ]);
  }
}

/// Where should the church be? At the end of a trip, in a town, here.
class ChurchFinder extends StatefulWidget {
  const ChurchFinder({super.key});
  @override
  State<ChurchFinder> createState() => _ChurchFinderState();
}

class _ChurchFinderState extends State<ChurchFinder> {
  final field = TextEditingController();
  List<Town> found = const [];
  String note = '';
  bool looking = false;

  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  Future<void> _find(String s) async {
    final l = await Roads.towns(s);
    if (mounted && field.text == s) setState(() => found = l);
  }

  Future<void> _here() async {
    setState(() {
      looking = true;
      note = tr('Looking for your position');
    });
    LatLon? p;
    try {
      p = await whereAmI();
      note = p == null ? tr('Your position was not found. Type your town instead.') : '';
    } catch (e) {
      note = e == 'off' ? tr('Location is switched off on this phone. Type your town instead.') : tr('No permission for the location. Type your town instead.');
    }
    if (!mounted) return;
    setState(() => looking = false);
    if (p != null) go(ChurchesScreen(p, tr('Your place')));
  }

  @override
  Widget build(BuildContext context) {
    final ends = <String>{for (final t in store.trips) t.to};
    return Page2('Find an Orthodox church', [
      Text(tr('The whole directory is in the app: it works without internet, and nobody learns where you look.'), style: txt(16, c: pal.muted)),
      const SizedBox(height: 14),
      TextField(
          controller: field,
          onChanged: _find,
          style: txt(18),
          decoration: InputDecoration(hintText: tr('Town'), prefixIcon: Icon(Icons.search_rounded, color: pal.muted))),
      for (final t in found)
        ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(t.name, style: txt(17, w: 700)),
            subtitle: Text(world.country(t.country), style: txt(14, c: pal.muted)),
            onTap: () => go(ChurchesScreen(t.at, t.name))),
      if (Platform.isAndroid) ...[
        const SizedBox(height: 14),
        BigButton('Near me', looking ? null : _here, quiet: true, icon: Icons.my_location_rounded),
        Text(tr('Uses the satellites of the phone. Your place stays on this device.'), style: txt(14, c: pal.muted)),
      ],
      if (note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 8), child: Text(note, style: txt(16))),
      if (ends.isNotEmpty) const Heading('Where you are going'),
      for (final e in ends)
        if (offline.airport(e) case final a?) ...[
          ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.place_outlined, color: pal.accent),
              title: Text(a.place, style: txt(17, w: 700)),
              onTap: () => go(churchesAt(a))),
        ],
    ]);
  }
}

/// Around the hotel or the door one has saved there, or else around the airport's town.
ChurchesScreen churchesAt(Airport a) {
  final d = store.doors[a.icao];
  if (d is Map && d['a'] is List && (d['a'] as List).length == 2) {
    final l = d['a'] as List;
    return ChurchesScreen(LatLon((l[0] as num).toDouble(), (l[1] as num).toDouble()), '${d['n']}');
  }
  return ChurchesScreen(a.at, a.place);
}
