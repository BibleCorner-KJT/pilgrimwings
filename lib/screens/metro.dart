// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../app.dart';
import '../geo.dart';
import '../i18n.dart';
import '../metro.dart';
import '../offline.dart';
import '../widgets.dart';
import '../world.dart';
import 'find.dart';

/// White or black, whichever can be read on a line's colour.
Color onLine(int c) => Color(c).computeLuminance() > .42 ? const Color(0xFF101418) : Colors.white;

class LineBadge extends StatelessWidget {
  final MetroLine l;
  final double size;
  const LineBadge(this.l, {super.key, this.size = 15});
  @override
  Widget build(BuildContext context) => Container(
      constraints: BoxConstraints(minWidth: size * 1.9, maxWidth: 190),
      padding: EdgeInsets.symmetric(horizontal: size * .5, vertical: size * .16),
      decoration: BoxDecoration(color: Color(l.colour), borderRadius: BorderRadius.circular(size * .45), border: Border.all(color: pal.line, width: .8)),
      child: Text(l.badge, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis, style: txt(size, w: 700, c: onLine(l.colour))));
}

/// Every city with a map of its trains. Those of coming trips stand first.
class MetrosScreen extends StatefulWidget {
  const MetrosScreen({super.key});
  @override
  State<MetrosScreen> createState() => _MetrosScreenState();
}

class _MetrosScreenState extends State<MetrosScreen> {
  final c = TextEditingController();
  List<MetroEntry> l = const [];

  @override
  void initState() {
    super.initState();
    Metros.list().then((x) {
      if (mounted) setState(() => l = x);
    });
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  Widget _row(MetroEntry e) => InkWell(
      onTap: () => go(MetroScreen(e)),
      child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
          child: Row(children: [
            Flag(world.countryCode(e.country), width: 32),
            const SizedBox(width: 14),
            Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
              Text(tr(e.name), style: txt(17, w: 700)),
              Text(tr('{0} lines, {1} stations', [e.lines, e.stops]), style: txt(14, c: pal.muted)),
            ])),
            Icon(Icons.chevron_right_rounded, color: pal.muted),
          ])));

  @override
  Widget build(BuildContext context) {
    final q = plainStop(c.text.trim());
    final mine = {for (final t in store.trips) for (final a in [t.from, t.to]) offline.airport(a)?.iata ?? ''};
    final some = [for (final e in l) if (q.isEmpty || plainStop(tr(e.name)).contains(q) || plainStop(e.name).contains(q) || plainStop(world.country(e.country)).contains(q)) e];
    final soon = q.isEmpty ? [for (final e in some) if (e.airports.any(mine.contains)) e] : const <MetroEntry>[];
    return Page2('Trains and metro', [
      Text(tr('Which line, in which direction, and where to change. Everything is in the app: it works without internet, and nobody learns where you go.'), style: txt(16, c: pal.muted)),
      const SizedBox(height: 12),
      SearchField(c, tr('City or country'), (_) => setState(() {}), focus: false),
      if (soon.isNotEmpty) ...[const Heading('On your trips'), for (final e in soon) _row(e)],
      for (final g in const ['Canada', 'Europe', 'East Asia', 'Other cities'])
        if ([for (final e in some) if (Metros.groupOf(e) == g) e] case final x when x.isNotEmpty) ...[Heading(g), for (final e in x) _row(e)],
      const SizedBox(height: 16),
      Text(tr('Map data © OpenStreetMap contributors, ODbL.'), style: txt(14, c: pal.muted)),
    ]);
  }
}

/// The trains of one city: the map, and the way from one station to another.
class MetroScreen extends StatefulWidget {
  final MetroEntry entry;

  /// Where the way begins or ends, when the page is opened from a trip.
  final LatLon? from, to;
  final MetroCity? ready;
  const MetroScreen(this.entry, {super.key, this.from, this.to, this.ready});
  @override
  State<MetroScreen> createState() => _MetroScreenState();
}

class _MetroScreenState extends State<MetroScreen> {
  MetroCity? city;
  int? from, to;

