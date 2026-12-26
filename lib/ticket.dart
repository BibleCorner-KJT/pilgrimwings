// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:zxing_lib/common.dart';
import 'package:zxing_lib/zxing.dart';

import 'app.dart';
import 'offline.dart';
import 'share_trip.dart';
import 'store.dart';
import 'names.dart';

/// Reading tickets and boarding passes. Everything happens on the device, and
/// only the flight and its booking reference are kept: never the name or the file.

String _two(int n) => '$n'.padLeft(2, '0');
String dayKey(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

/// Day [n] of the year, in the year that puts it closest to now. Tickets are
/// mostly for days to come, so the past counts three times as far away.
DateTime? passDay(int n, DateTime now) {
  if (n < 1 || n > 366) return null;
  DateTime? best;
  double far(DateTime d) {
    final x = d.difference(now).inHours / 24;
    return x < -2 ? -x * 3 : x.abs();
  }

  for (final y in [now.year - 1, now.year, now.year + 1]) {
    final d = DateTime(y, 1, n);
    if (d.year == y && (best == null || far(d) < far(best))) best = d;
  }
  return best;
}

/// The day a boarding pass was made: the last digit of the year and the day.
/// Not every airline prints it.
DateTime? _issued(String s, DateTime now) {
  if (s.length < 71 || s[60] != '>') return null;
  final m = RegExp(r'^(\d)(\d{3})$').firstMatch(s.substring(67, 71));
  if (m == null) return null;
  for (var y = now.year; y > now.year - 10; y--) {
    final d = DateTime(y, 1, int.parse(m[2]!));
    if (y % 10 == int.parse(m[1]!) && d.year == y && d.difference(now).inHours < 36) return d;
  }
  return null;
}

DateTime? _dayAfter(int n, DateTime from) {
  if (n < 1 || n > 366) return null;
  for (var y = from.year; y < from.year + 3; y++) {
    final d = DateTime(y, 1, n);
    if (d.year == y && d.difference(from).inDays >= -1) return d;
  }
  return null;
}

/// The callsign that belongs to "ME 202", preferring one known to fly there.
String _callsign(String number, String from, String to) {
  final l = offline.callsignsFor(number);
  for (final c in l) {
    final s = offline.routes.find(c);
    if (s.contains(from) && s.contains(to)) return c;
  }
  for (final c in l) {
    if (offline.routes.find(c).isNotEmpty) return c;
  }
  return l.isEmpty ? '' : l.first;
}

/// The text inside a boarding pass barcode, by the airlines' worldwide
/// standard: every detail stands at a fixed place.
///
/// It has the day but mostly no year. A pass is made shortly before the
/// flight, so only a day that is not close by goes into [vague].
List<Trip> readPass(String s, DateTime now, {Vague? vague}) {
  if (!RegExp(r'^[MS][1-4]').hasMatch(s) || s.length < 58) return const [];
  final out = <Trip>[];
  var p = 23;
  final issued = _issued(s, now);
  for (var leg = 0; leg < int.parse(s[1]); leg++) {
    if (s.length < p + 35) break;
    String at(int a, int b) => s.substring(p + a, p + b).trim();
    final from = offline.airport(at(7, 10)), to = offline.airport(at(10, 13));
    final n = RegExp(r'^0*(\d+)').firstMatch(at(16, 21));
    final n0 = int.tryParse(at(21, 24)) ?? 0;
    final d = issued == null ? passDay(n0, now) : _dayAfter(n0, issued);
    if (d != null && issued == null) {
      final far = d.difference(now).inHours / 24;
      if (far < -3 || far > 14) {
        vague?[dayKey(d)] = [for (var y = now.year + 1; y > now.year - 7; y--) if (DateTime(y, 1, n0) case final x when x.year == y && x.difference(now).inDays < 340) y];
      }
    }
    final code = at(0, 7);
    final seat = at(25, 29).replaceFirst(RegExp('^0+'), '');
    if (from != null && to != null && n != null && d != null) {
      out.add(Trip(_callsign('${at(13, 16)}${n[1]}', from.icao, to.icao), dayKey(d), '', '',
          from.icao, to.icao,
          seat: RegExp(r'^\d+[A-Z]$').hasMatch(seat) ? seat : '',
          ref: RegExp(r'^[A-Z0-9]{5,7}$').hasMatch(code) ? code : ''));
    }
    final more = s.length >= p + 37 ? int.tryParse(s.substring(p + 35, p + 37), radix: 16) ?? 0 : 0;
    p += 37 + more;
  }
  return out;
}

const _notPorts = {
  'THE', 'AND', 'FOR', 'DAY', 'MAY', 'SUN', 'MON', 'TUE', 'WED', 'THU', 'FRI', 'SAT', 'JAN', 'FEB',
  'MAR', 'APR', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC', 'VIA', 'PDF', 'EUR', 'USD', 'GBP',
  'CAD', 'AUD', 'CHF', 'TAX', 'ALL', 'ANY', 'ARE', 'NOT', 'YOU', 'OUT', 'NEW', 'ONE', 'TWO', 'MRS',
  'ADT', 'CHD', 'INF', 'BAG', 'PNR', 'SEQ', 'GMT', 'UTC', 'VOL', 'REF', 'PER', 'PCS', 'AIR',
};
const _months = [
  ['JAN', 'ENE', 'GEN'], ['FEB', 'FEV', 'FÉV'], ['MAR', 'MÄR', 'MRZ'], ['APR', 'AVR', 'ABR'],
  ['MAY', 'MAI', 'MAG'], ['JUIN', 'JUN', 'GIU'], ['JUIL', 'JUL', 'LUG'], ['AUG', 'AOU', 'AOÛ', 'AGO'],
  ['SEP', 'SET'], ['OCT', 'OKT', 'OUT', 'OTT'], ['NOV'], ['DEC', 'DÉC', 'DIC', 'DEZ'],
];
final _monthText = [for (final m in _months) ...m].join('|');

/// Days whose year the ticket does not tell, with the years it can be.
typedef Vague = Map<String, List<int>>;

List<(int, DateTime)> _dates(String t, DateTime now, Vague? vague) {
  final out = <(int, DateTime)>[];
  // Old trips can be read too, so a date without a year waits until all the
  // others are known: place, day, month and weekday if it is printed.
  final open = <(int, int, int, int?)>[];
  void add(int at, int d, int m, String? y) {
    if (d < 1 || d > 31 || m < 1 || m > 12) return;
    // Somebody's birthday is not a day of travel.
    if (RegExp(r'(BIRTH|\bDOB|NACIMIENTO|NAISSANCE|NASCITA|GEBURT)[^0-9]{0,24}$').hasMatch(t.substring(math.max(0, at - 40), at))) return;
    if (y == null || y.isEmpty) {
      open.add((at, d, m, _weekdayBefore(t, at)));
      return;
    }
    final x = DateTime(int.parse(y) + (y.length == 2 ? 2000 : 0), m, d);
    final far = x.difference(now).inDays;
    if (x.day == d && far > -40 * 366 && far < 400) out.add((at, x));
  }

  int month(String s) => _months.indexWhere((l) => l.contains(s)) + 1;
  for (final m in RegExp('(?<![0-9])([0-3]?[0-9])[ .\\-/]{0,2}($_monthText)[A-ZÉÛÄ]*\\.?[ ,\\-/]{0,2}(20[0-9]{2}|[0-9]{2}(?![0-9:HA-Z]))?').allMatches(t)) {
    add(m.start, int.parse(m[1]!), month(m[2]!), m[3]);
  }
  for (final m in RegExp('(?<![A-Z])($_monthText)[A-ZÉÛÄ]*\\.? ([0-3]?[0-9])(?:ST|ND|RD|TH)?(?![0-9:])(?:,? +(20[0-9]{2}))?').allMatches(t)) {
    // "28 DEC 2026" is already read above; this is "DEC 28, 2026".
    if (out.any((e) => (e.$1 - m.start).abs() < 5)) continue;
    add(m.start, int.parse(m[2]!), month(m[1]!), m[3]);
  }
  for (final m in RegExp(r'(20\d{2})-(\d{2})-(\d{2})').allMatches(t)) {
    add(m.start, int.parse(m[3]!), int.parse(m[2]!), m[1]);
  }
  for (final m in RegExp(r'(?<![\d/.])(\d{1,2})[/.](\d{1,2})[/.](20\d{2}|\d{2})(?!\d)').allMatches(t)) {
    final a = int.parse(m[1]!), b = int.parse(m[2]!);
    b > 12 ? add(m.start, b, a, m[3]) : add(m.start, a, b, m[3]);
  }
  // The day of printing says nothing about the year of the trip.
  final sure = [for (final e in out) if (e.$2.difference(now).inHours.abs() > 48) e.$2];
  for (final (at, d, m, w) in open) {
    final x = _bestYear(d, m, w, sure, now);
    if (x == null) continue;
    out.add((at, x));
    if (vague == null || sure.isNotEmpty) continue;
    final l = _years(d, m, w, now);
    // With its weekday, a day in the coming months is clear enough.
    final far = x.difference(now).inDays;
    if (l.length > 1 && !(w == x.weekday && far >= -2 && far < 300)) vague[dayKey(x)] = [for (final y in l.take(8)) y.year];
  }
  out.sort((a, b) => a.$1.compareTo(b.$1));
  // "6-OCT-2012- 7-OCT-2012" beside a night flight: it leaves on the first day.
  for (var i = out.length - 1; i > 0; i--) {
    final (p, a) = out[i - 1];
    final (q, b) = out[i];
    final days = DateTime.utc(b.year, b.month, b.day).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
    if (days >= 0 && days <= 2 && q - p < 26 && _span.hasMatch(t.substring(p, q))) out[i] = (q, a);
  }
  return out;
}

/// What stands between two days that belong together: a date and one dash.
final _span = RegExp(r'[0-9A-ZÉÛÄ] ?[-–—] ?$');

/// The days a date without a year can be, the latest first.
List<DateTime> _years(int d, int m, int? weekday, DateTime now) {
  List<DateTime> years(bool all) => [
        for (var y = now.year + 1; y > now.year - 30; y--)
          if (DateTime(y, m, d) case final x when x.day == d && x.difference(now).inDays < 400 && (all || x.weekday == weekday)) x
      ];
  final l = years(weekday == null);
  return l.isEmpty ? years(true) : l;
}

/// "Thu, Dec 28" was a Thursday only in some years, and a ticket often names
/// the year at another place, such as at the top or beside the payment.
DateTime? _bestYear(int d, int m, int? weekday, List<DateTime> sure, DateTime now) {
  final l = _years(d, m, weekday, now);
  double cost(DateTime x) {
    if (sure.isEmpty) {
      final days = x.difference(now).inDays;
      return days < -40 ? 400.0 - days : (days + 30).abs().toDouble();
    }
    return sure.map((s) {
      final days = x.difference(s).inDays;
      // Paid first, flown later.
      return days < -2 ? -days * 1.5 : days.abs().toDouble();
    }).reduce(math.min);
  }

  DateTime? best;
  for (final x in l) {
    if (best == null || cost(x) < cost(best)) best = x;
  }
  return best;
}

const _weekdays = [
  ['MON', 'LUN', 'MO'], ['TUE', 'MAR', 'DI'], ['WED', 'MIE', 'MIÉ', 'MER', 'MI'], ['THU', 'JUE', 'JEU', 'GIO', 'DO'],
  ['FRI', 'VIE', 'VEN', 'FR'], ['SAT', 'SAB', 'SÁB', 'SAM', 'SA'], ['SUN', 'DOM', 'DIM', 'SO'],
];

int? _weekdayBefore(String t, int at) {
  final w = RegExp(r'(?<![A-ZÀ-Ý])([A-ZÀ-Ý]{2,10})[.,]{0,2} ?(?:DEN |THE )?$').firstMatch(t.substring(math.max(0, at - 18), at))?[1];
  if (w == null) return null;
  for (final (i, l) in _weekdays.indexed) {
    // Two letters count only when they stand alone: "MO" but not "MOVED".
    if (l.any((s) => s.length == 2 ? w == s : w == s || w.startsWith(s) && RegExp(r'(DAY|DI|ES|TAG|DOMINGO|DOMENICA|DIMANCHE|SÁBADO|SABADO|SABATO|MITTWOCH|TUES|THURS|THUR|Ì)$').hasMatch(w))) return i + 1;
  }
  return const {'MITTWOCH': 3, 'MONTAG': 1, 'DIENSTAG': 2, 'DONNERSTAG': 4, 'FREITAG': 5, 'SAMSTAG': 6, 'SONNTAG': 7}[w];
}

List<(int, String)> _times(String t) => [
      for (final m in RegExp(r'(?<![\d:.])([01]?\d|2[0-3])[:H]([0-5]\d)(?!\d)(?: ?([AP])\.?M)?').allMatches(t))
        // The time to be at the gate is not the time of departure.
        if (!RegExp(r'(BOARD|GATE CLOS|CHECK.?IN|EMBARQU|EINSTEIG|DROP)[^0-9]{0,22}$')
            .hasMatch(t.substring(math.max(0, m.start - 34), m.start)))
          (m.start, () {
            var h = int.parse(m[1]!);
            if (m[3] == 'P' && h < 12) h += 12;
            if (m[3] == 'A' && h == 12) h = 0;
            return '${_two(h)}:${m[2]}';
          }())
    ];

/// Capital letters without ever changing the length: some letters, such as the
/// German sharp s or joined letters in a PDF, would become two.
String _upper(String s) => [
      for (final c in s.split('')) c.toUpperCase().length == 1 ? c.toUpperCase() : c
    ].join();

Map<String, String>? _names;

/// Booking sites write "Air Canada 249" where the airline writes "AC 249".
String _shortNames(String text) {
  final names = _names ??= {
    for (final a in offline.airlines.values)
      if (a.iata.length == 2 && a.name.length > 3 && !_notNames.contains(plain(a.name))) plain(a.name): a.iata
  };
  return text.replaceAllMapped(
      RegExp(r"((?:[A-ZÀ-Ý][\w'’&.\-À-ÿ]* ){1,5})(?:(?:Flight|Vuelo|Vol|Volo|Flug|No\.?|Nr\.?|#) ?){0,2}#?([1-9]\d{0,3})(?![\d:/%]|[.,]\d)",
          unicode: true), (m) {
    final w = m[1]!.trim().split(' ');
    for (var i = 0; i < w.length; i++) {
      final code = names[plain(w.skip(i).join(' '))];
      if (code != null) return '${w.take(i).join(' ')} $code ${m[2]} ';
    }
    return m[0]!;
  });
}

/// Airlines that are called like words found on any ticket.
const _notNames = {'flight', 'economy', 'business', 'terminal', 'gate', 'seat', 'total', 'group', 'zone', 'basic', 'premium', 'first', 'classic'};

final _refText = RegExp(
    r'(?:CONFIRMATION(?: (?:NUMBER|CODE|NO\.?))?|BOOKING (?:REFERENCE|CODE|REF\.?)|RESERVATION (?:CODE|NUMBER)|RECORD LOCATOR|AIRLINE REFERENCE|PNR|LOCALIZADOR|CÓDIGO DE RESERVA|RÉFÉRENCE(?: DE)?(?: LA)? (?:RÉSERVATION|DOSSIER)|CODICE (?:DI )?PRENOTAZIONE|BUCHUNGSCODE|BUCHUNGSNUMMER)[ :#]{1,4}([A-Z0-9]{6})(?![A-Z0-9])');

List<(int, String)> _refs(String t) {
  // "AMADEUS: 45XYZC, AIRLINE: TK/SCABCQ": the second is the airline's own.
  final own = [for (final m in RegExp(r'AIRLINE ?: ?[A-Z0-9]{2}/([A-Z0-9]{6})(?![A-Z0-9])').allMatches(t)) (m.start, m[1]!)];
  if (own.isNotEmpty) return own;
  return [
      for (final m in _refText.allMatches(t))
        // A word of six letters, such as NUMBER, is not a code unless it has
        // no vowel pattern of its own; common ones are left out.
        if (!const {'NUMBER', 'FLIGHT', 'STATUS', 'PLEASE', 'TICKET', 'EMAILS'}.contains(m[1])) (m.start, m[1]!)
    ];
}

/// The two airports printed next to a flight number, before it or after it.
/// With a change of planes the middle airport stands there twice.
(Airport, Airport)? _pairBeside(List<(int, Airport)> ports, int at, {required bool numberFirst}) {
  (Airport, Airport)? best;
  var cost = 330.0;
  for (var i = 0; i + 1 < ports.length; i++) {
    final (p, a) = ports[i];
    final (q, b) = ports[i + 1];
    if (a.icao == b.icao || q - p > 330 || p < at && q > at) continue;
    final c = q < at ? at - q + (numberFirst ? 60.0 : 0.0) : p - at + (numberFirst ? 0.0 : 60.0);
    if (c < cost) {
      cost = c;
      best = (a, b);
    }
  }
  return best;
}

/// "Istanbul(Bakırköy)" and "Karlsruhe/Baden-Baden" as a ticket writes them.
List<String> cityNames(Airport a) => [
      for (final s in a.city.split(RegExp(r'[(/,)]')))
        if (plain(s) case final c when c.length > 2) c
    ];

bool _sameCity(Airport a, Airport b) => a.icao == b.icao || cityNames(a).any(cityNames(b).contains);

/// Two cities moved to a new airport and took the old letters along: IST in
/// 2012 was another place than IST today.
String _atThatTime(String icao, DateTime day) => switch (icao) {
      'LTFM' || 'LTBA' => day.isBefore(DateTime(2019, 4, 6)) ? 'LTBA' : 'LTFM',
      'OTHH' || 'OTBD' => day.isBefore(DateTime(2014, 5, 27)) ? 'OTBD' : 'OTHH',
      _ => icao,
    };

Map<String, List<Airport>>? _cities;

/// Every city with its airports, the largest first.
Map<String, List<Airport>> get _byCity => _cities ??= () {
      final m = <String, List<Airport>>{};
      for (final a in offline.airports) {
        if (a.size < 2 || a.iata.isEmpty) continue;
        for (final c in cityNames(a)) {
          (m[c] ??= []).add(a);
        }
      }
      for (final l in m.values) {
        l.sort((a, b) => b.size.compareTo(a.size));
      }
      return m;
    }();

final _towards = RegExp(r' (?:to|a|à|nach|vers|hacia|verso|προς|إلى|-|–|—|→|>) ', caseSensitive: false);

/// The first of these words that is a city, as its airport.
Airport? _cityIn(List<(int, Airport)> ports, Iterable<String> tries, [String rest = '']) {
  for (final s in tries) {
    final l = _byCity[plain(s.replaceAll(RegExp(r'^[^\p{L}]+|[^\p{L}]+$', unicode: true), ''))];
    if (l == null) continue;
    // With several airports: the one that the ticket names, or the largest.
    for (final a in l) {
      if (rest.length > 3 && plain(a.name).contains(plain(rest)) || ports.any((p) => p.$2.icao == a.icao)) return a;
    }
    return l.first;
  }
  return null;
}

/// The electronic ticket that airlines and agencies print as a table:
/// "GENEVA TK 1920 B 17JUL 18:30 … ISTANBUL ARRIVAL TIME: 22:35".
(Airport, Airport)? _receiptPair(String t, int start, int end, List<(int, Airport)> ports) {
  if (!RegExp('^ [A-Z] ?[0-3][0-9](?:$_monthText)').hasMatch(t.substring(end))) return null;
  final arrive = t.indexOf('ARRIVAL TIME', end);
  if (arrive < 0 || arrive - end > 260) return null;
  Airport? before(String s) {
    final w = s.trim().split(' ');
    // Behind the city there may be the name of its airport.
    for (var off = 0; off < 4 && off < w.length; off++) {
      final x = w.sublist(math.max(0, w.length - off - 4), w.length - off);
      final a = _cityIn(ports, [for (var i = 0; i < x.length; i++) x.skip(i).join(' ')], w.skip(w.length - off).join(' '));
      if (a != null) return a;
    }
    return null;
  }

  final a = before(t.substring(math.max(0, start - 60), start)), b = before(t.substring(end, arrive));
  return a == null || b == null || a.icao == b.icao ? null : (a, b);
}

/// "AC1819 Flight from Varadero to Montreal": some tickets name only the
/// cities. Both must stand close after the number, one right after the other.
(Airport, Airport)? _citiesBeside(String text, int end, List<(int, Airport)> ports) {
  // Up to the next flight number, so that its cities are left alone.
  var near = text.substring(end, math.min(text.length, end + 110));
  final next = RegExp(r'(?<![A-Za-z0-9])[A-Z][A-Z0-9] ?\d{2,4}(?![\d:])').firstMatch(near);
  if (next != null) near = near.substring(0, next.start);
  for (final m in _towards.allMatches(near)) {
    final before = near.substring(0, m.start).trim().split(' '), after = near.substring(m.end).trim().split(' ');
    final a = _cityIn(ports, [for (var n = math.min(4, before.length); n > 0; n--) before.skip(before.length - n).join(' ')]);
    final b = _cityIn(ports, [for (var n = math.min(4, after.length); n > 0; n--) after.take(n).join(' ')]);
    if (a != null && b != null && a.icao != b.icao) return (a, b);
  }
  return null;
}

/// Flights in the words of a ticket or a booking. Only a flight number whose
/// route is known, or that stands beside two airport codes or two cities, is
/// believed.
List<Trip> readTicketText(String raw, DateTime now, {Vague? vague}) {
  final text = _shortNames(raw
      .replaceAll(RegExp(r'[\s\u00a0\u202f\u200b]+'), ' ')
      .trim()
      // Airlines print times as 1830, which could also be a year.
      .replaceAllMapped(RegExp('( [A-Z] ?[0-3][0-9](?:$_monthText) |(?:ARRIVAL|DEPARTURE) TIME ?:? ?)([01][0-9]|2[0-3])([0-5][0-9])(?![0-9:])'),
          (m) => '${m[1]}${m[2]}:${m[3]}'));
  final t = _upper(text);
  final ports = <(int, Airport)>[
    for (final m in RegExp(r'(?<![A-Za-z0-9])[A-Z]{3}(?![A-Za-z0-9])').allMatches(text))
      if (!_notPorts.contains(m[0]))
        if (offline.airport(m[0]!) case final a? when a.size >= 2 && a.iata == m[0]) (m.start, a)
  ];
  final words = plain(text), refs = _refs(t);
  bool named(Airport a) =>
      ports.any((p) => p.$2.icao == a.icao) || cityNames(a).any((c) => c.length > 3 && words.contains(c));

  final hits = <(int, String, String, String)>[]; // place, callsign, from, to
  for (final m in RegExp(r'(?<![A-Z0-9])(?<![A-Z]/)([A-Z][A-Z0-9]|[0-9][A-Z]) ?-?0{0,3}([1-9][0-9]{0,3})(?![0-9A-Z:/%]|[.,][0-9])').allMatches(t)) {
    // Gate B36 and seat 2A 14 look like flight numbers too.
    if (RegExp(r'(GATE|SEAT|TERMINAL|ZONE|GROUP|ROW|PORTE|PUERTA|SITZ|SIEGE)[ :]*$')
        .hasMatch(t.substring(math.max(0, m.start - 12), m.start))) {
      continue;
    }
    final n = '${m[1]}${m[2]}';
    String? cs, from, to;
    for (final c in offline.callsignsFor(n)) {
      if (!c.startsWith(RegExp('[A-Z]{3}'))) continue;
      final s = offline.routes.find(c);
      for (var i = 0; i + 1 < s.length; i++) {
        final a = offline.airport(s[i]), b = offline.airport(s[i + 1]);
        if (a != null && b != null && named(a) && named(b)) {
          cs = c;
          from = a.icao;
          to = b.icao;
          break;
        }
      }
      if (cs != null) break;
    }
    final said = _receiptPair(t, m.start, m.end, ports) ?? _citiesBeside(text, m.end, ports);
    final beside = said ?? _pairBeside(ports, m.start, numberFirst: m.start < (ports.firstOrNull?.$1 ?? 0));
    if (cs == null) {
      // A number that is not in the list, such as an old or a holiday flight.
      final l = offline.callsignsFor(n).where((c) => offline.airlineOf(c) != null).toList();
      if (beside == null || l.isEmpty) continue;
      cs = l.first;
      (from, to) = (beside.$1.icao, beside.$2.icao);
    } else if (said != null && !(_sameCity(said.$1, offline.airport(from!)!) && _sameCity(said.$2, offline.airport(to!)!))) {
      // Numbers change their route over the years; the ticket is right.
      (from, to) = (said.$1.icao, said.$2.icao);
    } else if (beside != null && beside.$1.icao == to && beside.$2.icao == from) {
      // The list knows the other direction; the ticket is right.
      (from, to) = (to, from);
    }
    hits.add((m.start, cs, from!, to!));
  }
  if (hits.isEmpty) return const [];
  final dates = _dates(t, now, vague), times = _times(t);
  final out = <Trip>[];
  for (final (i, h) in hits.indexed) {
    int edge(int step) {
      for (var j = i + step; j >= 0 && j < hits.length; j += step) {
        if (hits[j].$2 != h.$2) return hits[j].$1;
      }
      return step < 0 ? 0 : t.length;
    }

    final low = edge(-1), high = math.min(edge(1), h.$1 + 700);
    (int, DateTime)? day;
    for (final d in dates) {
      if (day == null || (d.$1 - h.$1).abs() < (day.$1 - h.$1).abs()) day = d;
    }
    if (day == null) continue;
    // Of all times around the flight number, the two that stand beside its
    // own two airports. Tickets print them before or after the number.
    final near = [for (final x in times) if (x.$1 > math.max(low, h.$1 - 400) && x.$1 < high) x];
    List<int> spots(String icao) {
      final a = offline.airport(icao)!;
      return [
        for (final p in ports) if (p.$2.icao == icao) p.$1,
        for (final c in cityNames(a))
          if (c.length > 3) for (final m in RegExp(RegExp.escape(c)).allMatches(words)) m.start
      ];
    }

    final sa = spots(h.$3), sb = spots(h.$4);
    int gap(int at, List<int> l) => l.fold(500, (m, x) => math.min(m, (x - at).abs()));
    var l = <String>[if (near.length == 1) near.first.$2];
    var best = double.infinity;
    for (var j = 0; j + 1 < near.length; j++) {
      final (p, x) = near[j];
      final (q, y) = near[j + 1];
      // Two times on both sides of the number usually belong to two flights.
      final cost = gap(p, sa) + gap(q, sb) + (p - h.$1).abs() * .3 + (p < h.$1 && q > h.$1 ? 150 : 0);
      if (cost < best) {
        best = cost;
        l = [x, y];
      }
    }
    final trip = Trip(h.$2, dayKey(day.$2), l.isEmpty ? '' : l.first, l.length < 2 ? '' : l[1], _atThatTime(h.$3, day.$2), _atThatTime(h.$4, day.$2),
        ref: _nearRef(refs, h.$1));
    final have = out.indexWhere((x) => x.key == trip.key);
    if (have < 0) {
      out.add(trip);
    } else if (out[have].dep.isEmpty && trip.dep.isNotEmpty) {
      out[have] = trip;
    }
  }
  // A seat is believed only when there is one flight and one seat.
  final seats = {for (final m in RegExp(r'(?:SEAT|ASIENTO|SIÈGE|POSTO|SITZ)[ :]{1,3}0?([1-9][0-9]?[A-K])(?![A-Z0-9])').allMatches(t)) m[1]!};
  if (out.length == 1 && seats.length == 1) return [out.first.copy(seat: seats.first)];
  return out;
}

/// The reference that stands before a flight, or the only one there is.
String _nearRef(List<(int, String)> l, int at) {
  if ({for (final r in l) r.$2}.length == 1) return l.first.$2;
  String out = '';
  for (final r in l) {
    if (r.$1 < at) out = r.$2;
  }
  return out;
}

/// The barcode knows the flight for certain, the words know the times.
List<Trip> joinTickets(List<Trip> passes, List<Trip> words) {
  final out = <Trip>[];
  for (final p in passes) {
    final same = [for (final x in words) if (x.day == p.day) x];
    final w = same.where((x) => x.callsign == p.callsign).firstOrNull ??
        same.where((x) => x.from == p.from && x.to == p.to).firstOrNull;
    final t = w == null ? p : p.copy(dep: w.dep, arr: w.arr, seat: p.seat.isEmpty ? w.seat : p.seat, ref: p.ref.isEmpty ? w.ref : p.ref);
    if (!out.any((x) => x.key == t.key)) out.add(t);
  }
  for (final w in words) {
    if (!out.any((x) => x.key == w.key || x.day == w.day && x.from == w.from)) out.add(w);
  }
  return out..sort((a, b) => '${a.day}${a.dep}'.compareTo('${b.day}${b.dep}'));
}

// --- Pictures ---------------------------------------------------------------

/// Grey values of a picture, one byte for each point.
typedef Grey = (int, int, Uint8List);

Grey _turn(Grey g) {
  final (w, h, d) = g;
  final o = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      o[x * h + (h - 1 - y)] = d[y * w + x];
    }
  }
  return (h, w, o);
}

