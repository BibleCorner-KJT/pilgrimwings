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
import 'find.dart';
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

/// A gate or another place where a way inside the airport can begin or end.
class Stop {
  /// 'gate', or a kind of [groundKinds].
  final String kind, name, where;
  final Offset pos;

  /// The map does not show the place; the middle of the building stands for it.
  final bool rough;
  const Stop(this.kind, this.name, this.where, this.pos, {this.rough = false});

  /// Every airport has these, even when its map does not show them.
  static const everywhere = {'exit', 'pass', 'check', 'customs', 'bags'};
  static Stop unmapped(AirMap m, String kind, Offset? near) =>
      Stop(kind, '', tr('Not on the map: counted from the middle of the building'), m.middleNear(near), rough: true);

  bool get isGate => kind == 'gate';
  String get title => isGate ? tr('Gate {0}', [name]) : tr(groundKinds[kind]!.$1);
  IconData get icon => isGate ? Icons.flight_rounded : groundKinds[kind]!.$2;
  Color get colour => isGate ? pal.accent : groundColours[kind]!;
  MapPin get pin => MapPin(pos, title, icon, colour: isGate ? null : colour);

  static Stop gate(AirMap m, (String, Offset) g) => Stop('gate', g.$1, m.terminalAt(g.$2), g.$2);
  static Stop place(AirMap m, GroundPlace p) => Stop(p.kind, p.name,
      [p.name, m.terminalAt(p.pos), if (p.level.isNotEmpty) tr('level {0}', [p.level])].where((s) => s.isNotEmpty).toSet().join(', '), p.pos);
}

/// The coloured round sign of a kind of place.
class KindDot extends StatelessWidget {
  final String kind;
  final double size;
  const KindDot(this.kind, {super.key, this.size = 40});
  @override
  Widget build(BuildContext context) => Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
          color: kind == 'gate' ? pal.accent : groundColours[kind],
          borderRadius: BorderRadius.circular(squareSigns.contains(kind) ? size * .26 : size / 2)),
      child: Icon(kind == 'gate' ? Icons.flight_rounded : groundKinds[kind]!.$2,
          size: size * .6, color: kind == 'gate' ? pal.onAccent : Colors.white));
}

/// From where, to which gate: the time is always in sight.
class GateScreen extends StatefulWidget {
  final Airport a;
  final String gate, from;

  /// Called with the gate that was chosen, to keep it with a coming flight,
  /// and with an empty one when it is taken away.
  final ValueChanged<String>? keep;
  const GateScreen(this.a, {super.key, this.gate = '', this.from = '', this.keep});
  @override
  State<GateScreen> createState() => _GateScreenState();
}

class _GateScreenState extends State<GateScreen> {
  AirMap? m;
  bool read = false;
  Stop? from, to;

  /// The gate that is kept with the trip.
  late String kept = widget.gate;
  Airport get a => widget.a;

  @override
  void initState() {
    super.initState();
    m = world.airMap(a.icao, () {});
    if (m != null) {
      _known();
    } else {
      world.readMap(a.icao).then((x) {
        if (!mounted) return;
        setState(() {
          m = x;
          _known();
        });
      });
    }
  }

  void _known() {
    read = true;
    if (m == null) return;
    to = _one(widget.gate);
    from = _one(widget.from);
  }

  Stop? _one(String s) => switch (findGates(m!, s)) { [final g] => Stop.gate(m!, g), _ => null };

  Future<void> _pick(bool start) async {
    final s = await Navigator.of(context).push(MaterialPageRoute<Stop>(
        builder: (_) => PickStop(a, m!, start ? tr('Where are you?') : tr('Where do you want to go?'), start ? to : from, start: start)));
    if (s == null || !mounted) return;
    setState(() => start ? from = s : to = s);
    if (!start && s.isGate && widget.keep != null && s.name != kept) _keep(s.name);
  }

