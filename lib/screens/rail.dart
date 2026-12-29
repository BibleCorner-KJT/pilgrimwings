// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';

import '../app.dart';
import '../geo.dart';
import '../i18n.dart';
import '../metro.dart';
import '../offline.dart';
import '../rail.dart';
import '../store.dart';
import '../widgets.dart';
import 'find.dart';
import 'metro.dart';
import 'people.dart';
import 'take_me.dart';
import 'timeline.dart';

/// A station that was chosen: its name and where it is.
typedef Station = ({String name, LatLon at});

/// Looks for a station of the built-in train maps, or for a town.
class PickStation extends StatefulWidget {
  final String title;
  const PickStation(this.title, {super.key});
  @override
  State<PickStation> createState() => _PickStationState();
}

class _PickStationState extends State<PickStation> {
  final c = TextEditingController();
  List<(MetroEntry, MetroCity)> cities = const [];

  @override
  void initState() {
    super.initState();
    () async {
      final l = [for (final e in await Metros.list()) (e, await Metros.city(e))];
      if (mounted) setState(() => cities = l);
    }();
  }

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  Widget _row(IconData i, String name, String note, Station s) => ListTile(
      contentPadding: EdgeInsets.zero,
      leading: Icon(i, color: pal.accent),
      title: Text(name, style: txt(17, w: 700)),
      subtitle: Text(note, style: txt(14, c: pal.muted)),
      onTap: () => Navigator.of(context).pop(s));

  @override
  Widget build(BuildContext context) {
    final typed = c.text.trim(), q = plainStop(typed);
    final towns = <(String, LatLon)>[], stops = <(int, String, String, LatLon)>[];
    if (q.length > 1) {
      final seen = <String>{};
      for (final p in offline.places) {
        if (plainStop(p.name).startsWith(q) && seen.add(p.name)) towns.add((p.name, unproject(p.pos)));
      }
      for (final a in offline.airports) {
        if (a.size > 1 && a.city.isNotEmpty && plainStop(a.city).startsWith(q) && seen.add(a.city)) towns.add((a.city, a.at));
      }
      for (final (e, m) in cities) {
        for (final (i, s) in m.stops.indexed) {
          if (!s.fits(q)) continue;
          final trains = m.linesAt[i].where((k) => m.lines[k].mode == 't').length, begins = plainStop(s.label).startsWith(q);
          stops.add(((begins ? 0 : 100) - trains * 3 - m.linesAt[i].length, s.label, tr(e.name), s.at));
        }
      }
      stops.sort((a, b) => a.$1.compareTo(b.$1));
    }
    return Page2(widget.title, [
      SearchField(c, tr('Station or town'), (_) => setState(() {})),
      if (q.length < 2)
        Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(tr('Type the station on your ticket. If it is not in the list, choose the town; you can write the name of the station afterwards.'), style: txt(16, c: pal.muted))),
      if (towns.isNotEmpty) const Heading('Towns'),
      for (final (n, p) in towns.take(8)) _row(Icons.location_city_rounded, n, tr('Town'), (name: n, at: p)),
      if (stops.isNotEmpty) const Heading('Stations'),
      for (final (_, n, city, p) in stops.take(30)) _row(Icons.train_rounded, n, city, (name: n, at: p)),
      if (q.length > 1 && towns.isEmpty && stops.isEmpty)
        Padding(padding: const EdgeInsets.only(top: 14), child: Text(tr('Nothing with that name. Try the nearest larger town.'), style: txt(16))),
    ]);
  }
}

/// Adds or changes a train.
class RailEdit extends StatefulWidget {
  final Rail? rail;

  /// A journey from city to city, to be put into the trips.
  final Rail? draft;
  const RailEdit({super.key, this.rail, this.draft});
  @override
  State<RailEdit> createState() => _RailEditState();
}

class _RailEditState extends State<RailEdit> {
  late final r = widget.rail, x0 = widget.rail ?? widget.draft;
  late final no = TextEditingController(text: x0?.no ?? ''), ref = TextEditingController(text: r?.ref ?? ''), seat = TextEditingController(text: r?.seat ?? '');
  late final from = TextEditingController(text: x0?.from ?? ''), to = TextEditingController(text: x0?.to ?? '');
  late LatLon? a = x0 == null ? null : LatLon(x0!.lat, x0!.lon), b = x0 == null ? null : LatLon(x0!.lat2, x0!.lon2);
  late DateTime day = DateTime.tryParse(r?.day ?? '') ?? DateTime.now().add(const Duration(days: 1));
  late String dep = r?.dep ?? '', arr = r?.arr ?? '', who = r?.who ?? '';