  /// An airport as the beginning or the end, instead of one station.
  Airport? fromPort, toPort;
  List<MetroWay> ways = const [];
  int shown = 0;

  @override
  void initState() {
    super.initState();
    final r = widget.ready;
    r != null ? _open(r) : Metros.city(widget.entry).then((c) {
      if (mounted) setState(() => _open(c));
    });
  }

  void _open(MetroCity c) {
    city = c;
    Airport? port(LatLon p) => [for (final a in c.airports) if (offline.airport(a) case final x? when distanceKm(x.at, p) < 5) x].firstOrNull;
    int? stop(LatLon p) => c.near(p, km: 6).firstOrNull;
    if (widget.from case final p?) (fromPort = port(p)) ?? (from = stop(p));
    if (widget.to case final p?) (toPort = port(p)) ?? (to = stop(p));
    _find();
  }

  List<int> _ends(int? s, Airport? a) => a != null ? city!.atAirport(a.at).stops : s != null ? [s] : const [];

  void _find() {
    shown = 0;
    ways = city!.ways(_ends(from, fromPort), _ends(to, toPort));
  }

  void _set(bool start, {int? stop, Airport? port}) => setState(() {
        if (start) {
          from = stop;
          fromPort = port;
        } else {
          to = stop;
          toPort = port;
        }
        _find();
      });

  Future<void> _pick(bool start) async {
    final r = await Navigator.of(context).push(MaterialPageRoute<Object>(builder: (_) => PickMetro(city!, start ? tr('From') : tr('To'))));
    if (r is int) _set(start, stop: r);
    if (r is Airport) _set(start, port: r);
  }

