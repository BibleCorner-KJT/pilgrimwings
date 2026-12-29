// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../app.dart';
import '../geo.dart';
import '../i18n.dart';
import '../offline.dart';
import '../road.dart';
import '../store.dart';
import '../streets.dart';
import '../widgets.dart';
import '../world.dart';
import 'timeline.dart';
import 'trips.dart';

const _by = {'car': Icons.directions_car_rounded, 'bike': Icons.directions_bike_rounded, 'foot': Icons.directions_walk_rounded};

/// How long the way to the airport takes, and when to leave.
String _hours(int m) => m % 60 == 0 ? tr('{0} h', [m ~/ 60]) : leftText(Duration(minutes: m));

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
      ],
      Heading(tr('How early do you want to be at the airport?')),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final m in const [0, 60, 90, 120, 150, 180, 240])
          Chip2(m == 0 ? tr('As advised: {0}', [_hours(usualLead(t))]) : _hours(m),
              (t.lead ?? store.lead) == m, () => store.setTrip(t.copy(lead: m))),
      ]),
      if ((t.lead ?? store.lead) != store.lead)
        Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
                onPressed: () => store.change(() => store.lead = t.lead!),
                child: Text(tr('Use this for all flights'), style: txt(15, w: 700, c: pal.accent)))),
      if (leadMinutes(t) < usualLead(t))
        Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(tr('Look up when your airline closes the luggage desk and the gate.'), style: txt(14, c: pal.muted))),
      if (leave != null)
          Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(tr('Leave home at {0}', [clock(zoneTime(a!, leave) ?? leave)]),
                  style: txt(20, w: 700, c: pal.accent))),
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
  final typing = FocusNode();
  List<Town> found = const [];
  late Town? town = widget.town;

  /// A place from the map or the satellites, blurred.
  LatLon? here;

  /// Whether [here] was chosen on the map or used before.
  String chosen = '';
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
    } else {
      unawaited(_before());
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
    typing.dispose();
    super.dispose();
  }

  /// The area that was used last time, kept locked on this device.
  Future<void> _before() async {
    try {
      final j = jsonDecode(await store.aside('start') ?? '') as Map;
      if (!mounted || from != null || field.text.isNotEmpty) return;
      setState(() {
        here = LatLon((j['a'] as num).toDouble(), (j['o'] as num).toDouble());
        chosen = 'before';
        field.text = '${j['n']}';
      });
      unawaited(_ask());
    } catch (_) {
      // The first time.
    }
  }

  void _forget() {
    unawaited(store.setAside('start', ''));
    setState(() {
      here = null;
      town = null;
      chosen = '';
      answer = null;
      note = '';
      field.clear();
    });
  }

  Future<void> _map() async {
    final p = from;
    if (p == null) return;
    if (!store.streets) store.change(() => store.streets = true);
    // The field itself lets go, or the keyboard comes back after the map.
    typing.unfocus();
    final r = await Navigator.of(context).push(MaterialPageRoute<(LatLon, (int, double)?)>(
        builder: (_) => StreetScreen(p, offline.airport(trip!.from)!, close: here != null)));
    if (r == null || !mounted) return;
    setState(() {
      here = r.$1;
      chosen = 'map';
      note = '';
      answer = r.$2;
      _asked++;
      busy = false;
    });
    if (r.$2 == null) unawaited(_ask());
  }

  Future<void> _find(String s) async {
    town = null;
    chosen = '';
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
          here = Roads.blur(LatLon(l[0], l[1]));
          chosen = 'gps';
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
              focusNode: typing,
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
                  typing.unfocus();
                  setState(() {
                    town = x;
                    here = null;
                    chosen = '';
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
          if (from != null && !looking) ...[
            const SizedBox(height: 10),
            BigButton(chosen == 'map' ? 'Move the pin' : 'Choose your place on the map', _map, quiet: chosen.isNotEmpty, icon: Icons.location_on_rounded),
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text(
                    switch (chosen) {
                      'map' => tr('From the place you chose on the map.'),
                      'before' => tr('From the place you used last time.'),
                      'gps' => tr('From where you are now.'),
                      _ => tr('From the middle of {0}. A town is large, so choose your own place for a better time.', [town?.name ?? '']),
                    },
                    style: txt(15, w: 600))),
            if (!store.streets)
              Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                      tr('The street map comes from OpenFreeMap. It sees which part of town you look at and your internet address, but not where your pin stands.'),
                      style: txt(14, c: pal.muted))),
          ],
          if (busy) const Padding(padding: EdgeInsets.all(24), child: Center(child: CircularProgressIndicator())),
          if (note.isNotEmpty && !looking)
            Padding(padding: const EdgeInsets.only(top: 14), child: Text(note, style: txt(16, w: 600))),
          if (answer case (final m, final km)?) ...[
            const SizedBox(height: 22),
            _Estimate(a, m),
            Text('\u2066${distText(km)}\u2069', style: txt(17, c: pal.muted)),
            const SizedBox(height: 4),
            Text(tr('Without traffic. With your safety margin: {0}', [leftText(Duration(minutes: _five(m) + store.margin))]), style: txt(16)),
            const SizedBox(height: 14),
            BigButton('Use this time', () {
              store.setTrip(t.copy(home: _five(m)));
              final p = Roads.blur(from!);
              unawaited(store.setAside('start', jsonEncode({'a': p.lat, 'o': p.lon, 'n': field.text.trim()})));
              Navigator.of(context).pop();
            }),
          ],
          if (chosen == 'before')
            Align(alignment: AlignmentDirectional.centerStart, child: TextButton(onPressed: _forget, child: Text(tr('Forget this place'), style: txt(15, w: 700, c: pal.accent)))),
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