  @override
  void dispose() {
    for (final c in [no, ref, seat, from, to]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _station(bool start) async {
    final s = await Navigator.of(context).push(MaterialPageRoute<Station>(builder: (_) => PickStation(start ? tr('From the station') : tr('To the station'))));
    if (s == null) return;
    setState(() {
      (start ? from : to).text = s.name;
      start ? a = s.at : b = s.at;
    });
  }

  Future<void> _time(bool leaving) async {
    final m = RegExp(r'^(\d+):(\d+)$').firstMatch(leaving ? dep : arr);
    final t = await showTimePicker(
        context: context, initialTime: m == null ? const TimeOfDay(hour: 12, minute: 0) : TimeOfDay(hour: int.parse(m[1]!), minute: int.parse(m[2]!)));
    if (t == null) return;
    final s = '${'${t.hour}'.padLeft(2, '0')}:${'${t.minute}'.padLeft(2, '0')}';
    setState(() => leaving ? dep = s : arr = s);
  }

  Widget _row(IconData i, String label, String value, VoidCallback tap) => InkWell(
      onTap: tap,
      child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
          child: Row(children: [
            Icon(i, color: pal.accent),
            const SizedBox(width: 12),
            Expanded(child: Text(label, style: txt(16))),
            const SizedBox(width: 12),
            Flexible(child: Text(value.isEmpty ? tr('Choose') : value, textAlign: TextAlign.right, style: txt(16, w: 700, c: value.isEmpty ? pal.muted : pal.ink))),
          ])));

  Widget _field(TextEditingController c, String label, String hint, {bool caps = false}) => Padding(
      padding: const EdgeInsets.only(top: 10),
      child: TextField(
          controller: c,
          autocorrect: false,
          enableSuggestions: false,
          textCapitalization: caps ? TextCapitalization.characters : TextCapitalization.words,
          style: txt(17, w: 600),
          decoration: InputDecoration(labelText: label, labelStyle: txt(15, c: pal.muted), hintText: hint)));

  void _save() {
    if (a == null || b == null || from.text.trim().isEmpty || to.text.trim().isEmpty) return say(tr('Choose both stations'));
    if (dep.isEmpty) return say(tr('Choose the departure time on your ticket'));
    final x = Rail(no.text.trim(), '${day.year}-${'${day.month}'.padLeft(2, '0')}-${'${day.day}'.padLeft(2, '0')}', dep, arr, from.text.trim(), to.text.trim(),
        a!.lat, a!.lon, b!.lat, b!.lon, who: who, seat: seat.text.trim(), ref: ref.text.trim().toUpperCase(),
        // The way belongs to these two stations and to no others.
        way: x0 != null && a!.lat == x0!.lat && b!.lat == x0!.lat2 ? x0!.way : '');
    store.saveRail(x, instead: r?.key);
    Native.askNotify();
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Page2(r == null ? tr('Add a train') : tr('Train'), [
        Text(tr('It is put beside the flights of the same journey, with the time you have to change.'), style: txt(16, c: pal.muted)),
        _field(no, tr('Train number (optional)'), 'TGV 6201'),
        _row(Icons.calendar_today_rounded, tr('Day'), dayText(day), () async {
          final now = DateTime.now();
          final d = await showDatePicker(context: context, initialDate: day, firstDate: DateTime(1950), lastDate: now.add(const Duration(days: 400)));
          if (d != null) setState(() => day = d);
        }),
        _row(Icons.trip_origin_rounded, tr('From the station'), from.text, () => _station(true)),
        if (a != null) _field(from, tr('Station it leaves from, as on the ticket'), ''),
        _row(Icons.place_rounded, tr('To the station'), to.text, () => _station(false)),
        if (b != null) _field(to, tr('Station it goes to, as on the ticket'), ''),
        _row(Icons.schedule_rounded, tr('Leaves at'), dep, () => _time(true)),
        _row(Icons.schedule_rounded, tr('Arrives at'), arr, () => _time(false)),
        Heading(tr('Who is travelling?')),
        WhoPicker({who}, (v) => setState(() => who = v.difference({who}).firstOrNull ?? v.firstOrNull ?? '')),
        _field(seat, tr('Coach and seat (optional)'), '7, 42'),
        _field(ref, tr('Booking reference (optional)'), 'K7XQ2M', caps: true),
        const SizedBox(height: 14),
        Text(tr('Kept only on this device, encrypted. The app does not know delays of trains: look at the board in the station.'), style: txt(14, c: pal.muted)),
        const SizedBox(height: 16),
        BigButton('Save', _save),
        if (r case final x? when x.way.isNotEmpty) ...[
          const SizedBox(height: 10),
          BigButton('Show the way', () => showJourney(x), quiet: true, icon: Icons.route_rounded),
        ],
        if (r case final x?) ...[
          const SizedBox(height: 10),
          BigButton('Delete this train', () {
            removeRail(x);
            Navigator.of(context).pop();
          }, quiet: true, icon: Icons.delete_outline_rounded),
        ],
      ]);
}

/// The way of a journey that was saved, through both cities and by train. It
/// is worked out again, without internet.
Future<void> showJourney(Rail r) async {
  final w = r.way.split('|');
  if (w.length != 4) return;
  final a = LatLon(r.lat, r.lon), b = LatLon(r.lat2, r.lon2), m = await Metros.rail();
  // A single station is found by its place: its number changes with the data.
  String file(String f, LatLon p) {
    if (!RegExp(r'^r\d+$').hasMatch(f)) return f;
    var best = 0;
    for (var i = 1; i < m.stops.length; i++) {
      if (distanceKm(m.stops[i].at, p) < distanceKm(m.stops[best].at, p)) best = i;
    }
    return 'r$best';
  }

  final f = file(w[0], a), g = file(w[2], b), all = {for (final e in await Metros.list()) e.file};
  if ([f, g].any((x) => !all.contains(x) && !x.startsWith('r'))) return;
  final e = Metros.between(f, g, w[1], w[3], a, b);
  go(MetroScreen(e, ready: await Metros.city(e), fromTown: (f, w[1]), toTown: (g, w[3])));
}

void removeRail(Rail r) {
  final was = store.rails;
  store.change(() => store.rails = [for (final x in was) if (x.key != r.key) x]);
  sayUndo(tr('Deleted'), () => store.change(() => store.rails = was));
}

String railName(Rail r) => r.no.isEmpty ? tr('Train') : r.no;

/// A train in the list of trips.
class RailRow extends StatelessWidget {
  final Rail r;

  /// The journey it belongs to.
  final List<Trip> trips;
  const RailRow(this.r, this.trips, {super.key});

  @override
  Widget build(BuildContext context) {
    final rails = trips.isEmpty ? store.rails : railsOf(trips);
    final next = nextAfterRail(r, trips, rails), before = flightBefore(r, trips);
    final d = DateTime.parse(r.day);
    return InkWell(
        onTap: () => trips.isEmpty ? go(RailEdit(rail: r)) : go(TimelineScreen(trips.first.key)),
        child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              SizedBox(width: 32, child: Icon(Icons.train_rounded, color: pal.accent, size: 28)),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('{0} to {1}', [r.from, r.to]), style: txt(18, w: 700)),
                Text('${railName(r)}, ${shortDay(d)}, ${r.dep}${r.arr.isEmpty ? '' : ' – ${r.arr}'}', style: txt(15)),
                if (r.who.isNotEmpty) Text(r.who, style: txt(15, w: 600)),
                if (r.seat.isNotEmpty) Text(tr('Seat {0}', [r.seat]), style: txt(15, c: pal.muted)),
                if (r.ref.isNotEmpty) Text(tr('Booking reference {0}', [r.ref]), style: figure(15)),
                if (r.way.isNotEmpty)
                  Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: TextButton.icon(
                          style: TextButton.styleFrom(padding: EdgeInsets.zero, minimumSize: const Size(48, 40)),
                          onPressed: () => showJourney(r),
                          icon: Icon(Icons.route_rounded, color: pal.accent, size: 20),
                          label: Text(tr('Show the way'), style: txt(15, w: 700, c: pal.accent)))),
                if (before != null)
                  Text(before.$2.isNegative ? tr('Leaves before your flight has landed') : tr('{0} after your landing', [leftText(before.$2)]),
                      style: txt(15, w: 700, c: before.$2.inMinutes < 60 ? emergencyInk : pal.accent)),
                if (next?.flight case final t?)
                  Text(changeText(next!.time, t), style: txt(15, w: 700, c: next.time.inMinutes < leadMinutes(t) * .7 ? emergencyInk : pal.accent)),
                if (next?.rail case final x?)
                  Text(tr('{0} until {1} leaves', [leftText(next!.time), railName(x)]), style: txt(15, w: 700, c: next.time.inMinutes < 10 ? emergencyInk : pal.accent)),
              ])),
              IconButton(tooltip: tr('Change'), onPressed: () => go(RailEdit(rail: r)), icon: Icon(Icons.edit_outlined, color: pal.muted)),
            ])));
  }
}