  void _keep(String s) {
    final was = kept;
    widget.keep!(s);
    setState(() => kept = s);
    sayUndo(s.isEmpty ? tr('Gate removed from your trip') : tr('Gate {0} is kept with your trip', [s]), () {
      widget.keep!(was);
      if (mounted) {
        setState(() {
          kept = was;
          to = was.isEmpty ? to : _one(was) ?? to;
        });
      }
    });
  }

  Widget _end(bool start) {
    final s = start ? from : to;
    return InkWell(
        onTap: () => _pick(start),
        child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 70),
            child: Row(children: [
              const SizedBox(width: 14),
              if (s == null)
                Container(
                    width: 40, height: 40,
                    decoration: BoxDecoration(shape: BoxShape.circle, border: Border.all(color: pal.edge, width: 2)),
                    child: Icon(start ? Icons.person_pin_circle_outlined : Icons.flag_outlined, size: 22, color: pal.muted))
              else
                KindDot(s.kind),
              const SizedBox(width: 14),
              Expanded(
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(start ? tr('From') : tr('To'), style: txt(13, w: 600, c: pal.muted)),
                Text(s?.title ?? (start ? tr('Where are you?') : tr('Choose your gate')), style: txt(19, w: 700, h: 1.2)),
                if (s != null && s.where.isNotEmpty) Text(s.where, maxLines: s.rough ? 3 : 1, overflow: TextOverflow.ellipsis, style: txt(14, c: pal.muted)),
              ])),
            ])));
  }

  Widget _way(AirMap x) => Material(
      color: pal.raised,
      borderRadius: BorderRadius.circular(22),
      clipBehavior: Clip.antiAlias,
      child: Row(children: [
        Expanded(child: Column(children: [_end(true), Divider(height: 1, indent: 68, color: pal.line), _end(false)])),
        IconButton(
            tooltip: tr('Swap'),
            onPressed: () => setState(() {
                  final f = from;
                  from = to;
                  to = f;
                }),
            icon: Icon(Icons.swap_vert_rounded, color: pal.accent, size: 28)),
        const SizedBox(width: 6),
      ]));

  /// The closest place of each kind as large buttons: one tap shows the way.
  List<Widget> _near(AirMap x, Stop s) {
    final l = closestPlaces(a, x, s.pos), have = {for (final (p, _) in l) p.kind};
    final missing = [for (final k in groundKinds.keys) if (!have.contains(k)) tr(groundKinds[k]!.$1)];
    return [
      Heading(s.isGate ? tr('Closest to gate {0}', [s.name]) : tr('Closest to you')),
      LayoutBuilder(builder: (_, b) {
        final n = b.maxWidth > 560 ? 3 : 2, w = (b.maxWidth - 10 * (n - 1)) / n;
        return Wrap(spacing: 10, runSpacing: 10, children: [
          for (final (p, _) in l)
            SizedBox(
                width: w,
                child: Material(
                    color: pal.raised,
                    borderRadius: BorderRadius.circular(18),
                    child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => showGround(a, [if (!s.rough) s.pin, Stop.place(x, p).pin]),
                        child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Row(children: [
                              KindDot(p.kind, size: 36),
                              const SizedBox(width: 10),
                              Expanded(
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(tr(groundKinds[p.kind]!.$1), maxLines: 2, style: txt(15, w: 700, h: 1.15)),
                                Text(tr('{0} min', [walkBetween(a, x, s.pos, p.pos)]), style: figure(15, c: pal.accent)),
                              ])),
                            ]))))),
        ]);
      }),
      if (missing.isNotEmpty)
        Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Text(tr('Not on the free map of this airport: {0}.', [missing.join(', ')]), style: txt(14, c: pal.muted))),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final x = m, f = from, t = to;
    return Page2('Find my gate', [
      Text('${a.shortName} (${a.code})', style: txt(16, w: 600, c: pal.muted)),
      const SizedBox(height: 10),
      if (!read)
        const SizedBox.shrink()
      else if (x == null || x.gates.isEmpty && x.places.isEmpty) ...[
        Text(
            x == null
                ? tr('There is no map of this airport yet.')
                : tr('The gate numbers of this airport are not on the free map yet. The terminals are.'),
            style: txt(17)),
        const SizedBox(height: 14),
        BigButton('Show the airport', () => showGround(a, [MapPin(a.pos, a.code, Icons.local_airport_rounded)]),
            icon: Icons.map_outlined),
      ] else ...[
        _way(x),
        if (kept.isNotEmpty && t == null)
          Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(tr('Gate {0} is not on the map. Check the airport screens.', [kept]), style: txt(16))),
        const SizedBox(height: 14),
        if (f != null && t != null && f.pos != t.pos) ...[
          Text(tr('About {0} min on foot', [walkBetween(a, x, f.pos, t.pos)]), style: figure(28, h: 1.2)),
          Text(
              x.buildingAt(f.pos) == x.buildingAt(t.pos)
                  ? tr('In the same building.')
                  : tr('In another building. A train or bus, security or passport control can add time.'),
              style: txt(15, c: pal.muted)),
          const SizedBox(height: 14),
        ] else if (t != null)
          Padding(
              padding: const EdgeInsets.only(bottom: 14),
              child: Text(tr('Say where you are, and you see how long it takes.'), style: txt(16, c: pal.muted))),
        if (t != null && !t.rough || f != null && !f.rough)
          BigButton('Show on the map', () => showGround(a, [if (f != null && !f.rough) f.pin, if (t != null && !t.rough && t.pos != f?.pos) t.pin]), icon: Icons.map_outlined),
        if (widget.keep != null && kept.isNotEmpty) ...[
          const SizedBox(height: 10),
          BigButton(tr('Remove gate {0} from my trip', [kept]), () {
            if (to?.name == kept) to = null;
            _keep('');
          }, quiet: true, icon: Icons.delete_outline_rounded),
        ],
        if (t ?? f case final s?) ..._near(x, s),
        const SizedBox(height: 16),
        MapLevel(a),
        const SizedBox(height: 10),
        Text(
            tr('Walking times are estimates. Gates can change until the last minute: always follow the airport screens.{0}', [world.mapsFrom == null ? '' : tr(' Map from {0}, © OpenStreetMap contributors.', [dayText(world.mapsFrom!)])]),
            style: txt(14, c: pal.muted)),
      ],
      Boards(a),
    ]);
  }
}