Grey _cut(Grey g, double x0, double y0, double x1, double y1) {
  final (w, h, d) = g;
  final a = (w * x0).round(), b = (h * y0).round(), nw = (w * (x1 - x0)).floor(), nh = (h * (y1 - y0)).floor();
  final o = Uint8List(nw * nh);
  for (var y = 0; y < nh; y++) {
    o.setRange(y * nw, y * nw + nw, d, (b + y) * w + a);
  }
  return (nw, nh, o);
}

Grey _half(Grey g) {
  final (w, h, d) = g;
  final nw = w ~/ 2, nh = h ~/ 2, o = Uint8List(nw * nh);
  for (var y = 0; y < nh; y++) {
    for (var x = 0; x < nw; x++) {
      final i = y * 2 * w + x * 2;
      o[y * nw + x] = (d[i] + d[i + 1] + d[i + w] + d[i + w + 1]) >> 2;
    }
  }
  return (nw, nh, o);
}

/// The parts of a picture that are as busy as a barcode: blocks with many
/// jumps between dark and light, joined to areas, the largest first.
List<Grey> _busy(Grey g) {
  final (w, h, d) = g;
  const b = 16;
  final bw = w ~/ b, bh = h ~/ b, on = Uint8List(bw * bh);
  for (var j = 0; j < bh; j++) {
    for (var i = 0; i < bw; i++) {
      var n = 0;
      for (var y = j * b; y < j * b + b; y += 2) {
        for (var x = i * b; x < i * b + b - 1; x++) {
          if ((d[y * w + x] - d[y * w + x + 1]).abs() > 45) n++;
        }
      }
      if (n > 9) on[j * bw + i] = 1;
    }
  }
  final out = <(int, Grey)>[];
  for (var k = 0; k < on.length; k++) {
    if (on[k] != 1) continue;
    var x0 = bw, x1 = 0, y0 = bh, y1 = 0, n = 0;
    final todo = [k];
    on[k] = 2;
    while (todo.isNotEmpty) {
      final q = todo.removeLast(), x = q % bw, y = q ~/ bw;
      n++;
      x0 = math.min(x0, x);
      x1 = math.max(x1, x);
      y0 = math.min(y0, y);
      y1 = math.max(y1, y);
      for (var dy = -1; dy <= 1; dy++) {
        for (var dx = -1; dx <= 1; dx++) {
          final u = x + dx, v = y + dy;
          if (u < 0 || v < 0 || u >= bw || v >= bh || on[v * bw + u] != 1) continue;
          on[v * bw + u] = 2;
          todo.add(v * bw + u);
        }
      }
    }
    if (n < 12 || y1 - y0 < 3) continue;
    // A white edge around the code, which readers need.
    final a = math.max(0, x0 - 2) * b, c = math.max(0, y0 - 2) * b;
    final e = math.min(w, (x1 + 3) * b), f = math.min(h, (y1 + 3) * b);
    out.add((n, _cut(g, a / w, c / h, e / w, f / h)));
  }
  out.sort((p, q) => q.$1.compareTo(p.$1));
  return [for (final (_, q) in out.take(4)) q];
}