/// How the arrival of a train fits the flight after it.
String changeText(Duration d, Trip t) => d.isNegative
    ? tr('Arrives after your flight has left')
    : d.inMinutes < leadMinutes(t) * .7
        ? tr('{0} until the flight leaves: that is short', [leftText(d)])
        : tr('{0} until the flight leaves', [leftText(d)]);

/// The way in the city between a station and an airport of the same journey.
class RailToPort extends StatelessWidget {
  final LatLon station;
  final Airport port;
  final bool toPort;
  const RailToPort(this.station, this.port, {super.key, required this.toPort});

  @override
  Widget build(BuildContext context) => FutureBuilder(
      future: Metros.forAirport(port.iata),
      builder: (_, s) => s.data == null || distanceKm(station, s.data!.at) > 60 || distanceKm(station, port.at) < 2.7
          ? const SizedBox.shrink()
          : BigButton(toPort ? tr('Way from the station to {0}', [port.code]) : tr('Way from {0} to the station', [port.code]),
              () => go(MetroScreen(s.data!, from: toPort ? station : port.at, to: toPort ? port.at : station)),
              quiet: true, icon: Icons.directions_subway_rounded));
}

/// From the plane to the door: the way from an airport to where somebody
/// stays. The place is asked once and kept on this device.
class DoorButton extends StatelessWidget {
  final Airport a;