class _Estimate extends StatelessWidget {
  final Airport a;
  final int m;
  const _Estimate(this.a, this.m);
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(tr('Estimated time to {0}', [a.iata.isEmpty ? a.shortName : a.iata]), style: txt(17, w: 700)),
        Text(tr('about {0}', [leftText(Duration(minutes: _five(m)))]), style: txt(32, w: 700, h: 1.15, c: pal.accent)),
      ]);
}

/// The streets of a town under a pin. Only the blurred area is ever sent.
class StreetScreen extends StatefulWidget {
  final LatLon start;
  final Airport to;

  /// Begin near the streets: the person was here already.
  final bool close;

  /// For the test pictures.
  final (int, double)? known;
  const StreetScreen(this.start, this.to, {super.key, this.close = false, this.known});
  @override
  State<StreetScreen> createState() => _StreetScreenState();
}

class _StreetScreenState extends State<StreetScreen> {
  final map = GlobalKey<StreetMapState>();
  late LatLon at = widget.start;
  late (int, double)? answer = widget.known;
  LatLon? _for;
  Timer? _rest;
  bool busy = false, ready = false;
  String note = '';
  int _asked = 0;

  @override
  void initState() {
    super.initState();
    Streets.open().whenComplete(() {
      if (!mounted) return;
      setState(() => ready = true);
      if (widget.known == null) _ask();
    });
  }

  @override
  void dispose() {
    _rest?.cancel();
    Streets.close();
    super.dispose();
  }

  void _moved(LatLon p, bool resting) {
    at = p;
    _rest?.cancel();
    if (resting) _rest = Timer(const Duration(milliseconds: 700), _ask);
  }