/// Every gate and place of an airport, to tap or to type.
class PickStop extends StatefulWidget {
  final Airport a;
  final AirMap m;
  final String title;

  /// The other end of the way: the closest places come first.
  final Stop? other;
  final bool start;
  const PickStop(this.a, this.m, this.title, this.other, {super.key, this.start = false});
  @override
  State<PickStop> createState() => _PickStopState();
}

class _PickStopState extends State<PickStop> {
  final c = TextEditingController();
  String kind = '';
  AirMap get m => widget.m;

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  void _take(Stop s) => Navigator.of(context).pop(s);

  void _kind(String k) {
    final l = _of(k);
    if (l.isEmpty) return _take(Stop.unmapped(m, k, widget.other?.pos));
    l.length == 1 ? _take(l.first) : setState(() => kind = kind == k ? '' : k);
  }

  List<Stop> _of(String k) {
    final l = [for (final p in m.places) if (p.kind == k) Stop.place(m, p)], o = widget.other;
    if (o != null) l.sort((x, y) => (x.pos - o.pos).distanceSquared.compareTo((y.pos - o.pos).distanceSquared));
    return l;
  }

  Widget _row(Stop s, {bool first = false}) => ListTile(
      contentPadding: const EdgeInsets.symmetric(horizontal: 4),
      leading: KindDot(s.kind, size: 36),
      title: Text(s.where.isEmpty ? s.title : s.where, style: txt(16, w: 700)),
      subtitle: first && widget.other != null ? Text(tr('The closest one'), style: txt(14, w: 600, c: pal.accent)) : null,
      trailing: widget.other == null ? null : Text(tr('{0} min', [walkBetween(widget.a, m, widget.other!.pos, s.pos)]), style: figure(16)),
      onTap: () => _take(s));

