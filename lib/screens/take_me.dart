// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../address.dart';
import '../app.dart';
import '../geo.dart';
import '../i18n.dart';
import '../metro.dart';
import '../net.dart';
import '../store.dart';
import '../streets.dart';
import '../widgets.dart';
import 'find.dart';
import 'journey.dart';
import 'metro.dart';
import 'metro_map.dart';
import 'pilgrim.dart' show CrossIcon;

/// Where the phone is, from its own satellite receiver, for "Take me there".
/// It stays on this device. Null when nothing was found in time; throws
/// "off" or "denied".
Future<LatLon?> whereAmI({int seconds = 30}) async {
  final end = DateTime.now().add(Duration(seconds: seconds));
  try {
    while (DateTime.now().isBefore(end)) {
      final l = await Native.locate();
      if (l != null && (l.length < 6 || l[5] < 120)) return LatLon(l[0], l[1]);
      await Future<void>.delayed(const Duration(milliseconds: 900));
    }
    return null;
  } finally {
    unawaited(Native.locateStop());
  }
}

CitySpot myPlace(LatLon p) => CitySpot(tr('Your place'), p, kind: 'me');

/// "I do not know where I am, and I want to go home." The app finds the place
/// and the city, asks where to go, and shows the best way.
class TakeMe extends StatefulWidget {
  /// For the test pictures.
  final String? still;
  const TakeMe({super.key, this.still});
  @override
  State<TakeMe> createState() => _TakeMeState();
}

class _TakeMeState extends State<TakeMe> {
  bool busy = false;
  late String note = widget.still ?? '';

  Future<void> _find() async {
    setState(() {
      busy = true;
      note = '';
    });
    var say = '';
    try {
      final p = await whereAmI();
      if (!mounted) return;
      if (p == null) {
        say = tr('No satellites could be received here. Go outside or to a window, or choose the city yourself.');
      } else {
        final e = await Metros.around(p);
        if (!mounted) return;
        if (e != null) {
          setState(() => busy = false);
          go(MetroScreen(e, here: myPlace(p), ask: true));
          return;
        }
        final all = [...await Metros.list()]..sort((a, b) => distanceKm(a.at, p).compareTo(distanceKm(b.at, p)));
        say = tr('The app knows no buses or trains where you are. The nearest city it knows is {0}, {1} away.', [tr(all.first.name), distText(distanceKm(all.first.at, p))]);
      }
    } catch (e) {
      say = e == 'off' ? tr('Location is switched off on this phone.') : tr('No permission for the location.');
    }
    if (mounted) setState(() {
      busy = false;
      note = say;
    });
  }

  @override
  Widget build(BuildContext context) => Page2('Take me there', [
        Text(tr('You say where you want to go. The app shows the best way: on foot, by bus, metro or train, step by step, with where to change.'), style: txt(17, h: 1.35)),
        const SizedBox(height: 20),
        if (Platform.isAndroid) ...[
          BigButton(busy ? 'Looking for satellites' : 'Start from where I am', busy ? null : _find, icon: Icons.my_location_rounded),
          const SizedBox(height: 10),
        ],
        BigButton('From city to city', () => go(const JourneyScreen()), quiet: true, icon: Icons.train_rounded),
        const SizedBox(height: 10),
        BigButton('Choose the city myself', () => go(const MetrosScreen()), quiet: Platform.isAndroid, icon: Icons.location_city_rounded),
        if (busy) Padding(padding: const EdgeInsets.only(top: 18), child: LinearProgressIndicator(color: pal.accent, backgroundColor: pal.line)),
        if (note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 18), child: Text(note, style: txt(16, w: 650))),
        const SizedBox(height: 22),
        Text(tr('It works without internet, in {0} cities. In {1} of them every city bus is there too; elsewhere there are the metro, trams and trains. Your place stays on this device: it is not saved and not sent.', [98, 32]), style: txt(15, c: pal.muted)),
      ]);
}