  /// In which language the names stand on the map.
  void _names() => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: pal.surface,
      builder: (c) => SafeArea(
          child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Text(tr('Names on the map'), style: txt(22, w: 700)),
                const SizedBox(height: 8),
                for (final (id, name) in [
                  ('app', languages[lang]!),
                  for (final l in languages.entries)
                    if (l.key != lang) (l.key, l.value),
                  ('local', tr('As written there')),
                ])
                  InkWell(
                      onTap: () {
                        store.change(() => store.mapNames = id);
                        Navigator.of(c).pop();
                        if (mounted) setState(() {});
                      },
                      child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          child: Row(children: [
                            Expanded(child: Text(name, style: txt(18, w: 600))),
                            if (store.mapNames == id || id == 'app' && store.mapNames == lang) Icon(Icons.check_rounded, color: pal.accent),
                          ]))),
                const SizedBox(height: 6),
                Text(tr('Where a name has no translation, it is written in letters you can read.'), style: txt(14, c: pal.muted)),
              ]))));

  Future<void> _ask() async {
    final p = Roads.blur(at);
    if (_for != null && _for!.lat == p.lat && _for!.lon == p.lon || live.paused) return;
    _for = p;
    final mine = ++_asked;
    setState(() {
      busy = true;
      note = '';
    });
    (int, double)? r;
    var n = '';
    try {
      if (distanceKm(p, widget.to.at) > 1500) {
        n = tr('{0} is very far from there. Is it the right town?', [widget.to.shortName]);
      } else {
        r = await Roads.ask(p, widget.to.at, store.travelBy);
        if (r == null) n = tr('No way was found. Try another way of travelling, or set the time yourself.');
      }
    } catch (_) {
      n = tr('The route service did not answer. Try again, or set the time yourself.');
      _for = null;
    }
    if (!mounted || mine != _asked) return;
    setState(() {
      busy = false;
      answer = r;
      note = n;
    });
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
              Expanded(child: Text(tr('Move the map until the pin stands where you start'), style: txt(18, w: 700, h: 1.2))),
            ])),
        Expanded(
            child: !ready
                ? const Center(child: CircularProgressIndicator())
                : Stack(fit: StackFit.expand, children: [
                    Semantics(
                        label: tr('Street map'),
                        child: StreetMap(key: map, start: widget.start, zoom: widget.close ? 14 : 12, onMove: _moved, blur: Roads.blur)),
                    PositionedDirectional(
                        end: 12,
                        bottom: 40,
                        child: Column(children: [
                          SquareButton(Icons.translate_rounded, tr('Names on the map'), _names),
                          const SizedBox(height: 10),
                          SquareButton(Icons.add_rounded, tr('Closer'), () => map.currentState?.step(1)),
                          const SizedBox(height: 10),
                          SquareButton(Icons.remove_rounded, tr('Farther away'), () => map.currentState?.step(-1)),
                        ])),
                    Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: Container(
                            color: const Color(0xD9FFFFFF),
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                            child: Text('© OpenFreeMap © OpenMapTiles © OpenStreetMap contributors', textDirection: TextDirection.ltr, textAlign: TextAlign.end, style: txt(12, c: const Color(0xFF333333))))),
                    Positioned(
                        top: 10,
                        left: 12,
                        right: 12,
                        child: ValueListenableBuilder(
                            valueListenable: Streets.changed,
                            builder: (_, __, ___) => Streets.failed < 3
                                ? const SizedBox.shrink()
                                : Container(
                                    padding: const EdgeInsets.all(12),
                                    decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(14)),
                                    child: Text(tr('The street map could not be loaded. Check your internet.'), style: txt(15, w: 600))))),
                  ])),
        Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(
                  height: 66,
                  child: Row(children: [
                    Expanded(
                        child: note.isNotEmpty
                            ? Text(note, maxLines: 3, overflow: TextOverflow.ellipsis, style: txt(15, w: 600))
                            : answer == null
                                ? Text(tr('Estimated time to {0}', [widget.to.iata.isEmpty ? widget.to.shortName : widget.to.iata]), style: txt(17, w: 700))
                                : Opacity(opacity: busy ? .45 : 1, child: FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: _Estimate(widget.to, answer!.$1)))),
                    if (busy) SizedBox.square(dimension: 24, child: CircularProgressIndicator(color: pal.accent, strokeWidth: 3)),
                  ])),
              Text(tr('Only the blue circle is used, never the exact place.'), style: txt(14, c: pal.muted)),
              const SizedBox(height: 10),
              BigButton('Start from here', () {
                final p = Roads.blur(at);
                final same = _for != null && _for!.lat == p.lat && _for!.lon == p.lon && !busy;
                Navigator.of(context).pop((p, same ? answer : null));
              }, icon: Icons.check_rounded),
            ])),
      ])));
}

/// Rounded up to five minutes: more would only look exact.
int _five(int m) => (m / 5).ceil() * 5;