  void _tapped(int s) {
    final c = city!;
    showModalBottomSheet<void>(
        context: context,
        backgroundColor: pal.surface,
        showDragHandle: true,
        constraints: const BoxConstraints(maxWidth: 560),
        builder: (x) => SafeArea(
            child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text(c.stops[s].label, style: txt(22, w: 700)),
                  if (c.stops[s].foreign) Text(c.stops[s].name, style: txt(18, c: pal.muted)),
                  const SizedBox(height: 10),
                  Wrap(spacing: 6, runSpacing: 6, children: [for (final k in c.linesAt[s].take(14)) LineBadge(c.lines[k])]),
                  const SizedBox(height: 16),
                  Row(children: [
                    Expanded(child: BigButton('From here', () { Navigator.pop(x); _set(true, stop: s); })),
                    const SizedBox(width: 10),
                    Expanded(child: BigButton('To here', () { Navigator.pop(x); _set(false, stop: s); }, quiet: true)),
                  ]),
                ]))));
  }

  Widget _end(String label, int? s, Airport? a, bool start) => InkWell(
      onTap: () => _pick(start),
      child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
          child: Row(children: [
            Icon(a != null ? Icons.local_airport_rounded : start ? Icons.trip_origin_rounded : Icons.place_rounded, color: pal.accent),
            const SizedBox(width: 12),
            SizedBox(width: 52, child: Text(label, style: txt(15, c: pal.muted))),
            Expanded(
                child: Text(a != null ? '${a.shortName} (${a.code})' : s == null ? tr('Choose a station') : city!.stops[s].full,
                    style: txt(17, w: 700, c: a == null && s == null ? pal.muted : pal.ink))),
          ])));

  Widget _way(MetroWay w) {
    final c = city!;
    Widget dot(Color x, {bool ring = false}) => Container(
        width: 16, height: 16, decoration: BoxDecoration(shape: BoxShape.circle, color: ring ? pal.surface : x, border: Border.all(color: x, width: 4)));
    Widget stop(int i, Color x, {bool bold = true}) => Row(children: [
          SizedBox(width: 34, child: Center(child: dot(x, ring: true))),
          const SizedBox(width: 10),
          Expanded(child: Text(c.stops[i].full, style: txt(17, w: bold ? 700 : 500))),
        ]);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final (k, l) in w.legs.indexed)
        if (l.line case final line?) ...[
          stop(l.stops.first, Color(line.colour)),
          IntrinsicHeight(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(width: 34, child: Center(child: Container(width: 7, color: Color(line.colour)))),
            const SizedBox(width: 10),
            Expanded(
                child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        LineBadge(line, size: 17),
                        if (l.also.isNotEmpty) Text(tr('or'), style: txt(14, c: pal.muted)),
                        for (final o in l.also) LineBadge(o, size: 14),
                      ]),
                      const SizedBox(height: 6),
                      Text(
                          l.ring
                              ? tr('The ring line. The next station must be {0}', [c.stops[l.towards].full])
                              : tr('Direction {0}', [c.stops[l.towards].full]),
                          style: txt(16, w: 700, c: pal.accent)),
                      Text(
                          l.stops.length == 2
                              ? tr('Get out at the next station, {0}', [minutesText(l.minutes)])
                              : tr('Get out at the {0}. station, {1}', [l.stops.length - 1, minutesText(l.minutes)]),
                          style: txt(15, c: pal.muted)),
                      if (l.stops.length > 2)
                        Text(tr('The station before: {0}', [c.stops[l.stops[l.stops.length - 2]].label]), style: txt(14, c: pal.muted)),
                    ]))),
          ])),
          if (k == w.legs.length - 1 || w.legs[k + 1].line == null) stop(l.stops.last, Color(line.colour))
          else
            Padding(
                padding: const EdgeInsets.only(left: 44, bottom: 6),
                child: Text(tr('Change here'), style: txt(15, w: 700, c: pal.accent))),
        ] else
          Padding(
              padding: const EdgeInsets.fromLTRB(5, 10, 0, 10),
              child: Row(children: [
                Icon(Icons.directions_walk_rounded, color: pal.muted),
                const SizedBox(width: 15),
                Expanded(child: Text(tr('Walk to {0}, {1}', [c.stops[l.stops.last].full, minutesText(l.minutes)]), style: txt(15, w: 600))),
              ])),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final c = city, e = widget.entry;
    if (c == null) return Page2(tr(e.name), const [SizedBox(height: 40)]);
    final way = ways.isEmpty ? null : ways[shown.clamp(0, ways.length - 1)];
    final none = _ends(from, fromPort).isEmpty && (from != null || fromPort != null) ? fromPort : _ends(to, toPort).isEmpty && (to != null || toPort != null) ? toPort : null;
    final asked = (from != null || fromPort != null) && (to != null || toPort != null);
    return Page2(tr(e.name), [
      ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: SizedBox(height: 330, child: MetroMap(c, way: way, from: _ends(from, fromPort).firstOrNull, to: _ends(to, toPort).firstOrNull, onStop: _tapped))),
      const SizedBox(height: 6),
      Row(children: [
        Expanded(child: Text(tr('Tap a station, or choose below.'), style: txt(14, c: pal.muted))),
        TextButton.icon(
            onPressed: () => go(_FullMap(c, way, _ends(from, fromPort).firstOrNull, _ends(to, toPort).firstOrNull)),
            icon: Icon(Icons.open_in_full_rounded, color: pal.accent, size: 20),
            label: Text(tr('Large map'), style: txt(15, w: 700, c: pal.accent))),
      ]),
      _end(tr('From'), from, fromPort, true),
      _end(tr('To'), to, toPort, false),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        Chip2(tr('Turn around'), false, () => setState(() {
              final s = from, p = fromPort;
              from = to;
              fromPort = toPort;
              to = s;
              toPort = p;
              _find();
            })),
        for (final a in c.airports)
          if (offline.airport(a) case final p?)
            Chip2(tr('To the airport, {0}', [p.code]), toPort?.icao == p.icao, () => _set(false, port: p)),
      ]),
      if (none != null) ...[
        const SizedBox(height: 16),
        Text(tr('No train of this map stops at {0}. Look for the airport bus, or ask at the station.', [none.shortName]), style: txt(16, w: 700)),
      ] else if (asked && way == null) ...[
        const SizedBox(height: 16),
        Text(tr('This is the same place, or no way was found.'), style: txt(16)),
      ],
      if (way != null) ...[
        Heading('${minutesText(way.minutes)}, ${way.changes == 0 ? tr('no change') : way.changes == 1 ? tr('1 change') : tr('{0} changes', [way.changes])}'),
        if (ways.length > 1) ...[
          Segments([tr('Fastest'), tr('Fewer changes')], shown, (i) => setState(() => shown = i)),
          const SizedBox(height: 14),
        ],
        _way(way),
        for (final a in {fromPort, toPort}.whereType<Airport>())
          if (!c.atAirport(a.at).inside)
            Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(tr('This train passes near {0} but does not go into it. For the last part, ask at the station for the bus, or take a taxi.', [a.shortName]), style: txt(16, w: 700))),
        const SizedBox(height: 12),
        Text(tr('The app knows the lines, not the timetable. Times are usual ones. Look at the signs for closed stations, the first and the last train, and for trains that do not stop everywhere.'),
            style: txt(14, c: pal.muted)),
      ],
      const Heading('Lines'),
      for (final l in c.lines)
        InkWell(
            onTap: () => go(LineScreen(c, l)),
            child: Container(
                constraints: const BoxConstraints(minHeight: 54),
                padding: const EdgeInsets.symmetric(vertical: 6),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
                child: Row(children: [
                  SizedBox(width: 96, child: Align(alignment: AlignmentDirectional.centerStart, child: LineBadge(l))),
                  const SizedBox(width: 10),
                  Expanded(
                      child: Text(tr('{0} to {1}', [c.stops[l.paths.first.first].label, c.stops[l.paths.first.last].label]),
                          maxLines: 2, overflow: TextOverflow.ellipsis, style: txt(15))),
                  Icon(Icons.chevron_right_rounded, color: pal.muted),
                ]))),
      const SizedBox(height: 14),
      Text('${tr('Map data © OpenStreetMap contributors, ODbL.')} ${dayText(DateTime.parse(c.date))}', style: txt(14, c: pal.muted)),
    ]);
  }
}

