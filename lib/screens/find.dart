// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../app.dart';
import '../live.dart';
import '../looks.dart';
import 'gate.dart';
import 'map_screen.dart';
import 'trips.dart';
import '../offline.dart';
import '../widgets.dart';

class SearchField extends StatelessWidget {
  final TextEditingController c;
  final String hint;
  final ValueChanged<String> onChanged;

  /// The keyboard opens by itself.
  final bool focus;
  const SearchField(this.c, this.hint, this.onChanged, {super.key, this.focus = true});

  @override
  Widget build(BuildContext context) => Stack(alignment: AlignmentDirectional.centerStart, children: [
        _field(context),
        // The hint is drawn here, because some phones did not show the field's own.
        ValueListenableBuilder(
            valueListenable: c,
            builder: (_, v, __) => v.text.isNotEmpty
                ? const SizedBox.shrink()
                : IgnorePointer(
                    child: Padding(
                        padding: const EdgeInsetsDirectional.only(start: 48, end: 12),
                        child: Text(hint,
                            maxLines: 1, overflow: TextOverflow.ellipsis, style: txt(16, c: pal.muted))))),
      ]);

  Widget _field(BuildContext context) => TextField(
      controller: c,
      autofocus: focus && !(ModalRoute.of(context)?.isFirst ?? true),
      autocorrect: false,
      enableSuggestions: false,
      textInputAction: TextInputAction.search,
      onChanged: onChanged,
      style: txt(17),
      decoration: InputDecoration(
          prefixIcon: Icon(Icons.search_rounded, color: pal.muted),
          filled: true,
          fillColor: pal.sea,
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: pal.edge, width: 1.5)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
              borderSide: BorderSide(color: pal.accent, width: 2))));
}

class FindScreen extends StatefulWidget {
  final String start;
  const FindScreen({super.key, this.start = ''});
  @override
  State<FindScreen> createState() => _FindScreenState();
}

class _FindScreenState extends State<FindScreen> {
  final c = TextEditingController();
  List<Aircraft> planes = [];
  List<Airport> ports = [];
  List<Airline> lines = [];
  bool busy = false;
  Timer? _wait;
  int _n = 0;

  @override
  void initState() {
    super.initState();
    if (widget.start.isEmpty) return;
    c.text = widget.start;
    WidgetsBinding.instance.addPostFrameCallback((_) => _type(widget.start));
  }

  @override
  void dispose() {
    _wait?.cancel();
    c.dispose();
    super.dispose();
  }

  bool _match(Aircraft a, String q) {
    String s(String v) => v.toUpperCase().replaceAll(RegExp(r'[^A-Z0-9]'), '');
    final k = s(q);
    return k.length >= 2 &&
        (s(a.callsign).startsWith(k) ||
            s(a.reg).startsWith(k) ||
            s(offline.flightLabel(a.callsign)).startsWith(k) ||
            s(a.type) == k);
  }