/// Texts of the barcodes in a picture. Runs beside the app, not in it, so
/// the screen stays smooth.
List<String> scanGrey(Grey g) {
  final out = <String>{};
  String? read(Grey q) {
    try {
      return MultiFormatReader()
          .decode(BinaryBitmap(HybridBinarizer(RGBLuminanceSource.orig(q.$1, q.$2, q.$3))),
              const DecodeHint(tryHarder: true))
          .text;
    } catch (_) {
      return null;
    }
  }

  final busy = _busy(g);
  for (final q in [
    ...busy, for (final q in busy) _half(q), g, _half(g), _cut(g, 0, 0, 1, .55), _cut(g, 0, .45, 1, 1), _cut(g, .1, .2, .9, .8),
  ]) {
    if (q.$1 < 40 || q.$2 < 40) continue;
    for (final r in [q, _turn(q)]) {
      final s = read(r);
      if (s != null && s.isNotEmpty) out.add(s);
      if (out.any((s) => RegExp(r'^[MS][1-4]').hasMatch(s) && s.length > 57)) return out.toList();
    }
  }
  return out.toList();
}

/// Printed words in a picture, read on the device by Tesseract. Empty when
/// that is not possible here.
Future<String> readWords(Uint8List picture) async {
  try {
    final dir = Directory('${(await getApplicationSupportDirectory()).path}/ocr/tessdata');
    final data = File('${dir.path}/eng.traineddata');
    final want = await rootBundle.load('assets/ocr/eng.traineddata');
    if (!await data.exists() || await data.length() != want.lengthInBytes) {
      await dir.create(recursive: true);
      await data.writeAsBytes(want.buffer.asUint8List(want.offsetInBytes, want.lengthInBytes), flush: true);
    }
    if (Platform.isAndroid) return await Native.words(picture, dir.parent.path);
    final f = File('${Directory.systemTemp.path}/st-${DateTime.now().microsecondsSinceEpoch}.png');
    try {
      await f.writeAsBytes(picture, flush: true);
      final r = await Process.run('tesseract', [f.path, 'stdout', '--tessdata-dir', dir.path, '-l', 'eng', '--psm', '3'],
          stdoutEncoding: utf8, stderrEncoding: utf8);
      return r.exitCode == 0 ? '${r.stdout}' : '';
    } finally {
      if (await f.exists()) await f.delete();
    }
  } catch (_) {
    return '';
  }
}