/// All stations of a line, for each way its trains run.
class LineScreen extends StatelessWidget {
  final MetroCity c;
  final MetroLine l;
  const LineScreen(this.c, this.l, {super.key});
  @override
  Widget build(BuildContext context) => Page2(l.title, [
        for (final p in l.paths) ...[
          Heading(tr('{0} to {1}', [c.stops[p.first].label, c.stops[p.last].label])),
          for (final (i, s) in p.indexed)
            IntrinsicHeight(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              SizedBox(
                  width: 28,
                  child: Stack(alignment: Alignment.center, children: [
                    Positioned(top: i == 0 ? 20 : 0, bottom: i == p.length - 1 ? 20 : 0, child: Container(width: 6, color: Color(l.colour))),
                    Container(width: 13, height: 13, decoration: BoxDecoration(shape: BoxShape.circle, color: pal.surface, border: Border.all(color: Color(l.colour), width: 3))),
                  ])),
              const SizedBox(width: 12),
              Expanded(
                  child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      child: Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                        Text(c.stops[s].full, style: txt(16, w: 600)),
                        for (final k in {for (final k in c.linesAt[s]) if (c.lines[k].badge != l.badge) c.lines[k].badge: k}.values.take(6)) LineBadge(c.lines[k], size: 11),
                      ]))),
            ])),
        ]
      ]);
}

class PickMetro extends StatefulWidget {
  final MetroCity c;
  final String title;
  const PickMetro(this.c, this.title, {super.key});
  @override
  State<PickMetro> createState() => _PickMetroState();
}

class _PickMetroState extends State<PickMetro> {
  final t = TextEditingController();

