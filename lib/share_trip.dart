// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:io';

import 'app.dart';
import 'i18n.dart';
import 'store.dart';

/// Trips as a short code that another Safe Travels can read. It carries the
/// flights only; seats and the booking reference go along when the person
/// says so, and names, passports and gates never do.
const _mark = 'SAFETRAVELS1.';

String tripCode(Iterable<Trip> l, {bool details = false}) {
  final j = [
    for (final t in l)
      [t.callsign, t.day, t.dep, t.arr, t.from, t.to, if (details) ...[t.seat, t.ref]]
  ];
  return '$_mark${base64Url.encode(ZLibCodec(raw: true, level: 9).encode(utf8.encode(jsonEncode(j)))).replaceAll('=', '')}';
}

/// The trips in a message that holds such a code; nothing when it has none or
/// it was damaged on the way.
List<Trip> readTripCode(String text) {
  final m = RegExp(r'SAFETRAVELS1\.([A-Za-z0-9_\-]{8,6000})').firstMatch(text);
  if (m == null) return const [];
  try {
    final s = m[1]!;
    final raw = base64Url.decode(s.padRight((s.length + 3) ~/ 4 * 4, '='));
    // Read bit by bit, so that a trick file cannot grow without end.
    final out = <int>[];
    final sink = ZLibDecoder(raw: true).startChunkedConversion(_Limited(out));
    sink..add(raw)..close();
    final j = jsonDecode(utf8.decode(out));
    final l = <Trip>[];
    for (final e in (j as List).take(60)) {
      if (e is! List || e.length < 6 || e.any((x) => x is! String || x.length > 40)) continue;
      final from = offline.airport(e[4]), to = offline.airport(e[5]);
      final day = '${e[1]}', dep = '${e[2]}', arr = '${e[3]}';
      final time = RegExp(r'^(\d\d:\d\d)?$');
      if (from == null || to == null || !RegExp(r'^\d{4}-\d\d-\d\d$').hasMatch(day) ||
          DateTime.tryParse(day) == null || !time.hasMatch(dep) || !time.hasMatch(arr) ||
          !RegExp(r'^[A-Z0-9]{0,8}$').hasMatch(e[0])) {
        continue;
      }
      l.add(Trip(e[0], day, dep, arr, from.icao, to.icao,
          seat: e.length > 6 ? e[6] : '', ref: e.length > 7 ? e[7] : ''));
    }
    return l;
  } catch (_) {
    return const [];
  }
}

class _Limited implements Sink<List<int>> {
  final List<int> out;
  _Limited(this.out);
  @override
  void add(List<int> d) {
    if (out.length + d.length > 200000) throw const FormatException('too long');
    out.addAll(d);
  }

  @override
  void close() {}
}

/// The message itself: words for everybody, and the code for the app.
String tripMessage(List<Trip> l, {bool details = false}) => [
      for (final t in l)
        [
          offline.flightLabel(t.callsign),
          tr('{0} to {1}', [offline.airport(t.from)?.place ?? t.from, offline.airport(t.to)?.place ?? t.to]),
          [dayText(DateTime.parse(t.day)), if (t.dep.isNotEmpty) t.dep, if (t.arr.isNotEmpty) '– ${t.arr}'].join(' '),
          if (details && t.seat.isNotEmpty) tr('Seat {0}', [t.seat]),
          if (details && t.ref.isNotEmpty) tr('Booking reference {0}', [t.ref]),
        ].where((s) => s.isNotEmpty).join(', '),
      '',
      tr('With Safe Travels: copy this whole message, then open Trips, Add, From a message.'),
      tripCode(l, details: details),
    ].join('\n');