/// A picture as PNG in a size that the reader likes: letters some 30 points
/// high, never more than it can hold.
Future<Uint8List> _forWords(Uint8List b) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(b);
  final info = await ui.ImageDescriptor.encoded(buffer);
  final most = math.max(info.width, info.height);
  final k = most < 1700 ? math.min(2.0, 2400 / most) : most > 3200 ? 3200 / most : 1.0;
  final c = await info.instantiateCodec(targetWidth: (info.width * k).round(), targetHeight: (info.height * k).round());
  final img = (await c.getNextFrame()).image;
  final d = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return d!.buffer.asUint8List();
}

Future<List<String>> _picture(Uint8List b) async {
  final buffer = await ui.ImmutableBuffer.fromUint8List(b);
  final info = await ui.ImageDescriptor.encoded(buffer);
  final most = math.max(info.width, info.height), k = most > 2000 ? 2000 / most : 1.0;
  final c = await info.instantiateCodec(
      targetWidth: (info.width * k).round(), targetHeight: (info.height * k).round());
  final img = (await c.getNextFrame()).image;
  final d = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
  final g = _grey(d, img.width, img.height, false);
  img.dispose();
  return compute(scanGrey, g);
}

Grey _grey(Uint8List d, int w, int h, bool bgr) {
  final o = Uint8List(w * h), r = bgr ? 2 : 0, b = bgr ? 0 : 2;
  for (var i = 0, p = 0; i < o.length; i++, p += 4) {
    // Clear parts of a picture count as white paper.
    final a = d[p + 3];
    final v = (d[p + r] * 77 + d[p + 1] * 151 + d[p + b] * 28) >> 8;
    o[i] = a == 255 ? v : (v * a + 255 * (255 - a)) ~/ 255;
  }
  return (w, h, o);
}