  @override
  void dispose() {
    t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.c, q = plainStop(t.text.trim());
    int rank(int i) => (plainStop(c.stops[i].label).startsWith(q) || plainStop(c.stops[i].name).startsWith(q) ? 0 : 1000) - c.linesAt[i].length;
    final l = [for (var i = 0; i < c.stops.length; i++) if (q.isEmpty || c.stops[i].fits(q)) i]..sort((a, b) => rank(a).compareTo(rank(b)));
    return Page2(widget.title, [
      SearchField(t, tr('Name of the station'), (_) => setState(() {})),
      if (q.isEmpty)
        for (final a in c.airports)
          if (offline.airport(a) case final p?) AirportRow(p, onTap: () => Navigator.of(context).pop(p)),
      if (l.isEmpty) Padding(padding: const EdgeInsets.only(top: 18), child: Text(tr('No station with that name'), style: txt(16, c: pal.muted))),
      for (final i in l.take(60))
        InkWell(
            onTap: () => Navigator.of(context).pop(i),
            child: Container(
                constraints: const BoxConstraints(minHeight: 54),
                padding: const EdgeInsets.symmetric(vertical: 8),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
                child: Row(children: [
                  Expanded(child: Text(c.stops[i].full, style: txt(17, w: 600))),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 150),
                      child: Wrap(spacing: 4, runSpacing: 4, alignment: WrapAlignment.end, children: [
                        for (final k in {for (final k in c.linesAt[i]) c.lines[k].badge: k}.values.take(5)) LineBadge(c.lines[k], size: 11)
                      ])),
                ]))),
    ]);
  }
}

class _FullMap extends StatelessWidget {
  final MetroCity c;
  final MetroWay? way;
  final int? from, to;
  const _FullMap(this.c, this.way, this.from, this.to);
  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: pal.surface,
      body: Stack(children: [
        Positioned.fill(child: MetroMap(c, way: way, from: from, to: to, whole: true)),
        SafeArea(child: Padding(padding: const EdgeInsets.all(12), child: SquareButton(Icons.arrow_back_rounded, tr('Back'), () => Navigator.of(context).pop(), on: true))),
      ]));
}

/// The lines as they lie in the city, side by side where they share a track.
class MetroMap extends StatefulWidget {
  final MetroCity c;
  final MetroWay? way;
  final int? from, to;
  final void Function(int)? onStop;
  final bool whole;
  const MetroMap(this.c, {super.key, this.way, this.from, this.to, this.onStop, this.whole = false});
  @override
  State<MetroMap> createState() => _MetroMapState();
}

class _MetroMapState extends State<MetroMap> {
  late List<Offset> at = _place(widget.c);
  late final segments = _segments(widget.c);

  /// The middle of the picture on the plan, and points for each kilometre.
  Offset mid = Offset.zero;
  double k = 20;
  bool _set = false;
  double _k0 = 20;
  Offset _mid0 = Offset.zero, _focal = Offset.zero;

  static List<Offset> _place(MetroCity c) {
    final cos = math.cos(c.at.lat * math.pi / 180);
    return [for (final s in c.stops) Offset((s.at.lon - c.at.lon) * 111.2 * cos, (c.at.lat - s.at.lat) * 111.2)];
  }

  /// Every piece between two stations, with the lines that use it.
  static Map<(int, int), List<int>> _segments(MetroCity c) {
    final m = <(int, int), List<int>>{};
    for (final (k, l) in c.lines.indexed) {
      for (final p in l.paths) {
        for (var i = 1; i < p.length; i++) {
          final s = p[i - 1] < p[i] ? (p[i - 1], p[i]) : (p[i], p[i - 1]);
          final v = m[s] ??= [];
          if (!v.any((x) => c.lines[x].colour == l.colour)) v.add(k);
        }
      }
    }
    return m;
  }

  void _fit(Size z) {
    final w = widget.way;
    final pts = w == null ? [for (final p in at) if (p.distance < 9) p] : [for (final l in w.legs) for (final s in l.stops) at[s]];
    final use = pts.length < 2 ? at : pts;
    var r = Rect.fromPoints(use.first, use.first);
    for (final p in use) {
      r = r.expandToInclude(Rect.fromPoints(p, p));
    }
    mid = r.center;
    k = math.min((z.width - 70) / math.max(r.width, .6), (z.height - 80) / math.max(r.height, .6)).clamp(3.0, 400.0);
    _set = true;
  }

