// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../app.dart';
import '../geo.dart';
import '../i18n.dart';
import '../road.dart';
import '../store.dart';
import '../widgets.dart';
import '../world.dart';
import 'timeline.dart';
import 'trips.dart';

const _by = {'car': Icons.directions_car_rounded, 'bike': Icons.directions_bike_rounded, 'foot': Icons.directions_walk_rounded};

/// How long the way to the airport takes, and when to leave.
class ReachCard extends StatelessWidget {
  final Trip trip;
  const ReachCard(this.trip, {super.key});

  @override
  Widget build(BuildContext context) {
    final t = trip, a = offline.airport(t.from), d = departure(t);
    final leave = d == null || a == null || t.home == null
        ? null
        : d.subtract(Duration(minutes: leadMinutes(t) + roadMinutes(t)!));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Heading(tr('How long does it take you to reach the airport?')),
      if (a != null)
        BigButton('Work it out for me', () => go(RoadScreen(t.key)), quiet: true, icon: Icons.route_rounded),
      Row(children: [
        Expanded(
            child: Slider(
                value: (t.home ?? 0).toDouble().clamp(0, 600),
                max: (t.home ?? 0) > 240 ? 600 : 240,
                divisions: (t.home ?? 0) > 240 ? 120 : 48,
                activeColor: pal.accent,
                onChanged: (v) => store.setTrip(t.copy(home: v.round())))),
        SizedBox(
            width: 82,
            child: Text(t.home == null ? tr('Not set') : leftText(Duration(minutes: t.home!)),
                textAlign: TextAlign.right, style: figure(15))),
      ]),
      if (t.home != null) ...[
        Text(tr('Your safety margin, for traffic and surprises'), style: txt(15, c: pal.muted)),
        const SizedBox(height: 8),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final m in const [0, 10, 20, 30, 45, 60])
            Chip2(m == 0 ? tr('None') : tr('{0} min', [m]), store.margin == m, () => store.change(() => store.margin = m)),
        ]),
        if (leave != null)
          Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(tr('Leave home at {0}', [clock(zoneTime(a!, leave) ?? leave)]),
                  style: txt(20, w: 700, c: pal.accent))),
      ],
    ]);
  }
}

/// Asks OpenStreetMap's route service, if the person allows it.
class RoadScreen extends StatefulWidget {
  final String keyOf;

  /// Where the person starts, for the test pictures.
  final Town? town;
  const RoadScreen(this.keyOf, {super.key, this.town});
  @override
  State<RoadScreen> createState() => _RoadScreenState();
}

class _RoadScreenState extends State<RoadScreen> with WidgetsBindingObserver {
  final field = TextEditingController();
  List<Town> found = const [];
  late Town? town = widget.town;

  /// Kept only while this page is open.
  LatLon? here;
  bool looking = false, busy = false;
  (int, double)? answer;
  String note = '';
  int _asked = 0;