// --- Files ------------------------------------------------------------------

Future<Uint8List> _png(Uint8List bgra, int w, int h) async {
  final done = Completer<ui.Image>();
  ui.decodeImageFromPixels(bgra, w, h, ui.PixelFormat.bgra8888, done.complete);
  final img = await done.future;
  final d = await img.toByteData(format: ui.ImageByteFormat.png);
  img.dispose();
  return d!.buffer.asUint8List();
}

Future<(List<String>, String)> _pdf(Uint8List b) async {
  await pdfrxFlutterInitialize();
  final doc = await PdfDocument.openData(b);
  final codes = <String>[], words = StringBuffer();
  try {
    for (final (i, page) in doc.pages.take(40).indexed) {
      final t = await page.loadText();
      final here = t?.fullText ?? '';
      words.write('$here\n');
      if (i >= 8) continue;
      final k = 1500 / page.width;
      final img = await page.render(
          fullWidth: page.width * k, fullHeight: page.height * k, backgroundColor: 0xFFFFFFFF);
      if (img == null) continue;
      final px = Uint8List.fromList(img.pixels), g = _grey(px, img.width, img.height, true);
      // A scanned page is only a picture.
      if (here.trim().length < 25) words.write('${await readWords(await _png(px, img.width, img.height))}\n');
      img.dispose();
      codes.addAll(await compute(scanGrey, g));
    }
  } finally {
    await doc.dispose();
  }
  return (codes, words.toString());
}