  @override
  void didUpdateWidget(MetroMap o) {
    super.didUpdateWidget(o);
    if (o.way?.key != widget.way?.key) _set = false;
  }

  void _zoom(double f, Offset at, Size z) => setState(() {
        final p = mid + (at - z.center(Offset.zero)) / k;
        k = (k * f).clamp(3.0, 600.0);
        mid = p - (at - z.center(Offset.zero)) / k;
      });

  @override
  Widget build(BuildContext context) => LayoutBuilder(builder: (context, b) {
        final z = b.biggest;
        if (!_set) _fit(z);
        return Listener(
            onPointerSignal: (e) {
              if (e is PointerScrollEvent) {
                GestureBinding.instance.pointerSignalResolver.register(e, (_) => _zoom(math.exp(-e.scrollDelta.dy / 320), e.localPosition, z));
              }
            },
            child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onScaleStart: (d) {
                  _k0 = k;
                  _mid0 = mid;
                  _focal = d.localFocalPoint;
                },
                onScaleUpdate: (d) => setState(() {
                      final p = _mid0 + (_focal - z.center(Offset.zero)) / _k0;
                      k = (_k0 * d.scale).clamp(3.0, 600.0);
                      mid = p - (d.localFocalPoint - z.center(Offset.zero)) / k;
                    }),
                onDoubleTapDown: (d) => _zoom(1.9, d.localPosition, z),
                onDoubleTap: () {},
                onTapUp: widget.onStop == null
                    ? null
                    : (d) {
                        int? best;
                        var far = 26.0;
                        for (final (i, p) in at.indexed) {
                          final m = ((p - mid) * k + z.center(Offset.zero) - d.localPosition).distance;
                          if (m < far) (best, far) = (i, m);
                        }
                        if (best != null) widget.onStop!(best);
                      },
                child: CustomPaint(
                    size: z,
                    painter: _MetroPainter(widget.c, at, segments, mid, k, widget.way, widget.from, widget.to, pal.surface, pal.raised, pal.ink, pal.accent))));
      });
}

class _MetroPainter extends CustomPainter {
  final MetroCity c;
  final List<Offset> at;
  final Map<(int, int), List<int>> segments;
  final Offset mid;
  final double k;
  final MetroWay? way;
  final int? from, to;
  final Color paper, land, ink, accent;
  const _MetroPainter(this.c, this.at, this.segments, this.mid, this.k, this.way, this.from, this.to, this.paper, this.land, this.ink, this.accent);