IconData _kindIcon(String k) => switch (k) {
      'h' => Icons.local_hospital_rounded,
      'u' => Icons.school_rounded,
      't' => Icons.stadium_rounded,
      'l' => Icons.storefront_rounded,
      'p' => Icons.park_rounded,
      'm' => Icons.museum_rounded,
      'a' => Icons.home_rounded,
      _ => Icons.place_rounded,
    };

/// The beginning or the end of a way: a station or stop, an airport, a known
/// place, a point on the map, where one is, or an address.
class PickMetro extends StatefulWidget {
  final MetroCity c;
  final String title;
  final MetroEntry entry;

  /// For the test pictures.
  final String typed;
  const PickMetro(this.c, this.title, {super.key, required this.entry, this.typed = ''});
  @override
  State<PickMetro> createState() => _PickMetroState();
}

class _PickMetroState extends State<PickMetro> {
  late final t = TextEditingController(text: widget.typed);
  List<CitySpot> places = const [];
  List<CitySpot>? found;
  bool busy = false, looking = false;
  String note = '';

  @override
  void initState() {
    super.initState();
    Metros.places(widget.entry).then((l) {
      if (mounted) setState(() => places = l);
    });
  }

  @override
  void dispose() {
    t.dispose();
    super.dispose();
  }

  void _take(Object x) => Navigator.of(context).pop(x);

  Future<void> _me() async {
    setState(() {
      looking = true;
      note = '';
    });
    try {
      final p = await whereAmI();
      if (!mounted) return;
      if (p != null && distanceKm(p, widget.c.at) < 90) return _take(myPlace(p));
      note = p == null ? tr('No satellites could be received here. Go outside or to a window, or choose a place yourself.') : tr('You are not in this city now.');
    } catch (e) {
      note = e == 'off' ? tr('Location is switched off on this phone.') : tr('No permission for the location.');
    }
    if (mounted) setState(() => looking = false);
  }

  Future<void> _point() async {
    final r = await Navigator.of(context).push(MaterialPageRoute<CitySpot>(builder: (_) => PointPicker(widget.c)));
    if (r != null && mounted) _take(r);
  }