  Trip? get trip => store.trips.where((t) => t.key == widget.keyOf).firstOrNull;
  LatLon? get from => here ?? town?.at;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (town != null) {
      field.text = town!.name;
      answer = (27, 31.3);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused && looking) _stop();
  }

  void _stop() {
    looking = false;
    Native.locateStop();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    if (looking) _stop();
    field.dispose();
    super.dispose();
  }

  Future<void> _find(String s) async {
    town = null;
    here = null;
    answer = null;
    final l = await Roads.towns(s);
    if (mounted && field.text == s) setState(() => found = l);
  }

  Future<void> _locate() async {
    setState(() {
      looking = true;
      town = null;
      answer = null;
      note = tr('Looking for your position');
      found = const [];
      field.clear();
    });
    try {
      for (var i = 0; i < 45 && looking && mounted; i++) {
        final l = await Native.locate();
        if (l != null) {
          // Blurred at once: the exact place is not kept, not even here.
          here = LatLon((l[0] * 100).round() / 100, (l[1] * 100).round() / 100);
          break;
        }
        await Future<void>.delayed(const Duration(seconds: 1));
      }
      note = here == null ? tr('Your position was not found. Type your town instead.') : '';
    } catch (e) {
      note = e == 'off' ? tr('Location is switched off on this phone. Type your town instead.') : tr('No permission for the location. Type your town instead.');
    }
    if (looking) _stop();
    if (mounted) setState(() {});
    if (here != null) _ask();
  }

  Future<void> _ask() async {
    final t = trip, p = from, a = t == null ? null : offline.airport(t.from);
    if (p == null || a == null || !store.roads || live.paused) return;
    if (distanceKm(p, a.at) > 1500) {
      setState(() => note = tr('{0} is very far from there. Is it the right town?', [a.shortName]));
      return;
    }
    final mine = ++_asked;
    setState(() {
      busy = true;
      answer = null;
      note = '';
    });
    (int, double)? r;
    var n = '';
    try {
      r = await Roads.ask(p, a.at, store.travelBy);
      if (r == null) n = tr('No way was found. Try another way of travelling, or set the time yourself.');
    } catch (_) {
      n = tr('The route service did not answer. Try again, or set the time yourself.');
    }
    if (!mounted || mine != _asked) return;
    setState(() {
      busy = false;
      answer = r;
      note = n;
    });
  }

  Widget _box(IconData icon, String title, String text) => Container(
      margin: const EdgeInsets.only(top: 18),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(color: pal.raised, borderRadius: BorderRadius.circular(18)),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Icon(icon, color: pal.accent),
        const SizedBox(width: 12),
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: txt(16, w: 700)),
          const SizedBox(height: 4),
          Text(text, style: txt(15)),
        ])),
      ]));

  Widget get _why => _box(
      Icons.shield_outlined,
      tr('Why "about"? To protect you.'),
      tr('PilgrimWings never tells anyone exactly where you are. It blurs your starting place on purpose, to about 1 km, before it asks for the way. So the time can differ by a few minutes, and your safety margin covers that.'));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final t = trip, a = t == null ? null : offline.airport(t.from);
        if (t == null || a == null) return const Page2('Way to the airport', []);
        if (!store.roads) {
          return Page2('Way to the airport', [
            const SizedBox(height: 8),
            Text(tr('A map of every road in the world is too large for a phone. So the app asks the free route service of OpenStreetMap, if you allow it.'), style: txt(16)),
            _box(Icons.visibility_outlined, tr('It sees'),
                tr('Your area, blurred to about 1 km, never your street or house. The airport. Car, bike or foot. Your internet address, like any website.')),
            _box(Icons.visibility_off_outlined, tr('It never sees'), tr('Your name, your flight, the day, or who travels with you.')),
            const SizedBox(height: 18),
            BigButton('Allow', () => store.change(() => store.roads = true)),
            const SizedBox(height: 10),
            BigButton('No, I set the time myself', () => Navigator.of(context).pop(), quiet: true),
            const SizedBox(height: 10),
            Text(tr('You can change this at any time under Privacy.'), style: txt(14, c: pal.muted)),
          ]);
        }
        return Page2('Way to the airport', [
          Text(tr('To {0}', [a.name]), style: txt(16, c: pal.muted)),
          const SizedBox(height: 14),
          Row(children: [
            for (final MapEntry(key: k, value: icon) in _by.entries) ...[
              if (k != 'car') const SizedBox(width: 8),
              Expanded(
                  child: Semantics(
                      selected: store.travelBy == k,
                      child: BigButton(switch (k) { 'car' => 'Car', 'bike' => 'Bike', _ => 'On foot' }, () {
                        if (store.travelBy == k) return;
                        store.change(() => store.travelBy = k);
                        _ask();
                      }, quiet: store.travelBy != k, icon: icon))),
            ]
          ]),
          const Heading('Where do you start?'),
          TextField(
              controller: field,
              onChanged: _find,
              style: txt(17),
              decoration: InputDecoration(
                  hintText: tr('Your town'),
                  hintStyle: txt(17, c: pal.muted),
                  prefixIcon: Icon(Icons.search_rounded, color: pal.muted),
                  filled: true,
                  fillColor: pal.raised,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none))),
          for (final x in found)
            ListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                title: Text(x.name, style: txt(16, w: 700)),
                subtitle: Text(world.country(x.country), style: txt(14, c: pal.muted)),
                onTap: () {
                  FocusScope.of(context).unfocus();
                  setState(() {
                    town = x;
                    here = null;
                    found = const [];
                    field.text = x.name;
                  });
                  _ask();
                }),
          if (Platform.isAndroid) ...[
            const SizedBox(height: 10),
            BigButton(looking ? tr('Looking for your position') : tr('Use my location'), looking ? null : _locate,
                quiet: true, icon: Icons.my_location_rounded),
          ],
          if (busy) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (note.isNotEmpty && !looking)
            Padding(padding: const EdgeInsets.only(top: 14), child: Text(note, style: txt(16, w: 600))),
          if (answer case (final m, final km)?) ...[
            const SizedBox(height: 22),
            Text(tr('About {0} on the way', [leftText(Duration(minutes: _five(m)))]), style: txt(32, w: 700, h: 1.15, c: pal.accent)),
            Text('\u2066${distText(km)}\u2069', style: txt(17, c: pal.muted)),
            const SizedBox(height: 4),
            Text(tr('Without traffic. With your safety margin: {0}', [leftText(Duration(minutes: _five(m) + store.margin))]), style: txt(16)),
            const SizedBox(height: 14),
            BigButton('Use this time', () {
              store.setTrip(t.copy(home: _five(m)));
              Navigator.of(context).pop();
            }),
          ],
          _why,
          const SizedBox(height: 14),
          Text(tr('Way and time: © OpenStreetMap contributors, by FOSSGIS. Towns: GeoNames.'), style: txt(13, c: pal.muted)),
          Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                  onPressed: () => leaveApp(context, 'https://www.openstreetmap.org/fixthemap', 'openstreetmap.org'),
                  child: Text(tr('Something wrong on the map? Help to fix it'), style: txt(14, c: pal.accent)))),
        ]);
      });
}

/// Rounded up to five minutes: more would only look exact.
int _five(int m) => (m / 5).ceil() * 5;
