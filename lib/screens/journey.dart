// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';

import '../app.dart';
import '../geo.dart';
import '../i18n.dart';
import '../metro.dart';
import '../widgets.dart';
import '../world.dart';
import 'find.dart';
import 'metro.dart';

/// A city with its buses and metro, or just a station of the railway.
class TrainTown {
  final String file, name, note;
  final LatLon at;
  final String country;
  const TrainTown(this.file, this.name, this.note, this.at, [this.country = '']);
}

/// The way from one city to another: through the first one to its station,
/// by train, and through the other one to the goal.
class JourneyScreen extends StatefulWidget {
  final MetroEntry? from;

  /// For the test pictures.
  final (TrainTown, TrainTown)? still;
  const JourneyScreen({super.key, this.from, this.still});
  @override
  State<JourneyScreen> createState() => _JourneyScreenState();
}

/// A city as an end of a journey, if a train stops there.
Future<TrainTown?> townOf(MetroEntry e) async {
  final r = await Metros.rail(), i = await Metros.mainStation(e);
  return i == null ? null : TrainTown(e.file, tr(e.name), world.country(e.country), r.stops[i].at, e.country);
}

class _JourneyScreenState extends State<JourneyScreen> {
  late TrainTown? from = widget.still?.$1, to = widget.still?.$2;
  bool busy = false;

  @override
  void initState() {
    super.initState();
    if (widget.from case final e?) {
      townOf(e).then((t) {
        if (mounted) setState(() => from = t);
      });
    }
  }

  Future<void> _pick(bool start) async {
    final t = await Navigator.of(context).push(MaterialPageRoute<TrainTown>(builder: (_) => PickTown(tr(start ? 'From' : 'To'))));
    if (t == null || !mounted) return;
    setState(() => start ? from = t : to = t);
  }

  Future<void> _show() async {
    final a = from!, b = to!;
    setState(() => busy = true);
    final e = Metros.between(a.file, b.file, a.name, b.name, a.at, b.at);
    // The joined map is made here, so that the next page opens at once.
    await Future<void>.delayed(const Duration(milliseconds: 60));
    final c = await Metros.city(e);
    if (!mounted) return;
    setState(() => busy = false);
    go(MetroScreen(e, ready: c, fromTown: (a.file, a.name), toTown: (b.file, b.name)));
  }

  Widget _end(String label, TrainTown? t, bool start) => InkWell(
      onTap: () => _pick(start),
      child: Container(
          constraints: const BoxConstraints(minHeight: 66),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
          child: Row(children: [
            Icon(start ? Icons.trip_origin_rounded : Icons.place_rounded, color: pal.accent),
            const SizedBox(width: 12),
            SizedBox(width: 52, child: Text(label, style: txt(15, c: pal.muted))),
            Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t?.name ?? tr('Choose a city or a station'), style: txt(18, w: 700, c: t == null ? pal.muted : pal.ink)),
              if (t != null && t.note.isNotEmpty) Text(t.note, style: txt(14, c: pal.muted)),
            ])),
            Icon(Icons.chevron_right_rounded, color: pal.muted),
          ])));

  @override
  Widget build(BuildContext context) => Page2('From city to city', [
        Text(tr('Which train to take, where to change and about how long it takes, with the way through both cities. It covers France, Germany, Holland, Switzerland, Italy, Spain, England, Japan, and China with Hong Kong.'), style: txt(16, c: pal.muted)),
        const SizedBox(height: 12),
        _end(tr('From'), from, true),
        _end(tr('To'), to, false),
        const SizedBox(height: 14),
        if (from != null && to != null) ...[
          BigButton(busy ? 'Looking for the way' : 'Show the way', busy || from!.file == to!.file ? null : _show, icon: Icons.train_rounded),
          const SizedBox(height: 10),
          BigButton('Turn around', () {
            final x = from;
            setState(() {
              from = to;
              to = x;
            });
          }, quiet: true, icon: Icons.swap_vert_rounded),
        ],
        if (busy) Padding(padding: const EdgeInsets.only(top: 16), child: LinearProgressIndicator(color: pal.accent, backgroundColor: pal.line)),
        const SizedBox(height: 18),
        Text(tr('Everything is in the app: it works without internet, and nobody learns where you go. Departure times and prices are not in it, because they change too often.'), style: txt(15, c: pal.muted)),
      ]);
}

/// The great cities first, then every station with this name.
class PickTown extends StatefulWidget {
  final String title, typed;
  const PickTown(this.title, {super.key, this.typed = ''});
  @override
  State<PickTown> createState() => _PickTownState();
}

class _PickTownState extends State<PickTown> {
  late final t = TextEditingController(text: widget.typed);
  static List<TrainTown>? _towns;
  List<TrainTown> towns = _towns ?? const [];
  MetroCity? rail;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final r = await Metros.rail();
    final l = _towns ?? [
          for (final e in await Metros.list())
            if (const {'FR', 'DE', 'NL', 'CH', 'IT', 'ES', 'GB', 'JP', 'CN', 'HK', 'BE', 'AT'}.contains(e.country))
              if (await townOf(e) case final t?) t
        ];
    _towns = l;
    if (mounted) setState(() {
      rail = r;
      towns = l;
    });
  }

  @override
  void dispose() {
    t.dispose();
    super.dispose();
  }

  Widget _row(TrainTown x) => InkWell(
      onTap: () => Navigator.of(context).pop(x),
      child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          padding: const EdgeInsets.symmetric(vertical: 7),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
          child: Row(children: [
            x.country.isEmpty ? SizedBox(width: 32, child: Icon(Icons.train_rounded, color: pal.muted)) : Flag(world.countryCode(x.country), width: 32),
            const SizedBox(width: 14),
            Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(x.name, style: txt(17, w: 700)),
              if (x.note.isNotEmpty) Text(x.note, style: txt(14, c: pal.muted)),
            ])),
          ])));

  @override
  Widget build(BuildContext context) {
    final q = plainStop(t.text.trim()), r = rail;
    final some = [for (final x in towns) if (q.isEmpty || plainStop(x.name).contains(q) || plainStop(world.country(x.country)).contains(q)) x];
    final stations = <(int, int)>[
      if (r != null && q.length > 1)
        for (final (i, s) in r.stops.indexed)
          if (s.fits(q)) (i, (plainStop(s.label).startsWith(q) || plainStop(s.english).startsWith(q) ? 1000 : 0) + r.linesAt[i].length)
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return Page2(widget.title, [
      SearchField(t, tr('City, country or station'), (_) => setState(() {}), focus: widget.typed.isEmpty),
      if (r == null) const Padding(padding: EdgeInsets.all(30), child: Center(child: CircularProgressIndicator())),
      if (some.isNotEmpty) ...[const Heading('Cities'), for (final x in some) _row(x)],
      if (stations.isNotEmpty) ...[
        const Heading('Stations'),
        for (final (i, _) in stations.take(30)) _row(TrainTown('r$i', r!.stops[i].full, '', r.stops[i].at)),
      ],
      if (r != null && some.isEmpty && stations.isEmpty) Padding(padding: const EdgeInsets.only(top: 18), child: Text(tr('Nothing in the app has this name.'), style: txt(16, c: pal.muted))),
    ]);
  }
}