  Future<void> _addresses() async {
    if (!store.addresses) {
      final yes = await showDialog<bool>(
          context: context,
          builder: (c) => AlertDialog(
                  backgroundColor: pal.raised,
                  title: Text(tr('Look for addresses on the internet?'), style: txt(20, w: 700)),
                  content: Text(tr('The free search of OpenStreetMap gets the address you type and the city, and your internet address, like any website. It never gets where you are. You can change this at any time under Privacy.'), style: txt(16)),
                  actions: [
                    TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('No'), style: txt(16, w: 700))),
                    TextButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Allow'), style: txt(16, w: 700, c: pal.accent))),
                  ]));
      if (yes != true || !mounted) return;
      store.change(() => store.addresses = true);
    }
    setState(() {
      busy = true;
      note = '';
      found = null;
    });
    try {
      final l = await Addresses.ask(t.text, widget.c.at);
      if (!mounted) return;
      found = l;
      if (l.isEmpty) note = tr('No address was found. Try the street and the number only.');
    } on PrivateMode {
      note = tr('Private mode is on: nothing goes out to the internet.');
    } catch (_) {
      note = tr('The address search did not answer. Check your internet.');
    }
    if (mounted) setState(() => busy = false);
  }

  Widget _row(IconData i, String s, Object x, {String under = '', List<Widget> right = const []}) => InkWell(
      onTap: () => _take(x),
      child: Container(
          constraints: const BoxConstraints(minHeight: 54),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
          child: Row(children: [
            if (x is CitySpot && x.kind == 'c') const CrossIcon(size: 24) else Icon(i, color: pal.muted, size: 24),
            const SizedBox(width: 12),
            Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(s, style: txt(17, w: 600)),
              if (under.isNotEmpty) Text(under, style: txt(14, c: pal.muted)),
            ])),
            if (right.isNotEmpty) ...[
              const SizedBox(width: 8),
              ConstrainedBox(constraints: const BoxConstraints(maxWidth: 140), child: Wrap(spacing: 4, runSpacing: 4, alignment: WrapAlignment.end, children: right)),
            ],
          ])));

  @override
  Widget build(BuildContext context) {
    final c = widget.c, q = plainStop(t.text.trim());
    int rails(int i) => c.linesAt[i].where((k) => !c.lines[k].bus).length;
    int rank(int i) => (plainStop(c.stops[i].label).startsWith(q) || plainStop(c.stops[i].name).startsWith(q) ? 0 : 1000) - math.min(20, rails(i)) * 40 - c.linesAt[i].length;
    final some = [
      for (var i = 0; i < c.real; i++)
        if (c.linesAt[i].isNotEmpty && (q.isEmpty ? rails(i) > 0 : c.stops[i].fits(q))) i
    ]..sort((a, b) => rank(a).compareTo(rank(b)));
    // Both sides of a street have the same name.
    final stops = <int>[];
    for (final i in some) {
      if (stops.length > 24) break;
      if (!stops.any((j) => c.stops[j].name == c.stops[i].name && distanceKm(c.stops[i].at, c.stops[j].at) < .3)) stops.add(i);
    }
    final near = [for (final p in places) if (q.isEmpty || p.fits(q)) p];
    final typed = t.text.trim();
    final bus = c.lines.any((l) => l.quiet);
    return Page2(widget.title, [
      SearchField(t, tr(bus ? 'Station, stop, street or place' : 'Station or place'), (_) => setState(() => found = null), focus: widget.typed.isEmpty && !Platform.isAndroid),
      const SizedBox(height: 10),
      if (q.isEmpty) ...[
        if (Platform.isAndroid) ...[
          BigButton(looking ? 'Looking for satellites' : 'Where I am now', looking ? null : _me, icon: Icons.my_location_rounded),
          const SizedBox(height: 8),
        ],
        BigButton('Choose on the map', _point, quiet: true, icon: Icons.map_outlined),
      ],
      if (note.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(note, style: txt(15, w: 650))),
      if (q.isEmpty)
        for (final a in c.airports)
          if (offline.airport(a) case final p?) AirportRow(p, onTap: () => _take(p)),
      if (q.isNotEmpty && near.isNotEmpty) ...[
        const Heading('Known places'),
        for (final p in near.take(8)) _row(_kindIcon(p.kind), p.full, p),
      ],
      if (stops.isNotEmpty) Heading(bus && q.isNotEmpty ? 'Stations and stops' : 'Stations'),
      for (final i in stops.take(q.isEmpty ? 12 : 25))
        _row(rails(i) > 0 ? Icons.directions_subway_rounded : Icons.directions_bus_rounded, c.stops[i].full, i,
            right: [for (final k in {for (final k in c.linesAt[i]) c.lines[k].badge: k}.values.take(5)) LineBadge(c.lines[k], size: 11)]),
      if (q.isEmpty && near.isNotEmpty) ...[
        const Heading('Known places'),
        for (final p in near.take(30)) _row(_kindIcon(p.kind), p.full, p),
      ],
      if (q.isNotEmpty && stops.isEmpty && near.isEmpty) Padding(padding: const EdgeInsets.symmetric(vertical: 14), child: Text(tr('Nothing in the app has this name.'), style: txt(16, c: pal.muted))),
      if (q.length > 2) ...[
        const Heading('Address'),
        for (final p in found ?? const <CitySpot>[]) _row(_kindIcon(p.kind), p.full, p),
        if (found == null || found!.isEmpty)
          Padding(
              padding: const EdgeInsets.only(top: 4),
              child: BigButton(busy ? tr('Searching') : tr('Look for the address {0}', [typed]), busy ? null : _addresses, quiet: true, icon: Icons.travel_explore_rounded)),
        const SizedBox(height: 6),
        Text(found != null && found!.isNotEmpty ? tr('Addresses © OpenStreetMap contributors, ODbL.') : tr('Only this needs the internet.'), style: txt(14, c: pal.muted)),
      ],
    ]);
  }
}

/// A place chosen under a pin: on the map of the lines, which needs no
/// internet, or on a street map, for those who allow it.
class PointPicker extends StatefulWidget {
  final MetroCity c;
  const PointPicker(this.c, {super.key});
  @override
  State<PointPicker> createState() => _PointPickerState();
}

