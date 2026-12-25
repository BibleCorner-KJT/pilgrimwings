// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import '../app.dart';
import '../i18n.dart';
import '../names.dart';
import '../offline.dart';
import '../people.dart';
import '../store.dart';
import '../ticket.dart';
import '../widgets.dart';
import 'people.dart';
import 'trips.dart';

/// Nobody needs the departure time of an old flight.
bool longAgo(Trip t) => DateTime.parse(t.day).isBefore(DateTime.now().subtract(const Duration(days: 4)));

/// Fills in coming flights from a boarding pass or a ticket.
class TicketScreen extends StatefulWidget {
  /// A file that another app shared.
  final Uint8List? file;

  /// Opened to paste a message.
  final bool paste;
  const TicketScreen({super.key, this.file, this.paste = false});
  @override
  State<TicketScreen> createState() => _TicketScreenState();
}

class _TicketScreenState extends State<TicketScreen> {
  List<Trip> found = [];
  bool busy = false;
  String note = '';
  Set<String> people = {''};

  /// The names on the ticket, and under which name each is known here; null
  /// until the person has said who it is.
  Map<String, String?> named = {};

  static String? _known(String full) {
    for (final p in store.people) {
      if (fits(full, p.name, p.tickets) == 3) return p.kind == 'me' ? '' : p.name;
    }
    return null;
  }

  /// Those who are known fly; without any name it is the person.
  void _who() {
    final l = {for (final v in named.values) if (v != null) v};
    people = l.isEmpty ? {''} : l;
  }

  void _add(String full, String kind) {
    final n = shortName(full, [for (final p in store.people) p.name]);
    store.change(() => store.people.add(Traveller(n, kind, tickets: [full])));
    _set(full, n);
  }

  /// Somebody who is here already, perhaps under a name of their own.
  void _is(String full, String who) {
    store.change(() {
      final at = store.people.indexWhere((p) => who.isEmpty ? p.kind == 'me' : p.kind != 'me' && p.name == who);
      if (at < 0) {
        if (who.isEmpty) store.people.insert(0, Traveller(shortName(full, const []), 'me', tickets: [full]));
      } else {
        final p = store.people[at];
        store.people[at] = p.onTicket(full, name: p.name.isEmpty ? shortName(full, const []) : null);
      }
    });
    _set(full, who);
  }

  /// "Change" takes the ticket's name away from whoever had it.
  void _undo(String full) {
    store.change(() => store.people = [
          for (final p in store.people)
            p.tickets.contains(full)
                ? Traveller(p.name, p.kind, number: p.number, until: p.until, tickets: [for (final t in p.tickets) if (t != full) t])
                : p
        ]);
    _set(full, null);
  }

  void _set(String full, String? who) => setState(() {
        named[full] = who;
        _who();
      });

  @override
  void initState() {
    super.initState();
    if (widget.file != null) WidgetsBinding.instance.addPostFrameCallback((_) => _read(widget.file!));
    if (widget.paste) WidgetsBinding.instance.addPostFrameCallback((_) => _paste());
  }

  Future<void> _read(Uint8List b) async {
    setState(() {
      busy = true;
      note = '';
      found = [];
    });
    var l = <Trip>[];
    var n = '';
    try {
      final (trips, names) = await readTicket(b);
      l = trips;
      named = {for (final x in names) x: _known(x)};
      _who();
      if (l.isEmpty) {
        n = tr('No flight found in it. Try another page or the boarding pass, or type the flight in.');
      }
    } catch (_) {
      n = tr('This file could not be read. A PDF with a password has to be opened and saved without one first.');
    }
    if (mounted) setState(() { busy = false; found = l; note = n; });
  }

  Future<void> _file() async {
    waitForReturn();
    final f = await openFile();
    if (f != null) await _read(await f.readAsBytes());
  }

  Future<void> _photo() async {
    waitForReturn();
    try {
      final b = await Native.photo();
      if (b != null && b.isNotEmpty) await _read(b);
    } catch (_) {
      say(tr('No camera app was found'));
    }
  }

  Future<void> _paste() async {
    final s = await askText(context, tr('Paste the text'), ok: tr('Read'),
        body: tr('A trip that somebody sent you, or the whole text of a booking email.'));
    if (s != null && s.trim().isNotEmpty) await _read(Uint8List.fromList(utf8.encode(s)));
  }

  Future<void> _open(int i) async {
    final t = await Navigator.of(context).push(MaterialPageRoute<Trip>(builder: (_) => TripEdit(draft: found[i], past: longAgo(found[i]))));
    if (t != null && mounted) setState(() => found.removeAt(i));
    if (found.isEmpty && t != null && mounted) Navigator.of(context).pop();
  }