/// One file out of a zip, which is what a wallet pass is.
Uint8List? unzipOne(Uint8List b, String name) {
  final d = ByteData.sublistView(b);
  for (var e = b.length - 22; e >= 0 && e > b.length - 70000; e--) {
    if (d.getUint32(e, Endian.little) != 0x06054b50) continue;
    var p = d.getUint32(e + 16, Endian.little);
    for (var n = d.getUint16(e + 10, Endian.little); n > 0; n--) {
      final l = d.getUint16(p + 28, Endian.little);
      if (utf8.decode(b.sublist(p + 46, p + 46 + l), allowMalformed: true) == name) {
        final size = d.getUint32(p + 20, Endian.little), h = d.getUint32(p + 42, Endian.little);
        if (d.getUint32(p + 24, Endian.little) > 5000000) return null;
        final from = h + 30 + d.getUint16(h + 26, Endian.little) + d.getUint16(h + 28, Endian.little);
        final part = b.sublist(from, from + size);
        return d.getUint16(p + 10, Endian.little) == 0
            ? part
            : Uint8List.fromList(ZLibDecoder(raw: true).convert(part));
      }
      p += 46 + l + d.getUint16(p + 30, Endian.little) + d.getUint16(p + 32, Endian.little);
    }
    return null;
  }
  return null;
}