class _PointPickerState extends State<PointPicker> {
  final map = GlobalKey<MetroMapState>(), streetMap = GlobalKey<StreetMapState>();
  final under = ValueNotifier<LatLon?>(null);
  bool streets = false;
  LatLon? start;

  @override
  void initState() {
    super.initState();
    if (store.streets && !Net.off) _open();
  }

  @override
  void dispose() {
    if (streets) Streets.close();
    under.dispose();
    super.dispose();
  }

  void _open() {
    start = map.currentState?.place ?? widget.c.at;
    Streets.open().whenComplete(() {
      if (!mounted) return Streets.close();
      setState(() => streets = true);
    });
  }

  LatLon get _now => streets ? under.value ?? start! : map.currentState?.place ?? widget.c.at;

  Future<void> _allow() async {
    final yes = store.streets || await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
                backgroundColor: pal.raised,
                title: Text(tr('Show the streets?'), style: txt(20, w: 700)),
                content: Text(tr('The street map comes from the internet. Its server sees which part of the city you look at, in pieces about 2 km wide, not where your pin stands.'), style: txt(16)),
                actions: [
                  TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('No'), style: txt(16, w: 700))),
                  TextButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Allow'), style: txt(16, w: 700, c: pal.accent))),
                ])) == true;
    if (!yes || !mounted) return;
    if (Net.off) return say(tr('Private mode is on: nothing goes out to the internet.'));
    if (!store.streets) store.change(() => store.streets = true);
    _open();
  }

  String _near(LatLon p) {
    final i = widget.c.near(p, km: 5).firstOrNull;
    return i == null ? '' : widget.c.stops[i].label;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: pal.surface,
      body: SafeArea(
          child: Column(children: [
        Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
            child: Row(children: [
              SquareButton(Icons.arrow_back_rounded, tr('Back'), () => Navigator.of(context).pop()),
              const SizedBox(width: 14),
              Expanded(child: Text(tr('Move the map until the pin stands on the place'), style: txt(18, w: 700, h: 1.2))),
            ])),
        Expanded(
            child: Stack(fit: StackFit.expand, children: [
          if (streets) ...[
            StreetMap(key: streetMap, start: start!, zoom: 13.5, onMove: (p, _) => under.value = p),
            PositionedDirectional(
                end: 12,
                bottom: 40,
                child: Column(children: [
                  SquareButton(Icons.add_rounded, tr('Closer'), () => streetMap.currentState?.step(1)),
                  const SizedBox(height: 10),
                  SquareButton(Icons.remove_rounded, tr('Farther away'), () => streetMap.currentState?.step(-1)),
                ])),
            Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                    color: const Color(0xD9FFFFFF),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    child: Text('© OpenFreeMap © OpenMapTiles © OpenStreetMap contributors', textDirection: TextDirection.ltr, textAlign: TextAlign.end, style: txt(12, c: const Color(0xFF333333))))),
          ] else ...[
            MetroMap(widget.c, key: map, onFrame: (p) => under.value = p),
            IgnorePointer(
                child: Center(
                    child: Transform.translate(offset: const Offset(0, -24), child: Icon(Icons.place_rounded, size: 52, color: pal.accent, shadows: const [Shadow(color: Color(0x80000000), blurRadius: 6, offset: Offset(0, 2))])))),
          ],
        ])),
        Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              ValueListenableBuilder(
                  valueListenable: under,
                  builder: (_, p, __) => Text(_near(p ?? widget.c.at).isEmpty ? '' : tr('Close to {0}', [_near(p ?? widget.c.at)]), maxLines: 2, overflow: TextOverflow.ellipsis, style: txt(16, w: 650))),
              const SizedBox(height: 10),
              BigButton('This place', () {
                final p = _now, n = _near(p);
                Navigator.of(context).pop(CitySpot(n.isEmpty ? tr('Place on the map') : tr('Close to {0}', [n]), p, kind: 'p0'));
              }, icon: Icons.check_rounded),
              if (!streets) ...[
                const SizedBox(height: 8),
                BigButton('Show the streets', _allow, quiet: true, icon: Icons.signpost_rounded),
              ],
            ])),
      ])));
}