  String _place(String icao) => offline.airport(icao)?.place ?? icao;

  /// Where planes are changed, when all flights are one way to one place.
  List<String> get _changes {
    final out = <String>[];
    for (var i = 1; i < found.length; i++) {
      final a = found[i - 1], b = found[i];
      final days = DateTime.parse(b.day).difference(DateTime.parse(a.day)).inDays;
      if (a.to != b.from || b.to == found.first.from || days < 0 || days > 1) return const [];
      out.add(b.from);
    }
    return out;
  }

  /// Old tickets do not always say the year.
  void _year(int by) => setState(() => found = [
        for (final t in found)
          if (DateTime.parse(t.day) case final d) t.copy(day: dayKey(DateTime(d.year + by, d.month, d.day)))
      ]);

  Future<void> _all() async {
    final n = await saveChecked(context, [
      for (final t in found)
        // A seat belongs to one person only.
        for (final (i, n) in people.indexed) t.copy(who: n, seat: i == 0 ? t.seat : ''),
    ]);
    if (n == null || !mounted) return;
    if (!found.every(longAgo)) Native.askNotify();
    say(n > 0
        ? tr('Already there, so not added twice')
        : found.length == 1 ? tr('Flight saved') : tr('{0} flights saved', [found.length]));
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final ready = found.isNotEmpty && found.every((t) => t.dep.isNotEmpty || longAgo(t));
    return Page2('Read my ticket', [
      Text(tr('Boarding pass, ticket or booking email. The app finds the flight, and you check it.'),
          style: txt(17)),
      const SizedBox(height: 16),
      if (busy)
        Padding(
            padding: const EdgeInsets.symmetric(vertical: 26),
            child: Row(children: [
              SizedBox.square(dimension: 26, child: CircularProgressIndicator(color: pal.accent, strokeWidth: 3)),
              const SizedBox(width: 16),
              Expanded(child: Text(tr('Reading'), style: txt(18, w: 700))),
            ]))
      else ...[
        if (_changes case final c when c.isNotEmpty)
          Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(tr('{0} to {1}', [_place(found.first.from), _place(found.last.to)]), style: txt(21, w: 700)),
                Text(tr('Change in {0}', [c.map(_place).join(', ')]), style: txt(16, c: pal.muted)),
              ])),
        for (final (i, t) in found.indexed)
          Container(
              margin: const EdgeInsets.only(bottom: 10),
              child: Material(
                  color: pal.raised,
                  borderRadius: BorderRadius.circular(18),
                  child: InkWell(
                      borderRadius: BorderRadius.circular(18),
                      onTap: () => _open(i),
                      child: Padding(
                          padding: const EdgeInsets.all(16),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Row(children: [
                              Expanded(child: Text(offline.flightLabel(t.callsign), style: figure(22))),
                              Text(tr('Change'), style: txt(15, w: 700, c: pal.accent)),
                            ]),
                            const SizedBox(height: 4),
                            Text(tr('{0} to {1}', [offline.airport(t.from)?.place ?? t.from, offline.airport(t.to)?.place ?? t.to]),
                                style: txt(17, w: 700)),
                            Text(
                                [
                                  tripWhen(t),
                                  if (t.arr.isNotEmpty) tr('arrives {0}', [t.arr]),
                                  if (t.seat.isNotEmpty) tr('seat {0}', [t.seat])
                                ].join(', '),
                                style: txt(16)),
                            if (t.ref.isNotEmpty)
                              Text(tr('Booking reference {0}', [t.ref]), style: figure(15)),
                            if (t.dep.isEmpty && !longAgo(t))
                              Text(tr('Tap to add the departure time'), style: txt(16, w: 700, c: pal.accent)),
                          ]))))),
        if (found.isNotEmpty) ...[
          Row(children: [
            Expanded(child: Text(tr('Year: {0}', [found.first.day.substring(0, 4)]), style: txt(18, w: 700))),
            SquareButton(Icons.remove_rounded, tr('One year earlier'), () => _year(-1)),
            const SizedBox(width: 10),
            SquareButton(Icons.add_rounded, tr('One year later'), () => _year(1)),
          ]),
          const SizedBox(height: 14),
        ],
        if (ready) ...[
          if (named.isNotEmpty) Heading(tr('Names on the ticket')),
          for (final e in named.entries)
            e.value == null
                ? _Newcomer(e.key, {for (final v in named.values) if (v != null) v}, (w) => _is(e.key, w), (k) => _add(e.key, k),
                    () => setState(() => named.remove(e.key)))
                : _Same(e.key, nameOf(e.value!), () => _undo(e.key)),
          Heading(tr('Who is travelling?')),
          WhoPicker(people, (v) => setState(() => people = v)),
          const SizedBox(height: 14),
          Text(tr('Compare it with your ticket before you save.'), style: txt(15, c: pal.muted)),
          const SizedBox(height: 10),
          BigButton(found.length == 1 ? tr('Save this flight') : tr('Save all {0} flights', [found.length]), _all,
              icon: Icons.check_rounded),
          const SizedBox(height: 22),
        ],
        if (note.isNotEmpty) ...[
          Text(note, style: txt(17, w: 700, c: pal.accent)),
          const SizedBox(height: 16),
        ],
        BigButton('Choose a PDF or picture', _file, quiet: ready, icon: Icons.upload_file_rounded),
        if (Platform.isAndroid) ...[
          const SizedBox(height: 10),
          BigButton('Take a photo', _photo, quiet: true, icon: Icons.photo_camera_outlined),
        ],
        const SizedBox(height: 10),
        BigButton('Paste a message or email', _paste, quiet: true, icon: Icons.content_paste_rounded),
        const SizedBox(height: 10),
        BigButton('Type it in myself', () => go(const TripEdit()), quiet: true, icon: Icons.edit_outlined),
      ],
      const SizedBox(height: 18),
      if (Platform.isAndroid)
        Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(tr('You can also open the ticket in your email or files, tap Share, and choose Safe Travels.'),
                style: txt(14, c: pal.muted))),
      Text(
          tr('Read on this device and never sent, printed words in photos too. Only the flight, day, times, seat and booking reference are kept, not the file. A name is kept only when you add that person. A barcode does not hold the departure time, so you may have to add it.'),
          style: txt(14, c: pal.muted)),
    ]);
  }
}