  @override
  void paint(Canvas canvas, Size z) {
    canvas.clipRect(Offset.zero & z);
    canvas.drawRect(Offset.zero & z, Paint()..color = land);
    final o = z.center(Offset.zero), area = (Offset.zero & z).inflate(40);
    Offset p(int i) => (at[i] - mid) * k + o;
    final w = (k / 9).clamp(2.2, 6.5), faint = way != null;
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;
    segments.forEach((s, l) {
      final a = p(s.$1), b = p(s.$2);
      if (!area.overlaps(Rect.fromPoints(a, b).inflate(1))) return;
      final d = b - a, n = d.distance < .1 ? Offset.zero : Offset(-d.dy, d.dx) / d.distance;
      for (final (i, x) in l.indexed) {
        final off = n * ((i - (l.length - 1) / 2) * w);
        line
          ..strokeWidth = w
          ..color = Color(c.lines[x].colour).withValues(alpha: faint ? .22 : 1);
        canvas.drawLine(a + off, b + off, line);
      }
    });
    final on = <int>{};
    if (way case final y?) {
      for (final l in y.legs) {
        on.addAll(l.stops);
        final path = Path()..addPolygon([for (final s in l.stops) p(s)], false);
        if (l.line case final m?) {
          canvas.drawPath(path, line..strokeWidth = w + 5..strokeJoin = StrokeJoin.round..color = paper);
          canvas.drawPath(path, line..strokeWidth = w + 2..color = Color(m.colour));
        } else {
          final a = p(l.stops.first), b = p(l.stops.last), n = math.max(2, ((b - a).distance / 7).round());
          for (var i = 0; i <= n; i++) {
            canvas.drawCircle(Offset.lerp(a, b, i / n)!, 1.8, Paint()..color = ink);
          }
        }
      }
    }
    // Stations: large ones where lines meet.
    final names = <(int, int)>[];
    for (var i = 0; i < at.length; i++) {
      final q = p(i);
      if (!area.contains(q)) continue;
      final n = c.linesAt[i].length, mine = on.contains(i), key = i == from || i == to;
      if (k < 13 && n < 3 && !mine) continue;
      final r = key ? 7.0 : mine ? 4.6 : (n > 2 ? 4.4 : n > 1 ? 3.7 : 2.5) * (k / 26).clamp(.75, 1.4);
      canvas.drawCircle(q, r, Paint()..color = faint && !mine ? ink.withValues(alpha: .3) : key ? accent : ink);
      canvas.drawCircle(q, r * .58, Paint()..color = paper.withValues(alpha: faint && !mine ? .5 : 1));
      names.add((i, key ? 100 : mine ? 50 + n : faint ? 0 : n));
    }
    names.sort((a, b) => b.$2.compareTo(a.$2));
    final taken = <Rect>[];
    for (final (i, rank) in names) {
      if (rank < 50 && (faint && k < 90 || k < 14 && rank < 3 || k < 40 && rank < 2)) continue;
      final t = TextPainter(
          text: TextSpan(text: c.stops[i].label, style: TextStyle(fontFamily: wordFont, fontSize: rank >= 100 ? 14 : 11.5, color: ink, fontVariations: [FontVariation('wght', rank > 1 ? 700 : 560)],
              shadows: [for (final s in const [Offset(1, 0), Offset(-1, 0), Offset(0, 1), Offset(0, -1)]) Shadow(color: land, offset: s, blurRadius: 1.5)])),
          textDirection: TextDirection.ltr)
        ..layout(maxWidth: 170);
      final q = p(i);
      for (final d in [Offset(8, -t.height / 2), Offset(-8 - t.width, -t.height / 2), Offset(-t.width / 2, 8), Offset(-t.width / 2, -8 - t.height)]) {
        final r = (q + d) & t.size;
        if (taken.any((x) => x.overlaps(r)) || !(Offset.zero & z).inflate(2).contains(r.topLeft) || !(Offset.zero & z).inflate(2).contains(r.bottomRight)) continue;
        taken.add(r.inflate(1));
        t.paint(canvas, q + d);
        break;
      }
    }
    // How long a way on the plan is.
    final km = [.5, 1.0, 2.0, 5.0, 10.0, 20.0].firstWhere((x) => x * k > 46, orElse: () => 20.0), e = Offset(z.width - 16, z.height - 16);
    canvas.drawLine(e, e - Offset(km * k, 0), Paint()..color = ink..strokeWidth = 2);
    final t = TextPainter(text: TextSpan(text: distText(km), style: figure(12, c: ink)), textDirection: TextDirection.ltr)..layout();
    t.paint(canvas, e - Offset(t.width, t.height + 3));
  }

  @override
  bool shouldRepaint(_MetroPainter o) => o.mid != mid || o.k != k || o.way != way || o.from != from || o.to != to || o.land != land || o.c != c;
}

/// Opens the trains of the city of an airport; nothing where there are none.
class MetroButton extends StatelessWidget {
  final Airport a;

  /// Whether the way leads to the airport or away from it.
  final bool to;
  const MetroButton(this.a, {super.key, this.to = false});
  @override
  Widget build(BuildContext context) => FutureBuilder(
      future: Metros.forAirport(a.iata),
      builder: (_, s) => s.data == null
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: 10),
              child: BigButton(tr('Trains and metro in {0}', [tr(s.data!.name)]), () => go(MetroScreen(s.data!, from: to ? null : a.at, to: to ? a.at : null)),
                  quiet: true, icon: Icons.directions_subway_rounded)));
}