  Widget _gate((String, Offset) g, [String more = '']) => Material(
      color: pal.raised,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _take(Stop.gate(m, g)),
          child: Container(
              constraints: const BoxConstraints(minWidth: 62, minHeight: 50),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                Text(g.$1, style: figure(19)),
                if (more.isNotEmpty) Text(more, style: txt(13, c: pal.muted)),
              ]))));

  @override
  Widget build(BuildContext context) {
    final typed = c.text.trim();
    final hits = findGates(m, typed);
    final kinds = [for (final k in groundKinds.keys) if (Stop.everywhere.contains(k) || m.places.any((p) => p.kind == k)) k];
    // Where one comes from first, or where one wants to go.
    if (!widget.start) kinds.sort((x, y) => (_goals.contains(x) ? 0 : 1) - (_goals.contains(y) ? 0 : 1));
    final words = typed.toLowerCase();
    final named = typed.length < 3 ? const <String>[] : [for (final k in kinds) if (tr(groundKinds[k]!.$1).toLowerCase().contains(words)) k];
    final halls = <String, List<(String, Offset)>>{};
    if (typed.isEmpty && kind.isEmpty) {
      for (final g in m.gates) {
        halls.putIfAbsent(m.terminalAt(g.$2), () => []).add(g);
      }
      for (final l in halls.values) {
        l.sort((x, y) => gateOrder(x.$1, y.$1));
      }
    }
    final names = halls.keys.toList()..sort((x, y) => x.isEmpty ? 1 : y.isEmpty ? -1 : gateOrder(x, y));
    return Page2(widget.title, [
      const SizedBox(height: 4),
      SearchField(c, tr('Gate number, such as B23'), (_) => setState(() => kind = ''), focus: false),
      const SizedBox(height: 12),
      if (typed.isEmpty) ...[
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final k in kinds)
            Material(
                color: kind == k ? pal.accent.withValues(alpha: .25) : pal.raised,
                borderRadius: BorderRadius.circular(22),
                child: InkWell(
                    borderRadius: BorderRadius.circular(22),
                    onTap: () => _kind(k),
                    child: Padding(
                        padding: const EdgeInsetsDirectional.fromSTEB(6, 6, 14, 6),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          KindDot(k, size: 32),
                          const SizedBox(width: 8),
                          Text(tr(groundKinds[k]!.$1), style: txt(15, w: 700)),
                        ])))),
        ]),
        if (kind.isNotEmpty)
          for (final (i, s) in _of(kind).take(40).indexed) _row(s, first: i == 0),
      ] else ...[
        Wrap(spacing: 8, runSpacing: 8, children: [for (final g in hits.take(60)) _gate(g, m.terminalAt(g.$2))]),
        for (final k in named)
          for (final (i, s) in (_of(k).isEmpty ? [Stop.unmapped(m, k, widget.other?.pos)] : _of(k)).take(8).indexed) _row(s, first: i == 0),
        if (hits.isEmpty && named.isEmpty) Text(tr('That gate is not on the map. Check the airport screens.'), style: txt(16)),
      ],
      for (final h in names) ...[
        Heading(h.isEmpty ? tr('Gates') : h),
        Wrap(spacing: 8, runSpacing: 8, children: [for (final g in halls[h]!) _gate(g)]),
      ],
    ]);
  }

  static const _goals = {'exit', 'bags', 'wc', 'food', 'duty', 'lounge', 'pray'};
}