/// A name on the ticket and who that is in the app.
class _Same extends StatelessWidget {
  final String full, who;
  final VoidCallback change;
  const _Same(this.full, this.who, this.change);

  @override
  Widget build(BuildContext context) => InkWell(
      onTap: change,
      child: Container(
          constraints: const BoxConstraints(minHeight: 54),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
          child: Row(children: [
            Icon(Icons.check_circle_rounded, color: pal.accent, size: 22),
            const SizedBox(width: 12),
            Expanded(
                child: Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(who, style: txt(17, w: 700)),
              if (plain(who) != plain(full)) Text(tr('On the ticket: {0}', [full]), style: txt(14, c: pal.muted)),
            ])),
            const SizedBox(width: 10),
            Text(tr('Change'), style: txt(15, w: 700, c: pal.accent)),
          ])));
}

/// A name on the ticket that nobody in the app has: somebody who is here
/// under another name, or a new traveller.
class _Newcomer extends StatelessWidget {
  final String name;
  final Set<String> gone;
  final ValueChanged<String> same, add;
  final VoidCallback no;
  const _Newcomer(this.name, this.gone, this.same, this.add, this.no);

  @override
  Widget build(BuildContext context) {
    final me = personOf('');
    final here = [
      if (!gone.contains('')) ('', me?.name ?? '', fits(name, me?.name ?? '')),
      for (final p in store.people)
        if (p.kind != 'me' && !gone.contains(p.name)) (p.name, p.name, fits(name, p.name)),
    ];
    // The likely ones first; otherwise the order the person knows.
    final sorted = [for (var f = 3; f >= 0; f--) ...here.where((h) => h.$3 == f)];
    return Container(
        margin: const EdgeInsets.symmetric(vertical: 6),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: pal.raised, borderRadius: BorderRadius.circular(18)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.person_search_rounded, color: pal.accent, size: 24),
            const SizedBox(width: 12),
            Expanded(child: Text(name, style: txt(18, w: 700))),
            IconButton(tooltip: tr('Not now'), onPressed: no, icon: Icon(Icons.close_rounded, color: pal.muted)),
          ]),
          if (sorted.isNotEmpty) ...[
            Text(tr('Already in the app, maybe under another name'), style: txt(15, c: pal.muted)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (who, n, f) in sorted)
                Chip2(who.isEmpty ? (n.isEmpty ? tr('Me') : '$n (${tr('Me')})') : f > 0 ? '$n?' : n, f > 0, () => same(who)),
            ]),
            const SizedBox(height: 14),
          ],
          Text(tr('Or add as a new traveller'), style: txt(15, c: pal.muted)),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final k in Traveller.kinds) Chip2('+  ${kindName(k)}', false, () => add(k)),
          ]),
        ]));
  }
}