(List<String>, String) _wallet(Uint8List b) {
  final f = unzipOne(b, 'pass.json');
  if (f == null) return (const [], '');
  final j = jsonDecode(utf8.decode(f, allowMalformed: true)) as Map;
  final codes = [
    for (final c in [j['barcode'], ...(j['barcodes'] is List ? j['barcodes'] as List : const [])])
      if (c is Map && c['message'] is String) c['message'] as String
  ];
  final words = StringBuffer();
  if (j['boardingPass'] is Map) {
    for (final l in (j['boardingPass'] as Map).values) {
      if (l is! List) continue;
      for (final v in l) {
        if (v is Map) words.write('${v['label'] ?? ''} ${v['value'] ?? ''} ');
      }
    }
  }
  return (codes, words.toString());
}

class NotATicket implements Exception {}

Future<List<Trip>> readTicketFile(Uint8List b, {DateTime? now}) async => (await readTicket(b, now: now)).$1;

/// Finds the flights in a PDF, a picture, a wallet pass or plain text, and
/// the names of those who fly.
Future<(List<Trip>, List<String>)> readTicket(Uint8List b, {DateTime? now, Vague? vague}) async {
  final at = now ?? DateTime.now();
  bool starts(List<int> s) => b.length > s.length && [for (var i = 0; i < s.length; i++) b[i] == s[i]].every((x) => x);
  var codes = <String>[], words = '';
  if (starts(const [0x25, 0x50, 0x44, 0x46])) {
    (codes, words) = await _pdf(b);
  } else if (starts(const [0x50, 0x4b, 3, 4])) {
    (codes, words) = _wallet(b);
  } else {
    try {
      codes = await _picture(b);
      if (codes.every((c) => readTripCode(c).isEmpty)) words = await readWords(await _forWords(b));
    } catch (_) {
      if (b.length > 2000000) throw NotATicket();
      words = utf8.decode(b, allowMalformed: true);
    }
  }
  // A trip shared from another PilgrimWings, as a message or as a code.
  for (final c in [words, ...codes]) {
    final l = readTripCode(c);
    if (l.isNotEmpty) return (l, const <String>[]);
  }
  final Vague a = {}, z = {};
  final passes = [for (final c in codes) ...readPass(c, at, vague: a)], text = readTicketText(words, at, vague: z);
  final l = joinTickets(passes, text);
  if (vague != null) {
    // What the printed words tell for certain, the code need not ask, and
    // the other way round.
    final clear = {for (final t in text) if (!z.containsKey(t.day)) t.day, for (final t in passes) if (!a.containsKey(t.day)) t.day};
    for (final t in l) {
      if (!clear.contains(t.day)) if (a[t.day] ?? z[t.day] case final y?) vague[t.day] = y;
    }
  }
  return (l, l.isEmpty ? const <String>[] : readNames(codes, words));
}