  void _type(String q) {
    _wait?.cancel();
    final mine = ++_n;
    setState(() {
      ports = offline.searchAirports(q, limit: 8);
      lines = offline.searchAirlines(q, limit: 5);
      planes = live.planes.values.where((a) => _match(a, q)).take(12).toList();
      busy = false;
    });
    final k = q.replaceAll(RegExp(r'[^A-Za-z0-9-]'), '');
    if (k.length < 3 || !k.contains(RegExp(r'[0-9-]'))) return;
    setState(() => busy = true);
    // Waits until typing stops, so the volunteer networks get one question.
    _wait = Timer(const Duration(milliseconds: 700), () async {
      final found = <String, Aircraft>{for (final a in planes) a.hex: a};
      for (final cs in offline.callsignsFor(q)) {
        final a = await live.byCallsign(cs);
        if (a != null) found[a.hex] = a;
        if (!mounted || mine != _n) return;
      }
      if (found.isEmpty) {
        final a = await live.byReg(k);
        if (a != null) found[a.hex] = a;
      }
      if (!mounted || mine != _n) return;
      setState(() {
        planes = found.values.toList();
        busy = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final nothing = c.text.trim().length > 1 &&
        !busy && planes.isEmpty && ports.isEmpty && lines.isEmpty;
    return Page2('Find', [
      const SizedBox(height: 8),
      SearchField(c, tr('Flight, airport, airline or tail number'), _type),
      if (c.text.isEmpty)
        Padding(
            padding: const EdgeInsets.only(top: 12),
            child: BigButton('Search from one city to another', () => go(const RouteScreen()),
                quiet: true, icon: Icons.alt_route_rounded)),
      if (planes.isNotEmpty || busy) const Heading('In the air now'),
      for (final a in planes) PlaneRow(a),
      if (busy)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 14),
            child: Text(tr('Searching live flights'), style: txt(15, c: pal.muted))),
      if (ports.isNotEmpty) const Heading('Airports'),
      for (final a in ports) AirportRow(a),
      if (lines.isNotEmpty) const Heading('Airlines'),
      for (final l in lines)
        ListTile(
            contentPadding: EdgeInsets.zero,
            leading: AirlineBadge(l.icao, size: 32),
            title: Text(l.name, style: txt(16, w: 700)),
            subtitle: Text(l.country, style: txt(14, c: pal.muted)),
            trailing: Text(tr('Show all flights'), style: txt(14, w: 700, c: pal.accent)),
            onTap: () {
              filter.set(() {
                filter.airlines
                  ..clear()
                  ..add(l.icao);
                filter.worldwide = true;
              });
              seeTheWorld();
              tab.value = 0;
              goHome();
            }),
      if (nothing)
        Padding(
            padding: const EdgeInsets.only(top: 24),
            child: Text(
                tr('Nothing found. A flight appears here only while it is in the air or taxiing.'),
                style: txt(16, c: pal.muted))),
      if (c.text.isEmpty)
        Padding(
            padding: const EdgeInsets.only(top: 20),
            child: Text(
                tr('Try a flight number such as AC 872, a city, an airport code or the registration painted on the tail.'),
                style: txt(16, c: pal.muted))),
    ]);
  }
}

class PickAirport extends StatefulWidget {
  final String title;

  /// Goes on to the gates instead of giving the airport back.
  final bool gates;
  const PickAirport(this.title, {super.key, this.gates = false});
  @override
  State<PickAirport> createState() => _PickAirportState();
}

class _PickAirportState extends State<PickAirport> {
  final c = TextEditingController();
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Page2(widget.title, [
        const SizedBox(height: 8),
        SearchField(c, tr('City or airport code'), (_) => setState(() {})),
        const SizedBox(height: 8),
        for (final a in offline.searchAirports(c.text))
          AirportRow(a, onTap: () => widget.gates ? go(GateScreen(a)) : Navigator.of(context).pop(a)),
      ]);
}

class PickAirline extends StatefulWidget {
  const PickAirline({super.key});
  @override
  State<PickAirline> createState() => _PickAirlineState();
}

class _PickAirlineState extends State<PickAirline> {
  final c = TextEditingController();
  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Page2('Airline', [
        const SizedBox(height: 8),
        SearchField(c, tr('Airline name or code'), (_) => setState(() {})),
        for (final l in offline.searchAirlines(c.text, limit: 30))
          ListTile(
              contentPadding: EdgeInsets.zero,
              leading: AirlineBadge(l.icao, size: 32),
              title: Text(l.name, style: txt(16, w: 700)),
              subtitle: Text(l.country, style: txt(14, c: pal.muted)),
              onTap: () => Navigator.of(context).pop(l)),
      ]);
}

class FilterScreen extends StatelessWidget {
  /// The tabs above it, when it is a part of the map options.
  final Widget? tabs;
  const FilterScreen({super.key, this.tabs});

  Future<void> _port(BuildContext context, bool from) async {
    final a = await Navigator.of(context).push(MaterialPageRoute<Airport>(
        builder: (_) => PickAirport(from ? tr('From') : tr('To'))));
    if (a != null) filter.set(() => from ? filter.from = a : filter.to = a);
  }

  Widget _end(BuildContext context, String label, Airport? a, bool from) => Expanded(
      child: Material(
          color: pal.raised,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _port(context, from),
              child: Padding(
                  padding: EdgeInsets.fromLTRB(from ? 16 : 30, 12, 8, 12),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(label, style: txt(14, c: pal.muted)),
                        Text(a?.code ?? tr('Any'), style: figure(26)),
                        Text(a?.place ?? tr('Choose an airport'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: txt(14, c: pal.muted)),
                      ])))));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([filter, live]),
      builder: (context, _) => Page2(tabs == null ? 'Filters' : 'Map options', [
            if (tabs != null) tabs!,
            const Heading('Route'),
            Stack(alignment: Alignment.center, children: [
              Row(children: [
                _end(context, tr('From'), filter.from, true),
                const SizedBox(width: 8),
                _end(context, tr('To'), filter.to, false),
              ]),
              SquareButton(Icons.swap_horiz_rounded, tr('Swap from and to'),
                  () => filter.set(() {
                        final t = filter.from;
                        filter.from = filter.to;
                        filter.to = t;
                      })),
            ]),
            if (filter.needsRoutes)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                      tr('Uses likely routes, for the part of the map you are looking at.'),
                      style: txt(14, c: pal.muted))),
            if (filter.from != null && filter.to != null)
              Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: BigButton(
                      'All flights on this route',
                      () => go(RouteScreen(from: filter.from, to: filter.to)),
                      quiet: true)),
            const Heading('Airline'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final k in filter.airlines.toList())
                Chip2('${offline.airlines[k]?.name ?? k}  ×', true,
                    () => filter.set(() => filter.airlines.remove(k))),
              Chip2('Add airline', false, () async {
                final l = await Navigator.of(context).push(
                    MaterialPageRoute<Airline>(builder: (_) => const PickAirline()));
                if (l != null) filter.set(() => filter.airlines.add(l.icao));
              }),
            ]),
            const Heading('Aircraft'),
            for (final row in const [['airliner', 'cargo', 'private'], ['small', 'heli', 'military']])
              Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(children: [
                    for (final (i, k) in row.indexed) ...[
                      if (i > 0) const SizedBox(width: 8),
                      Expanded(
                          child: _kind(k, tr(planeClasses[k]!.$1), planeClasses[k]!.$2)),
                    ]
                  ])),
            if (filter.fleet.isNotEmpty) ...[
              const SizedBox(height: 10),
              SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: filter.worldwide,
                  onChanged: (v) => filter.set(() => filter.worldwide = v),
                  title: Text(tr('Find them all over the world'), style: txt(16, w: 700)),
                  subtitle: Text(
                      filter.worldwide
                          ? tr('Found {0} so far. Zoom out to see them all', [thousands(live.fleetFound)])
                          : tr('Otherwise only on the part of the map you look at'),
                      style: txt(14, c: pal.muted))),
            ],
            const Heading('Flying above'),
            Row(children: [
              Expanded(
                  child: Slider(
                      value: filter.minAltM.toDouble(),
                      max: 12000,
                      divisions: 24,
                      label: altText((filter.minAltM / .3048).round()),
                      onChanged: (v) => filter.set(() => filter.minAltM = v.round()))),
              SizedBox(
                  width: 96,
                  child: Text(altText((filter.minAltM / .3048).round()),
                      textAlign: TextAlign.right, style: figure(16))),
            ]),
            const SizedBox(height: 24),
            Row(children: [
              Expanded(child: BigButton('Clear', filter.clear, quiet: true)),
              const SizedBox(width: 10),
              Expanded(
                  flex: 2,
                  child: BigButton(
                      tr('Show {0} on map', [thousands(live.planes.values.where(filter.shows).length)]),
                      () {
                        if (filter.worldwide && filter.fleet.isNotEmpty) seeTheWorld();
                        tab.value = 0;
                        goHome();
                      })),
            ]),
          ]));

  Widget _kind(String k, String name, String shape) {
    final on = filter.kinds.contains(k), ink = on ? pal.onAccent : pal.ink;
    return Semantics(
        selected: on,
        button: true,
        child: Material(
            color: on ? pal.accent : Colors.transparent,
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: BorderSide(color: on ? pal.accent : pal.edge, width: 1.5)),
            child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => filter.set(() {
                      if (!filter.kinds.remove(k)) filter.kinds.add(k);
                    }),
                child: SizedBox(
                    height: 92,
                    child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          PlaneIcon(offline.shapes[shape]!,
                              size: 40, color: on ? pal.onAccent : classColor(k)),
                          const SizedBox(height: 6),
                          Padding(
                              padding: const EdgeInsets.symmetric(horizontal: 4),
                              child: FittedBox(
                                  child: Text(name, style: txt(14, w: 600, c: ink)))),
                        ])))));
  }
}