  /// Loud right after the landing, quiet before.
  final bool now;
  const DoorButton(this.a, {super.key, this.now = false});

  static CitySpot? of(Airport a) {
    final d = store.doors[a.icao];
    return d is Map && d['n'] is String && d['a'] is List && (d['a'] as List).length == 2 && (d['a'] as List).every((x) => x is num)
        ? CitySpot(d['n'] as String, LatLon((d['a'][0] as num).toDouble(), (d['a'][1] as num).toDouble()), kind: 'a')
        : null;
  }

  Future<void> _choose(BuildContext context, MetroEntry e, bool open) async {
    final c = await Metros.city(e);
    if (!context.mounted) return;
    final r = await Navigator.of(context).push(MaterialPageRoute<Object>(builder: (_) => PickMetro(c, tr('Where do you stay?'), entry: e)));
    final s = r is CitySpot ? r : r is int ? CitySpot(c.stops[r].full, c.stops[r].at, kind: 'a') : null;
    if (s == null) return;
    store.change(() => store.doors = {...store.doors, a.icao: {'n': s.full, 'a': [s.at.lat, s.at.lon]}});
    if (open) go(MetroScreen(e, from: a.at, goal: s));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
      future: Metros.forAirport(a.iata),
      builder: (_, s) {
        final e = s.data, d = of(a);
        if (e == null) return const SizedBox.shrink();
        return Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              BigButton(d == null ? tr('From {0} to your door', [a.code]) : tr('From {0} to {1}', [a.code, d.name]),
                  () => d == null ? _choose(context, e, true) : go(MetroScreen(e, from: a.at, goal: d)),
                  quiet: !now, icon: Icons.home_rounded),
              if (d == null)
                Padding(
                    padding: const EdgeInsets.only(top: 5),
                    child: Text(tr('Your hotel or the address of a friend. It is asked once and stays on this device.'), style: txt(14, c: pal.muted)))
              else
                Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(onPressed: () => _choose(context, e, false), child: Text(tr('Choose another place'), style: txt(15, w: 700, c: pal.accent)))),
            ]));
      });
}
