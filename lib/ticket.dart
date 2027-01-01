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
import 'scan.dart';
import 'share_trip.dart';
import 'store.dart';
import 'names.dart';
import 'world.dart';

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
  ['JAN', 'ENE', 'GEN', 'ΙΑΝ', 'OCA', 'يناير', 'كانون الثاني'], ['FEB', 'FEV', 'FÉV', 'ΦΕΒ', 'ŞUB', 'فبراير', 'شباط'],
  ['MAR', 'MÄR', 'MRZ', 'ΜΑΡ', 'ΜΆΡ', 'مارس', 'آذار'], ['APR', 'AVR', 'ABR', 'ΑΠΡ', 'NIS', 'أبريل', 'نيسان'],
  ['MAY', 'MAI', 'MAG', 'ΜΑΪ', 'ΜΆΙ', 'ΜΑΙ', 'مايو', 'أيار'], ['JUIN', 'JUN', 'GIU', 'ΙΟΥΝ', 'ΙΟΎΝ', 'HAZ', 'يونيو', 'حزيران'],
  ['JUIL', 'JUL', 'LUG', 'ΙΟΥΛ', 'ΙΟΎΛ', 'TEM', 'يوليو', 'تموز'], ['AUG', 'AOU', 'AOÛ', 'AGO', 'ΑΥΓ', 'ΑΎΓ', 'AĞU', 'أغسطس', 'آب'],
  ['SEP', 'SET', 'ΣΕΠ', 'EYL', 'سبتمبر', 'أيلول'], ['OCT', 'OKT', 'OUT', 'OTT', 'ΟΚΤ', 'EKI', 'EKİ', 'أكتوبر', 'تشرين الأول'],
  ['NOV', 'ΝΟΕ', 'ΝΟΈ', 'KAS', 'نوفمبر', 'تشرين الثاني'], ['DEC', 'DÉC', 'DIC', 'DEZ', 'ΔΕΚ', 'ARA', 'ديسمبر', 'كانون الأول'],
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
  for (final m in RegExp('(?<![0-9])([0-3]?[0-9])[ .\\-/]{0,2}($_monthText)[A-ZÉÛÄΑ-ΫΆ-Ώ]*\\.?[ ,\\-/]{0,2}(20[0-9]{2}|[0-9]{2}(?![0-9:HA-Z]))?').allMatches(t)) {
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
  final short = RegExp(r'(?<![\d/.])(\d{1,2})[/.](\d{1,2})[/.](20\d{2}|\d{2})(?!\d)').allMatches(t).toList();
  // 8/14/2015 tells that this ticket writes the month first everywhere.
  final monthFirst = short.any((m) => int.parse(m[2]!) > 12) && !short.any((m) => int.parse(m[1]!) > 12);
  for (final m in short) {
    final a = int.parse(m[1]!), b = int.parse(m[2]!);
    b > 12 || monthFirst ? add(m.start, b, a, m[3]) : add(m.start, a, b, m[3]);
  }
  // The day of printing says nothing about the year of the trip.
  final sure = [
    for (final e in out) if (e.$2.difference(now).inHours.abs() > 48) e.$2,
    // "© 2015 Expedia" was printed in 2015.
    for (final m in RegExp(r'© ?(20\d{2})(?!\d)').allMatches(t))
      if (int.parse(m[1]!) <= now.year) DateTime(int.parse(m[1]!), 4),
  ];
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

List<(int, String)> _times(String t) {
  // "7h15" is a time in French, but a duration where times are written 7:15.
  final colon = RegExp(r'(?<![\d:.])\d{1,2}:[0-5]\d(?!\d)').allMatches(t).length > 1;
  return [
    for (final m in RegExp(r'(?<![\d:.\-])([01]?\d|2[0-3])([:H])([0-5]\d)(?!\d)(?: ?([AP])\.?M\b)?(?! ?(?:HR|HOUR|STD))').allMatches(t))
      // The time to be at the gate is not the time of departure.
      if (!(colon && m[2] == 'H') &&
          !RegExp(r'(BOARD|GATE CLOS|CHECK.?IN|EMBARQU|EINSTEIG|DROP|DURATION|DURÉE|DURATA|DAUER|DURACIÓN|FLIGHT TIME|LAYOVER|TRAVEL TIME|STOPOVER)[^0-9]{0,22}$')
              .hasMatch(t.substring(math.max(0, m.start - 34), m.start)))
        (m.start, () {
          var h = int.parse(m[1]!);
          if (m[4] == 'P' && h < 12) h += 12;
          if (m[4] == 'A' && h == 12) h = 0;
          return '${_two(h)}:${m[3]}';
        }())
  ];
}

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
      if (a.iata.length == 2 && a.name.length > 3 && !_notNames.contains(plain(a.name))) plain(a.name): a.iata,
    ..._alsoNamed,
  };
  return text.replaceAllMapped(
      RegExp(r"((?:[A-ZÀ-Ý][\w'’&.\-À-ÿ]* ){1,5})(?:(?:Flight|Vuelo|Vol|Volo|Flug|No\.?|Nr\.?|#) ?){0,2}#?([1-9]\d{0,3})(?![\d:/%]|[.,]\d)",
          unicode: true), (m) {
    final w = m[1]!.trim().split(' ');
    while (w.isNotEmpty && _flightWord.hasMatch(w.last)) {
      w.removeLast();
    }
    for (var i = 0; i < w.length; i++) {
      final code = names[plain(w.skip(i).join(' '))];
      if (code != null) return '${w.take(i).join(' ')} Flight $code ${m[2]} ';
    }
    return m[0]!;
  });
}

final _flightWord = RegExp(r'^(?:Flight|Vuelo|Vol|Volo|Flug|No\.?|Nr\.?)$');

/// Names that tickets use beside the full ones.
const _alsoNamed = {
  'delta': 'DL', 'united': 'UA', 'american': 'AA', 'turkish': 'TK', 'aegean': 'A3', 'emirates': 'EK', 'etihad': 'EY', 'pegasus': 'PC',
  'iberia': 'IB', 'austrian': 'OS', 'tap air portugal': 'TP', 'tap': 'TP', 'sas': 'SK', 'gulf air': 'GF', 'saudia': 'SV', 'swiss': 'LX',
  'swiss international air lines': 'LX', 'mea': 'ME', 'westjet': 'WS', 'sunwing': 'WG', 'sunwing airlines': 'WG', 'transat': 'TS', 'porter': 'PD',
  'flair': 'F8', 'jetblue airways': 'B6', 'alaska': 'AS', 'southwest': 'WN', 'frontier': 'F9', 'aeroflot': 'SU', 'finnair': 'AY', 'brussels airlines': 'SN',
  'air france': 'AF', 'klm': 'KL', 'klm royal dutch airlines': 'KL', 'ita airways': 'AZ', 'alitalia': 'AZ', 'eurowings': 'EW', 'wizz air': 'W6', 'wizz': 'W6',
  'easyjet': 'U2', 'ryanair': 'FR', 'vueling': 'VY', 'royal air maroc': 'AT', 'tunisair': 'TU', 'cyprus airways': 'CY', 'air cairo': 'SM', 'flydubai': 'FZ',
  'air arabia': 'G9', 'cubana': 'CU', 'aeromexico': 'AM', 'avianca': 'AV', 'latam': 'LA', 'copa': 'CM', 'lot': 'LO', 'icelandair': 'FI', 'condor': 'DE',
};

/// Airlines that are gone, or not in the list, with their radio letters.
const _gone = {'WG': 'SWG', 'C6': 'CJA', 'CU': 'CUB', 'AZ': 'ITY', 'TV': 'TVF', '3O': 'MAC'};

/// Airlines that are called like words found on any ticket.
const _notNames = {'flight', 'economy', 'business', 'terminal', 'gate', 'seat', 'total', 'group', 'zone', 'basic', 'premium', 'first', 'classic'};

final _refText = RegExp(
    r'(?:CONFIRMATION(?: (?:NUMBER|CODE|NO\.?))?|BOOKING (?:REFERENCE|CODE|REF\.?|NUMBER)(?: NO\.?)?|RESERVATION (?:CODE|NUMBER|ID)|(?:RECORD )?LOCATOR|AIRLINE REFERENCE|PNR(?: NUMBER| NO\.?)?|YOUR BOOKING|'
    r'LOCALIZADOR|CÓDIGO DE RESERVA|RÉFÉRENCE(?: DE)?(?: LA)? (?:RÉSERVATION|DOSSIER)|CODICE (?:DI )?PRENOTAZIONE|BUCHUNGSCODE|BUCHUNGSNUMMER|REZERVASYON NO|'
    r'ΚΩΔΙΚΌΣ ΚΡΆΤΗΣΗΣ|ΚΩΔΙΚΟΣ ΚΡΑΤΗΣΗΣ|رقم الحجز|رمز الحجز)(?: ?\((?:PNR|[A-Z ]{2,12})\))?[ :#]{1,4}(?:[A-Z0-9]{2}/)?(?!BOOKING|NUMBER|FLIGHT|STATUS|PLEASE|TICKET|EMAILS?\b|DETAILS|SUMMARY|RECEIPT|DOSSIER|CONFIRM|THANK|TRAVEL|AIRLINE|[0-9]+(?![A-Z0-9]))([A-Z0-9]{6,7}|[A-Z0-9] (?=[A-Z]*[0-9])[A-Z0-9]{5})(?![A-Z0-9])');

List<(int, String)> _refs(String t) {
  // "AMADEUS: 45XYZC, AIRLINE: TK/SCABCQ": the second is the airline's own.
  final own = [for (final m in RegExp(r'AIRLINE ?: ?[A-Z0-9]{2}/([A-Z0-9]{6})(?![A-Z0-9])').allMatches(t)) (m.start, m[1]!)];
  if (own.isNotEmpty) return own;
  return [
      for (final m in _refText.allMatches(t))
        // In a photo a wide letter can seem to stand alone: "K 7XQ2M".
        (m.start, m[1]!.replaceAll(' ', ''))
    ];
}

/// "Istanbul(Bakırköy)" and "Karlsruhe/Baden-Baden" as a ticket writes them.
List<String> cityNames(Airport a) => [
      for (final s in a.city.split(RegExp(r'[(/,)]')))
        if (plain(s).replaceAll('-', ' ') case final c when c.length > 2) c
    ];

bool _sameCity(Airport a, Airport b) => a.icao == b.icao || cityNames(a).any(cityNames(b).contains);

/// Two cities moved to a new airport and took the old letters along: IST in
/// 2012 was another place than IST today.
String _atThatTime(String icao, DateTime day) => switch (icao) {
      'LTFM' || 'LTBA' => day.isBefore(DateTime(2019, 4, 6)) ? 'LTBA' : 'LTFM',
      'OTHH' || 'OTBD' => day.isBefore(DateTime(2014, 5, 27)) ? 'OTBD' : 'OTHH',
      'VDSA' || 'VDSR' => day.isBefore(DateTime(2023, 10, 16)) ? 'VDSR' : 'VDSA',
      'SEQM' || 'SEQU' => day.isBefore(DateTime(2013, 2, 20)) ? 'SEQU' : 'SEQM',
      _ => icao,
    };

Map<String, List<Airport>>? _cities;

/// Every city with its airports, the largest first.
Map<String, List<Airport>> get _byCity => _cities ??= () {
      final m = <String, List<Airport>>{};
      for (final a in [...offline.airports, ...closedAirports]) {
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

/// Airports by their own names: "Ninoy Aquino Airport" on a ticket that does not
/// say Manila. Only names that belong to one place.
Map<String, Airport>? _named;
Map<String, Airport> get _byName => _named ??= () {
      final m = <String, Airport>{}, twice = <String>{};
      for (final a in offline.airports) {
        if (a.size < 2 || a.iata.isEmpty) continue;
        final k = _bare(a.shortName).replaceAll('-', ' ');
        if (k.length < 6 || k.split(' ').length > 4 || _byCity.containsKey(k) || _notCities.contains(k)) continue;
        if (m.containsKey(k)) twice.add(k);
        m[k] = a;
      }
      if (offline.airport('EDDT') case final a?) m['TEGEL'] = a;
      return m..removeWhere((k, _) => twice.contains(k));
    }();
final _portWord = RegExp(r"^ ?(?:\(|\[|International|Intl|Int[’'!1]l|Airport|Arpt|Airpt|Aeropuerto|Aéroport|Aeroporto|Flughafen)", caseSensitive: false);

final _paper = RegExp(r"(?:TRANSACTION|TODAY['’]?S DATE|BOOKING DATE|DATE OF (?:ISSUE|BOOKING)|ISSUED?(?: ON| DATE)?|INVOICE|PAID ON|PAYMENT DATE|BOOKED ON|PURCHASED?(?: ON| DATE)?|PRINTED(?: ON)?)[ :]{0,3}(?:[A-ZÀ-Ý]{3,10}[,.]? )?$|\b\d{1,2} ?(?:OF|/) ?\d{1,2} $");

/// "Take-off Sat 8:35pm": the day of the week beside a time of departure.
int? _weekdayOfTime(String t, int at) =>
    RegExp(r'\d[ .\-/]?[A-ZÀ-Ý]{2,10}[.,]{0,2} ?$').hasMatch(t.substring(math.max(0, at - 18), at)) ? null : _weekdayBefore(t, at);

/// Cities as other languages write them.
const _elsewhere = {
  'londres': 'london', 'londra': 'london', 'parigi': 'paris', 'paris roissy': 'paris', 'beyrouth': 'beirut', 'beyrut': 'beirut', 'le caire': 'cairo', 'il cairo': 'cairo',
  'el cairo': 'cairo', 'kairo': 'cairo', 'kahire': 'cairo', 'geneve': 'geneva', 'genf': 'geneva', 'ginevra': 'geneva', 'ginebra': 'geneva', 'cenevre': 'geneva', 'bruxelles': 'brussels', 'brussel': 'brussels', 'bruselas': 'brussels',
  'athenes': 'athens', 'athen': 'athens', 'atene': 'athens', 'atenas': 'athens', 'atina': 'athens', 'athina': 'athens', 'roma': 'rome', 'rom': 'rome', 'milano': 'milan', 'mailand': 'milan',
  'venezia': 'venice', 'venise': 'venice', 'venedig': 'venice', 'venecia': 'venice', 'firenze': 'florence', 'napoli': 'naples', 'torino': 'turin', 'wien': 'vienna', 'vienne': 'vienna', 'viena': 'vienna', 'munchen': 'munich', 'monaco di baviera': 'munich',
  'koln': 'cologne', 'frankfurt am main': 'frankfurt', 'francfort': 'frankfurt', 'francoforte': 'frankfurt', 'zuerich': 'zurich', 'zurigo': 'zurich', 'lisbonne': 'lisbon', 'lisboa': 'lisbon', 'lissabon': 'lisbon', 'moscou': 'moscow', 'moskau': 'moscow',
  'kopenhagen': 'copenhagen', 'copenhague': 'copenhagen', 'kobenhavn': 'copenhagen', 'warschau': 'warsaw', 'varsovie': 'warsaw', 'warszawa': 'warsaw', 'praha': 'prague', 'prag': 'prague', 'bucarest': 'bucharest', 'bucuresti': 'bucharest',
  'le pirée': 'athens', 'larnaka': 'larnaca', 'salonique': 'thessaloniki', 'thessalonique': 'thessaloniki', 'selanik': 'thessaloniki', 'la havane': 'havana', 'la habana': 'havana', 'habana': 'havana', 'mexico': 'mexico city', 'nouvelle orleans': 'new orleans',
  'dubai': 'dubai', 'dubaj': 'dubai', 'riad': 'riyadh', 'djeddah': 'jeddah', 'jeddah': 'jeddah', 'jiddah': 'jeddah', 'amman': 'amman', 'bagdad': 'baghdad', 'koweit': 'kuwait', 'kuwait city': 'kuwait', 'tel aviv': 'tel aviv', 'new york jfk': 'new york', 'washington d.c.': 'washington',
  'αθηνα': 'athens', 'θεσσαλονικη': 'thessaloniki', 'λονδινο': 'london', 'παρισι': 'paris', 'βηρυτος': 'beirut', 'βηρυτο': 'beirut', 'ρωμη': 'rome', 'κωνσταντινουπολη': 'istanbul', 'λαρνακα': 'larnaca', 'μυκονος': 'mykonos', 'μονοχο': 'munich', 'σαντορινη': 'santorini',
  'μοντρεαλ': 'montreal', 'νεα υορκη': 'new york', 'καιρο': 'cairo', 'φρανκφουρτη': 'frankfurt', 'βιεννη': 'vienna', 'ηρακλειο': 'heraklion', 'χανια': 'chania', 'ροδος': 'rhodes', 'κερκυρα': 'kerkyra',
  'بيروت': 'beirut', 'اسطنبول': 'istanbul', 'إسطنبول': 'istanbul', 'لندن': 'london', 'باريس': 'paris', 'القاهرة': 'cairo', 'دبي': 'dubai', 'الدوحة': 'doha', 'عمان': 'amman', 'عمّان': 'amman', 'الرياض': 'riyadh', 'جدة': 'jeddah', 'أثينا': 'athens', 'روما': 'rome',
  'مونتريال': 'montreal', 'جنيف': 'geneva', 'فرانكفورت': 'frankfurt', 'الكويت': 'kuwait', 'بغداد': 'baghdad', 'أبو ظبي': 'abu dhabi', 'لارنكا': 'larnaca', 'نيويورك': 'new york', 'تورونتو': 'toronto', 'فيينا': 'vienna', 'مدريد': 'madrid', 'ميلانو': 'milan',
};

/// Cities that are called like words, names or titles found on any ticket.
const _notCities = {
  'date', 'page', 'mobile', 'orange', 'male', 'sale', 'best', 'same', 'union', 'enterprise', 'liberal', 'independence', 'economy', 'reading', 'of', 'bar', 'van', 'mary',
  'man', 'long', 'price', 'grand', 'central', 'council', 'eagle', 'king', 'post', 'alert', 'bay', 'beaver', 'circle', 'deer', 'gore', 'home', 'normal', 'ord', 'pau', 'red',
  'sun', 'sola', 'trail', 'una', 'santa', 'san', 'port', 'marsa', 'anna', 'george', 'victoria', 'maria', 'augusta', 'ana', 'elena', 'rosa', 'marina', 'laurel', 'carmen', 'florence hotel',
  'standard', 'premium', 'classic', 'columbia', 'tours', 'nome', 'valence', 'este', 'much', 'ufa', 'aba', 'ali', 'eva', 'bella', 'hana', 'hall', 'canada', 'lebanon', 'jordan', 'georgia', 'gate', 'terminal', 'international',
};

/// A place on the ticket: a city by its name, an airport by its letters, or both.
class _Spot {
  final int at;
  int end;
  Airport port;

  /// Whether the ticket names this very airport and not only its city.
  bool exact;

  /// Jackson and Pierre are towns, but mostly people. Such a small place counts
  /// only when its letters or a known flight speak for it.
  bool weak = false;
  _Spot(this.at, this.end, this.port, this.exact);
}

String _bare(String s) => plain(s).replaceAll('ς', 'σ').replaceAll('ά', 'α').replaceAll('έ', 'ε').replaceAll('ή', 'η').replaceAll('ί', 'ι').replaceAll('ό', 'ο')
    .replaceAll('ύ', 'υ').replaceAll('ώ', 'ω').replaceAll('ϊ', 'ι').replaceAll('ϋ', 'υ').replaceAll('ı', 'i').replaceAll('i̇', 'i').replaceAll('ß', 'ss');

/// Every place in the text, in order.
List<_Spot> _spots(String text) {
  final out = <_Spot>[];
  final words = RegExp(r"\p{L}[\p{L}\p{M}'’]*\.?", unicode: true).allMatches(text).toList();
  final cities = <(int, int, List<Airport>)>[], own = <int>{};
  for (var i = 0; i < words.length; i++) {
    final first = words[i][0]!;
    if (first[0] != first[0].toUpperCase()) continue;
    for (var n = 4; n > 0; n--) {
      if (i + n > words.length) continue;
      final a = words[i].start, z = words[i + n - 1].end;
      // The words of one name stand together.
      if (n > 1 && [for (var k = i; k < i + n - 1; k++) text.substring(words[k].end, words[k + 1].start)].any((g) => g != ' ' && g != '-')) continue;
      final raw = _bare(text.substring(a, z)).replaceAll('-', ' '), dotless = raw.endsWith('.') ? raw.substring(0, raw.length - 1) : raw;
      final key = _elsewhere[raw] ?? _elsewhere[dotless] ?? dotless;
      if (_notCities.contains(key) || key.length < 3 || key.length == 3 && first == first.toUpperCase()) continue;
      final l = _byCity[key];
      if (l == null) {
        final port = _byName[key];
        if (port == null || !_portWord.hasMatch(text.substring(z))) continue;
        // Behind its city the name says nothing new.
        if (cities.isEmpty || a - cities.last.$2 > 40 || !cities.last.$3.any((c) => c.icao == port.icao)) {
          own.add(a);
          cities.add((a, z, [port]));
        }
        i += n - 1;
        break;
      }
      // "Paris Smith" may be a person, "Paris," or "PARIS CDG" is a city.
      cities.add((a, z, l));
      i += n - 1;
      break;
    }
  }
  final codes = <(int, Airport)>[
    for (final m in RegExp(r'(?<![A-Za-z0-9])[A-Z]{3}(?![A-Za-z0-9])').allMatches(text))
      if (!_notPorts.contains(m[0]) && !cities.any((c) => m.start >= c.$1 && m.start < c.$2))
        if (offline.airport(m[0]!) case final a? when a.size >= 2 && a.iata == m[0]) (m.start, a)
  ];
  final named = {for (final c in codes) c.$2.icao};
  bool believed(int i) {
    final (at, a) = codes[i];
    if (at > 0 && '([/'.contains(text[at - 1])) return true;
    if (cities.any((c) => c.$3.contains(a))) return true;
    // Two codes side by side: "YUL-CDG", "YUL → CDG".
    if (i > 0 && at - codes[i - 1].$1 < 14 || i + 1 < codes.length && codes[i + 1].$1 - at < 14) return true;
    // Between long words in capitals it is a word too.
    return a.size == 3 && !(RegExp(r'[A-Z]{4,} $').hasMatch(text.substring(0, at)) && RegExp(r'^ [A-Z]{4,}').hasMatch(text.substring(at + 3)));
  }

  var k = 0;
  for (var i = 0; i < codes.length; i++) {
    for (; k < cities.length && cities[k].$1 < codes[i].$1; k++) {
      out.add(_Spot(cities[k].$1, cities[k].$2, cities[k].$3.first, own.contains(cities[k].$1)));
    }
    if (believed(i)) out.add(_Spot(codes[i].$1, codes[i].$1 + 3, codes[i].$2, true));
  }
  for (; k < cities.length; k++) {
    out.add(_Spot(cities[k].$1, cities[k].$2, cities[k].$3.first, own.contains(cities[k].$1)));
  }
  // Which airport of the city: by its letters or its own name close behind.
  for (var i = 0; i < out.length; i++) {
    final s = out[i];
    if (s.exact) continue;
    final l = [for (final c in cityNames(s.port)) ...?_byCity[c]];
    final stop = [for (final o in out.skip(i + 1)) if (!_sameCity(o.port, s.port)) o.at].firstOrNull ?? text.length;
    final near = _bare(text.substring(s.end, math.min(stop, math.min(text.length, s.end + 60))));
    final hit = [
      for (final a in l)
        if (_bare(a.name).split(RegExp(r'[^\p{L}]+', unicode: true)).any((w) =>
            w.length > 4 && !cityNames(a).join(' ').contains(w) && !const {'international', 'airport', 'metropolitan', 'regional', 'pierre'}.contains(w) && near.contains(w)))
          a
    ];
    final code = [for (final o in out) if (o.exact && (o.at - s.at).abs() < 60 && l.any((a) => a.icao == o.port.icao)) o.port].firstOrNull;
    if (code != null) {
      s.port = code;
      s.exact = true;
    } else if (hit.isNotEmpty) {
      s.port = hit.first;
      s.exact = true;
    } else {
      s.port = l.firstWhere((a) => named.contains(a.icao), orElse: () => s.port);
      s.weak = !named.contains(s.port.icao) && l.every((a) => a.size < 3);
    }
  }
  return out;
}

/// Words with a space before a number: "MR 1211", "OF 2".
const _wordCodes = {
  'MR', 'OF', 'NO', 'IF', 'TO', 'IN', 'ON', 'IS', 'IT', 'BY', 'OR', 'AN', 'PM', 'DE', 'LE', 'DU', 'EN', 'ET', 'UN', 'DI', 'DA', 'AL', 'EL', 'IM', 'ST', 'RD', 'CA', 'QC', 'NY',
  'GB', 'KG', 'KM', 'LB', 'TV', 'ID', 'CC', 'BW', 'HK', 'KK', 'NR', 'ZU', 'MO', 'WE', 'TH', 'PO', 'BP', 'CP', 'TX', 'VA', 'MA', 'SC', 'ND', 'SD', 'WA', 'IL', 'BC', 'NB',
};

/// These are words as well, but airlines fly under them: believed only close
/// to their places.
const _halfWords = {'MS', 'AT', 'AS', 'AM', 'LA', 'PC', 'TP', 'FR', 'SU', 'US', 'AB', 'CO', 'SA', 'TU', 'SO', 'FL', 'PA', 'ML', 'TW', 'NS', 'AI', 'SN', 'DL'};
final _flightBefore = RegExp(r'(?:FLIGHT|FLT|VOL|FLUG|VUELO|VOLO|ΠΤΉΣΗ|ΠΤΗΣΗ|رحلة|HINFLUG|RÜCKFLUG|UÇUŞ)(?: (?:NUMBER|NO\.?|NR\.?|NUMMER))?[ :#]{0,3}(?:[A-Z]{2}/)?$');

/// A flight number and every place where the ticket prints it.
class _Number {
  final String text;
  final List<String> calls;
  final List<(int, int)> at = [];
  bool sure = false;

  /// The airports of this number in the built-in list, if the ticket names both.
  (Airport, Airport)? route;
  String cs = '';
  _Number(this.text, this.calls);
}

/// What was found for one flight, and how far from its number it stands.
class _Found<T> {
  final T? what;
  final double cost;
  const _Found(this.what, this.cost);
}

/// Prices, streets and years also look like flight numbers, so a number that is
/// not in the list needs a place, a day and a word that speak for it.
List<_Number> _numbers(String t, List<_Spot> spots, List<(int, DateTime)> dates, List<(int, String)> times) {
  final out = <String, _Number>{};
  bool near(int at, int reach) =>
      {for (final s in spots) if (!s.weak && (s.at - at).abs() < reach) cityNames(s.port).firstOrNull ?? s.port.icao}.length > 1 &&
      (dates.any((d) => (d.$1 - at).abs() < reach) || times.any((d) => (d.$1 - at).abs() < reach));
  for (final m in RegExp(r'(?<![A-Z0-9])(?<![A-Z]/)([A-Z]{3}|[A-Z][A-Z0-9]|[0-9][A-Z])( ?-?)0{0,3}([1-9][0-9]{0,3})(?![0-9A-Z:/%]|[.,][0-9]| ?-[0-9]{3}| (?:H|HR|HRS|MIN|KG|LB|LBS|KM|PC|PCS)\b)').allMatches(t)) {
    // Gate B36 and seat 2A 14 look like flight numbers too.
    if (RegExp(r'(GATE|SEATS?|TERMINAL|ZONE|GROUP|ROW|PORTE|PUERTA|SITZ|SIEGE|AIRBUS|BOEING|AIRCRAFT)[ :]*$').hasMatch(t.substring(math.max(0, m.start - 12), m.start))) continue;
    final code = m[1]!, gap = m[2]!.isNotEmpty, n = '$code${m[3]}';
    if (code.length == 3 && (gap && !_flightBefore.hasMatch(t.substring(math.max(0, m.start - 22), m.start)) || !offline.airlines.containsKey(code))) continue;
    // A320 and B777 are aircraft.
    if (!gap && RegExp(r'^(A3(1[089]|2[01]|[3458]0|50)|B7[0-9]{1,2}|E1[79][05]|E[27]00|Q400|A2?20)$').hasMatch(n)) continue;
    final calls = [for (final c in offline.callsignsFor(n)) if (offline.airlineOf(c) != null && !_cargoOnly.contains(c.substring(0, 3))) c];
    if (calls.isEmpty && _gone[code] != null) calls.add('${_gone[code]}${m[3]}');
    (Airport, Airport)? route;
    var cs = calls.firstOrNull ?? '';
    for (final c in calls) {
      final s = [for (final x in offline.routes.find(c)) offline.airport(x)];
      for (var i = 0; i + 1 < s.length && route == null; i++) {
        final a = s[i], b = s[i + 1];
        if (a != null && b != null && spots.any((p) => _sameCity(p.port, a)) && spots.any((p) => _sameCity(p.port, b))) {
          route = (a, b);
          cs = c;
        }
      }
    }
    final said = _flightBefore.hasMatch(t.substring(math.max(0, m.start - 22), m.start));
    final row = RegExp('^ [A-Z] ?[0-3]?[0-9](?:$_monthText)').hasMatch(t.substring(m.end));
    if (route == null) {
      if (calls.isEmpty && !(said || row) || !said && !row && gap && _wordCodes.contains(code)) continue;
      if (!said && !row && RegExp(r'^(19|20)\d\d$').hasMatch(m[3]!)) continue;
      if (!near(m.start, said || row ? 420 : gap && _halfWords.contains(code) ? 110 : 170)) continue;
    } else if (gap && _wordCodes.contains(code) && !said && !row && !near(m.start, 260)) {
      continue;
    }
    final x = out[n] ??= _Number(n, calls)
      ..route = route
      ..cs = cs;
    x.at.add((m.start, m.end));
    x.sure = x.sure || said || row || route != null;
  }
  // Beside flights that are certain, a doubtful number is something else.
  if (out.values.any((x) => x.sure)) out.removeWhere((_, x) => !x.sure && x.text.length < 5);
  return out.values.toList();
}

const _cargoOnly = {'GEC'};

/// Flights in the words of a ticket or a booking.
///
/// Every ticket prints its own way: the day above the flight or behind it, the
/// cities before the number, after it or on both sides. But one ticket prints
/// all its flights in the same way. So each way is tried on all flights
/// together, and the one where everything stands closest is believed.
List<Trip> readTicketText(String raw, DateTime now, {Vague? vague}) {
  final text = _shortNames(raw
      .replaceAll(RegExp(r'[\s\u00a0\u202f\u200b\u200e\u200f]+'), ' ')
      .trim()
      // "10MAY 1 YULCDG HK1 2025 0940", as agencies see it on their screens.
      .replaceAllMapped(RegExp('((?:$_monthText)(?: ?[1-7])?) ([A-Z]{3})([A-Z]{3}) ?\\*?([A-Z]{2}[0-9]{1,2}) +([0-9]{3,4})([AP]?) +#?([0-9]{3,4})([AP]?)(?![0-9:])'), (m) {
        String time(String s, String half) => '${s.padLeft(4, '0').substring(0, 2)}:${s.substring(s.length - 2)}${half.isEmpty ? '' : ' ${half}M'}';
        return '${m[1]} ${m[2]} ${m[3]} ${m[4]} ${time(m[5]!, m[6]!)} ${time(m[7]!, m[8]!)}';
      })
      // "2.20 PM"
      .replaceAllMapped(RegExp(r'(?<![\d.,:])(1[0-2]|0?[1-9])\.([0-5]\d)(?= ?[AP]\.?M\b)', caseSensitive: false), (m) => '${m[1]}:${m[2]}')
      // "1025 hrs (10:25AM)": the same time twice, so one may be smudged.
      .replaceAllMapped(RegExp(r'(?<![\d:.,])(\d{3,4}) ?(?:hrs|hours|uhr)\b\.?(?: ?\( ?(\d{1,2})[:. ](\d{2}) ?([AP])M? ?\)?)?', caseSensitive: false), (m) {
        final h = int.tryParse(m[2] ?? '') ?? 0;
        if (h > 0 && h < 13 && int.parse(m[3]!) < 60) return '$h:${m[3]} ${m[4]!.toUpperCase()}M';
        final n = int.parse(m[1]!);
        return m[1]!.length == 4 && n < 2400 && n % 100 < 60 ? '${m[1]!.substring(0, 2)}:${m[1]!.substring(2)}' : m[0]!;
      })
      // "Singapore Airlines Limited (SQ) - 8913"
      .replaceAllMapped(RegExp('\\(([A-Z0-9]{2})\\) ?[-–—]? ?(?=[1-9][0-9]{0,3}(?![0-9:/.])(?! ?(?:$_monthText)))', caseSensitive: false),
          (m) => offline.callsignsFor('${m[1]}1').length > 1 ? 'Flight ${m[1]!.toUpperCase()} ' : m[0]!)
      // Airlines print times as 1830, which could also be a year.
      .replaceAllMapped(RegExp('( [A-Z] ?[0-3][0-9](?:$_monthText) |(?:ARRIVAL|DEPARTURE) TIME ?:? ?)([01][0-9]|2[0-3])([0-5][0-9])(?: ([01][0-9]|2[0-3])([0-5][0-9]))?(?![0-9:])'),
          (m) => '${m[1]}${m[2]}:${m[3]}${m[4] == null ? '' : ' ${m[4]}:${m[5]}'}')
      .replaceAllMapped(RegExp(r'(?<![\d.])([01]?\d|2[0-3])\.([0-5]\d)(?= ?(?:Uhr|h\b))'), (m) => '${m[1]}:${m[2]}'));
  final t = _upper(text);
  var spots = _spots(text);
  final refs = _refs(t), times = _times(t);
  final all = _dates(t, now, vague);
  // The day of paying or printing is not a day of travel.
  final travel = [for (final d in all) if (!_paper.hasMatch(t.substring(math.max(0, d.$1 - 40), d.$1))) d];
  final dates = travel.isEmpty ? all : travel;
  final list = _numbers(t, spots, dates, times);
  if (list.isEmpty || dates.isEmpty) return const [];
  spots = [for (final s in spots) if (!s.weak || list.any((n) => n.route != null && (_sameCity(n.route!.$1, s.port) || _sameCity(n.route!.$2, s.port)))) s];

  // The part of the text that belongs to one mention of a number.
  (int, int) room(_Number n, (int, int) at) {
    var low = math.max(0, at.$1 - 450), high = math.min(t.length, at.$2 + 700);
    for (final o in list) {
      if (o == n) continue;
      for (final x in o.at) {
        if (x.$2 <= at.$1) low = math.max(low, x.$2);
        if (x.$1 >= at.$2) high = math.min(high, x.$1);
      }
    }
    return (low, high);
  }

  // The same for all flights: 0 after the number, 1 before it, 2 around it.
  (int, List<_Found<T>>) best<T>(int ways, double missing, _Found<T>? Function(_Number n, (int, int) at, int low, int high, int way) look) {
    (int, List<_Found<T>>)? out;
    var sum = double.infinity;
    for (var way = 0; way < ways; way++) {
      final l = <_Found<T>>[];
      for (final n in list) {
        _Found<T>? here;
        for (final at in n.at) {
          final (low, high) = room(n, at);
          final f = look(n, at, low, high, way);
          if (f != null && (here == null || f.cost < here.cost)) here = f;
        }
        l.add(here ?? _Found<T>(null, n.route != null && T != DateTime ? missing / 3 : missing));
      }
      final s = l.fold(0.0, (m, f) => m + f.cost);
      if (s < sum) {
        sum = s;
        out = (way, l);
      }
    }
    return out!;
  }

  final pairs = <(_Spot, _Spot)>[
    for (var i = 1; i < spots.length; i++)
      if (!_sameCity(spots[i - 1].port, spots[i].port) && spots[i].at > spots[i - 1].end)
        if (RegExp(r"^\)?(?:[ -]{1,3}[A-ZÀ-Ý'’]{2,}){0,4} ?(?:\bTO|\bNACH|À|→|➔|✈|>) ?$").hasMatch(t.substring(spots[i - 1].end, spots[i].at)) &&
            RegExp(r'(?:LIGHT|LEG|SEGMENT|VOL|VUELO|VOLO|FLUG) ?[1-9][.: ]{1,3}(?:[^0-9.:>→➔✈]{0,24} )?$').hasMatch(t.substring(math.max(0, spots[i - 1].at - 40), spots[i - 1].at))) (spots[i - 1], spots[i])
  ];

  _Found<(_Spot, _Spot)>? places(_Number n, (int, int) at, int low, int high, int way) {
    final before = [for (final s in spots) if (s.at >= low && s.end <= at.$1) s], after = [for (final s in spots) if (s.at >= at.$2 && s.at < high) s];
    // "Flight 1: Berlin to Zurich" says the way in so many words. Which airport
    // of the city it is, the nearest place on the paper tells.
    if (pairs.where((p) => p.$2.at < at.$1 && p.$1.at >= low).lastOrNull case (final x, final y)) {
      _Spot sure(_Spot s) {
        final l = [for (final o in spots) if (o.exact && _sameCity(o.port, s.port)) o]..sort((a, b) => (a.at - at.$1).abs().compareTo((b.at - at.$1).abs()));
        return l.firstOrNull ?? s;
      }

      return _Found((sure(x), sure(y)), 60);
    }
    _Spot a, b;
    double cost;
    if (way == 0) {
      if (after.isEmpty) return null;
      a = after.first;
      final l = [for (final s in after) if (!_sameCity(s.port, a.port)) s];
      if (l.isEmpty) return null;
      b = l.first;
      cost = (b.at - at.$2).toDouble();
    } else if (way == 1) {
      if (before.isEmpty) return null;
      b = before.last;
      final l = [for (final s in before) if (!_sameCity(s.port, b.port)) s];
      if (l.isEmpty) return null;
      a = l.last;
      cost = (at.$1 - a.at).toDouble();
    } else {
      if (before.isEmpty) return null;
      a = before.last;
      final l = [for (final s in after) if (!_sameCity(s.port, a.port)) s];
      if (l.isEmpty) return null;
      b = l.first;
      cost = at.$1 - a.end + b.at - at.$2 + 40.0;
    }
    // The exact airport may stand a little further on, behind its city.
    _Spot exact(_Spot s) => s.exact ? s : [for (final o in spots) if (o.exact && o.at >= s.at && o.at - s.at < 70 && _sameCity(o.port, s.port)) o].firstOrNull ?? s;
    // A place below the heading "Flight 2:" is not one of flight 1.
    if (b.at > at.$2 && RegExp(r'\bF?LIGHT ?[1-9][.: ]{1,2}[^0-9]').hasMatch(t.substring(at.$2, b.at))) cost += 300;
    if (n.route case (final x, final y)?) {
      if (_sameCity(a.port, y) && _sameCity(b.port, x)) {
        cost += 100;
      } else if (!(_sameCity(a.port, x) && _sameCity(b.port, y))) {
        cost += 200;
      }
    }
    return _Found((exact(a), exact(b)), cost);
  }

  _Found<(int, String, String)>? clock(_Number n, (int, int) at, int low, int high, int way) {
    final before = [for (final x in times) if (x.$1 >= low && x.$1 < at.$1) x], after = [for (final x in times) if (x.$1 >= at.$2 && x.$1 < high) x];
    switch (way) {
      case 0 when after.length > 1:
        return _Found((after[0].$1, after[0].$2, after[1].$2), (after[1].$1 - at.$2).toDouble());
      case 0 when after.length == 1:
        return _Found((after[0].$1, after[0].$2, ''), after[0].$1 - at.$2 + 250.0);
      case 1 when before.length > 1:
        final l = before.length;
        return _Found((before[l - 2].$1, before[l - 2].$2, before[l - 1].$2), (at.$1 - before[l - 2].$1).toDouble());
      case 1 when before.length == 1:
        return _Found((before[0].$1, before[0].$2, ''), at.$1 - before[0].$1 + 250.0);
      case 2 when before.isNotEmpty && after.isNotEmpty:
        return _Found((before.last.$1, before.last.$2, after.first.$2), at.$1 - before.last.$1 + after.first.$1 - at.$2 + 60.0);
      default:
        return null;
    }
  }

  // A day above several flights counts for all of them.
  final shared = <_Number>{};
  _Found<DateTime>? day(_Number n, (int, int) at, int low, int high, int way) {
    if (way == 0) {
      final d = [for (final d in dates) if (d.$1 >= at.$2 && d.$1 < high) d].firstOrNull;
      return d == null ? null : _Found(d.$2, (d.$1 - at.$2).toDouble());
    }
    final d = [for (final d in dates) if (d.$1 < at.$1) d].lastOrNull;
    if (d == null) return null;
    final far = d.$1 < low;
    return _Found(d.$2, far ? 220.0 + math.min(500, at.$1 - d.$1) * .2 : (at.$1 - d.$1).toDouble());
  }

  final (_, where) = best(3, 1500, places);
  final (side, days) = best(2, 1500, day);
  // A time that stands right beside the day of another flight is not taken: no
  // time is better than a wrong one. A ticket can also name a flight again
  // further down, below another one; there the times are not its own either.
  bool foreign(int time, DateTime on) {
    final beside = <DateTime>{};
    var end = time;
    for (final d in dates.reversed) {
      if (d.$1 >= end) continue;
      if (!RegExp(r'^[^:]{5,28}?[^0-9A-Z:]{0,8}(?:AT)?[^0-9A-Z:]{0,3}$').hasMatch(t.substring(d.$1, end)) || end - d.$1 > 34) break;
      beside.add(d.$2);
      end = d.$1;
    }
    return beside.isNotEmpty && !beside.contains(on) && days.any((d) => beside.contains(d.what));
  }

  final (_, clocks) = best<(int, String, String)>(3, 900, (n, at, low, high, way) {
    final f = clock(n, at, low, high, way), on = days[list.indexOf(n)].what;
    if (f == null || on == null || days.length < 2) return f;
    if (foreign(f.what!.$1, on)) return null;
    return n.at.length < 2 || day(n, at, low, high, side)?.what == on ? f : _Found(f.what, f.cost + 400);
  });
  if (side == 1) {
    for (final n in list) {
      if (n.at.every((at) => !dates.any((d) => d.$1 < at.$1 && d.$1 >= room(n, at).$1))) shared.add(n);
    }
  }
  final order = [for (var i = 0; i < list.length; i++) i]..sort((a, b) => list[a].at.first.$1.compareTo(list[b].at.first.$1));
  final out = <Trip>[];
  for (final i in order) {
    final n = list[i];
    var on = days[i].what ?? (days.length == 1 ? null : dates.firstOrNull?.$2);
    if (on == null) continue;
    Airport from, to;
    if (where[i].what case (final a, final b)?) {
      (from, to) = (a.port, b.port);
      if (n.route case (final x, final y)?) {
        // The list knows which airport of the city; the ticket, which way.
        if (_sameCity(from, x) && _sameCity(to, y)) {
          (from, to) = (a.exact ? from : x, b.exact ? to : y);
        } else if (_sameCity(from, y) && _sameCity(to, x)) {
          (from, to) = (a.exact ? from : y, b.exact ? to : x);
        } else if (where[i].cost > 480) {
          (from, to) = (x, y);
        }
      }
    } else if (n.route case final r?) {
      (from, to) = r;
    } else {
      continue;
    }
    final c = clocks[i].what, last = out.lastOrNull;
    // After a change of planes some tickets tell only "Sat", not the day.
    if (c != null) {
      if (_weekdayOfTime(t, c.$1) case final w? when w != on.weekday) {
        final base = last != null ? DateTime.parse(last.day) : on;
        for (var k = 0; k < 4; k++) {
          final x = DateTime(base.year, base.month, base.day + k);
          if (x.weekday == w) {
            on = x;
            break;
          }
        }
      } else if (last != null && shared.contains(n) && dayKey(on) == last.day && last.to == from.icao && last.arr.isNotEmpty) {
        // The first flight lands on the next day, so this one leaves then too.
        final late = last.arr.compareTo(last.dep) < 0;
        if (late || c.$2.compareTo(last.arr) < 0) on = DateTime(on.year, on.month, on.day + 1);
      }
    }
    var cs = n.cs;
    if (n.calls.length > 1 && n.route == null) cs = n.calls.firstWhere((c) => offline.routes.find(c).isNotEmpty, orElse: () => cs);
    final trip = Trip(cs, dayKey(on!), c?.$2 ?? '', c?.$3 ?? '', _atThatTime(from.icao, on), _atThatTime(to.icao, on),
        ref: _nearRef(refs, n.at.first.$1));
    if (!out.any((x) => x.key == trip.key)) out.add(trip);
  }
  out.sort((a, b) => '${a.day} ${a.dep}'.compareTo('${b.day} ${b.dep}'));
  // A seat is believed only when there is one flight and one seat.
  final seats = {for (final m in RegExp(r'(?:SEAT|ASIENTO|SIÈGE|POSTO|SITZ)[ :]{1,3}0?([1-9][0-9]?[A-K])(?![A-Z0-9])').allMatches(t)) m[1]!};
  if (out.length == 1) {
    // Two terminals for one flight are always written in the order of the way.
    // One alone could be either, so it is left out.
    final terms = [for (final m in RegExp(r'(?<![A-Z])TERMINAL[ :]{1,3}([1-9][0-9]?[A-Z]?|[A-Z])(?![A-Z0-9])').allMatches(t)) m[1]!];
    final two = terms.length == 2 && terms[0] != terms[1];
    return [out.first.copy(seat: seats.length == 1 ? seats.first : null, term: two ? terms[0] : null, termIn: two ? terms[1] : null)];
  }
  return out;
}

/// The reference that stands before a flight, or the only one there is.
String _nearRef(List<(int, String)> l, int at) {
  if ({for (final r in l) r.$2}.length == 1) return l.first.$2;
  String out = '';
  for (final r in l) {
    if (r.$1 < at) out = r.$2;
  }
  return out.isEmpty && l.isNotEmpty ? l.first.$2 : out;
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
    for (final r in [q, turnGrey(q)]) {
      final s = read(r);
      if (s != null && s.isNotEmpty) out.add(s);
      if (out.any((s) => RegExp(r'^[MS][1-4]').hasMatch(s) && s.length > 57)) return out.toList();
    }
  }
  return out.toList();
}

/// Printed words in a picture, read on the device by Tesseract. Empty when
/// that is not possible here.
///
/// [mode] is Tesseract's own number: 3 looks for columns, 6 goes row by row,
/// as the rows of a table want it.
Future<String> readWords(Uint8List picture, {int mode = 3}) async {
  try {
    // A Mac and Windows read printed words by themselves.
    if (Platform.isMacOS || Platform.isWindows) {
      // Windows takes the two points of a time for one.
      return (await Native.words(picture, '', mode)).replaceAllMapped(RegExp(r'(\d)[•·](\d\d)\b'), (m) => '${m[1]}:${m[2]}');
    }
    final dir = Directory('${(await getApplicationSupportDirectory()).path}/ocr/tessdata');
    final data = File('${dir.path}/eng.traineddata');
    final want = await rootBundle.load('assets/ocr/eng.traineddata');
    if (!await data.exists() || await data.length() != want.lengthInBytes) {
      await dir.create(recursive: true);
      await data.writeAsBytes(want.buffer.asUint8List(want.offsetInBytes, want.lengthInBytes), flush: true);
    }
    if (Platform.isAndroid) return await Native.words(picture, dir.parent.path, mode);
    final f = File('${Directory.systemTemp.path}/st-${DateTime.now().microsecondsSinceEpoch}.png');
    try {
      await f.writeAsBytes(picture, flush: true);
      final r = await Process.run('tesseract', [f.path, 'stdout', '--tessdata-dir', dir.path, '-l', 'eng', '--psm', '$mode'],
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
  final (d, w, h) = await _pixels(b, (most) => (most < 1700 ? math.min(most * 2, 2400) : math.min(most, 3200)).toDouble());
  return _png(d, w, h);
}

/// The colours of a picture file as red, green, blue and clearness, its longer
/// side as [size] says. A Mac opens it by itself: the way through
/// the graphics chip came back empty on some older ones.
Future<(Uint8List, int, int)> _pixels(Uint8List b, double Function(int most) size) async {
  if (Platform.isMacOS) {
    final most = await Native.sizeOf(b);
    if (most > 0) {
      if (await Native.pixels(b, size(most).round()) case final x?) return x;
    }
  }
  final buffer = await ui.ImmutableBuffer.fromUint8List(b);
  final info = await ui.ImageDescriptor.encoded(buffer);
  final most = math.max(info.width, info.height), k = size(most) / most;
  final c = await info.instantiateCodec(targetWidth: (info.width * k).round(), targetHeight: (info.height * k).round());
  final img = (await c.getNextFrame()).image;
  final d = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
  final out = (d, img.width, img.height);
  img.dispose();
  return out;
}

/// The grey values of a picture file, its longer side as [size] says.
Future<Grey> _greyOf(Uint8List b, double Function(int most) size) async {
  final (d, w, h) = await _pixels(b, size);
  return _grey(d, w, h, false);
}

Future<List<String>> _picture(Uint8List b) async => compute(scanGrey, await _greyOf(b, (most) => math.min(2000, most).toDouble()));

/// The words of a cleaned copy, row by row. With [turns] the picture is turned
/// by so many quarters first.
Future<String> _cleanWords(Grey g, [int turns = 0]) async {
  for (var i = 0; i < turns; i++) {
    g = turnGrey(g);
  }
  final (w, h, d) = await compute(cleanGrey, g);
  final px = Uint8List(w * h * 4);
  for (var i = 0, p = 0; i < d.length; i++, p += 4) {
    px[p] = px[p + 1] = px[p + 2] = d[i];
    px[p + 3] = 255;
  }
  return readWords(await _png(px, w, h), mode: 6);
}

final _ticketWords = RegExp(r'flight|airport|depart|arriv|booking|passenger|airline|ticket|terminal|boarding|\b20[0-3]\d\b', caseSensitive: false);

/// A photo is read twice, cleaned and as it is; then the two can be compared.
Future<List<String>> readPhoto(Uint8List b) async {
  final g = await _greyOf(b, (most) => (most < 1700 ? math.min(most * 2, 2400) : math.min(most, 2600)).toDouble());
  final l = [await _cleanWords(g), await readWords(await _forWords(b))];
  if (l.any((s) => _ticketWords.allMatches(s).length > 1)) return l;
  // Nothing that looks like a ticket: perhaps the page lies on its side.
  for (final turns in const [1, 3, 2]) {
    final s = await _cleanWords(g, turns);
    if (_ticketWords.allMatches(s).length > 1) return [s];
  }
  return l;
}

/// Whether two short words differ by one letter: changed, added or lost.
bool _oneOff(String a, String b) {
  if (a.length == b.length) return [for (var i = 0; i < a.length; i++) if (a[i] != b[i]) i].length == 1;
  final (s, l) = a.length < b.length ? (a, b) : (b, a);
  return l.length - s.length == 1 && [for (var i = 0; i < l.length; i++) l.substring(0, i) + l.substring(i + 1)].contains(s);
}

/// Letters that a photo mixes up.
const _alike = ['EF', 'OQ0DCGU', 'B8R', 'S5', 'I1LJT', 'Z27', 'VYU', 'MNH', 'PRF', 'A4', 'G6', 'KX'];

/// The flights out of several readings of the same paper, and the words they
/// came from. The fuller reading counts; the other fills what it misses.
(List<Trip>, String) joinReadings(List<String> texts, DateTime now, {Vague? vague}) {
  if (texts.isEmpty) return (const [], '');
  List<(List<Trip>, String, Vague)> read(List<String> l) => [for (final s in l) if (<String, List<int>>{} case final Vague v) (readTicketText(s, now, vague: v), s, v)];
  var all = read(texts);
  if (texts.length > 1) {
    // "EFW 2742" in one reading is the "EW 2742" of the other.
    final seen = <(String, String)>{
      for (final x in all)
        for (final t in x.$1)
          if (RegExp(r'^([A-Z]{3})(\d+)$').firstMatch(t.callsign) case final m?)
            if (offline.airlines[m[1]]?.iata case final code? when code.length == 2) (code, m[2]!)
    };
    final better = [
      for (final s in texts)
        seen.fold(s, (s, n) => RegExp('(?<![A-Z0-9])${n.$1} ?${n.$2}(?![0-9])').hasMatch(s)
            ? s
            : s.replaceAllMapped(RegExp('(?<![A-Za-z0-9])([A-Z0-9]{1,3}) ?${n.$2}(?![0-9:/.,])'), (m) => _oneOff(m[1]!, n.$1) ? '${n.$1} ${n.$2}' : m[0]!))
    ];
    if (!listEquals(better, texts)) all = read(texts = better);
  }
  int worth(List<Trip> l) => l.fold(0, (n, t) => n + 2 + (t.dep.isEmpty ? 0 : 1) + (t.arr.isEmpty ? 0 : 1) + (offline.routes.find(t.callsign).isEmpty ? 0 : 1));
  var best = all.first;
  for (final x in all.skip(1)) {
    if (worth(x.$1) > worth(best.$1)) best = x;
  }
  // How often each airline is on this paper, by its letters.
  final often = <String, int>{};
  String letters(String cs) => cs.length < 4 ? '' : offline.airlines[cs.substring(0, 3)]?.iata ?? '';
  for (final x in all) {
    for (final t in x.$1.where((t) => t.callsign.length > 3)) {
      final k = t.callsign.substring(0, 3), home = world.countryOfAirline(offline.airlines[k]);
      // Nearly every flight begins or ends in the country of its airline.
      often[k] = (often[k] ?? 0) + 1 + (home != null && (home == offline.airport(t.from)?.country || home == offline.airport(t.to)?.country) ? 2 : 0);
    }
  }

  // An airline that the paper names in full is surely the one.
  final words = plain(texts.join(' ').replaceAll(RegExp(r'\s+'), ' '));
  for (final k in often.keys.toList()) {
    if (offline.airlines[k]?.name case final n? when n.length > 5 && words.contains(plain(n))) often[k] = often[k]! + 3;
  }

  /// "FW 2742" beside "EW 2751" was EW as well: one letter that looks alike.
  Trip mended(Trip t) {
    final own = letters(t.callsign);
    final known = offline.routes.find(t.callsign);
    if (own.isEmpty || known.contains(t.from) && known.contains(t.to)) return t;
    for (final e in often.entries) {
      final o = letters('${e.key}1');
      if (e.value <= (often[t.callsign.substring(0, 3)] ?? 0) || o == own || o.length != 2) continue;
      final a = [for (var i = 0; i < 2; i++) if (o[i] != own[i]) i];
      if (a.length == 1 && _alike.any((s) => s.contains(o[a.first]) && s.contains(own[a.first]))) return t.renamed('${e.key}${t.callsign.substring(3)}');
    }
    return t;
  }

  final out = [for (final t in best.$1) mended(t)];
  vague?.addAll(best.$3);
  for (final x in all) {
    if (identical(x, best)) continue;
    final codes = {for (final r in _refs(_upper(x.$2.replaceAll(RegExp(r'\s+'), ' ')))) r.$2};
    for (var i = 0; i < out.length; i++) {
      final t = out[i], o = x.$1.where((o) => mended(o).callsign == t.callsign && o.day == t.day).firstOrNull;
      // A booking code has no sense by which to notice a wrong letter. When
      // the readings do not agree on it, it is left out.
      final ref = t.ref.isEmpty ? (codes.length == 1 ? codes.first : '') : codes.isEmpty || codes.contains(t.ref) ? t.ref : '';
      out[i] = t.copy(dep: t.dep.isEmpty ? o?.dep : null, arr: t.arr.isEmpty ? o?.arr : null, seat: t.seat.isEmpty ? o?.seat : null, ref: ref);
    }
    for (final o in x.$1.map(mended)) {
      if (o.dep.isEmpty || o.arr.isEmpty || out.any((t) => t.callsign == o.callsign || t.day == o.day && (t.from == o.from || t.to == o.to || t.dep == o.dep) || t.from == o.from && t.to == o.to && t.dep == o.dep)) continue;
      out.add(o);
      if (x.$3[o.day] case final y?) vague?[o.day] = y;
    }
  }
  out.sort((a, b) => '${a.day} ${a.dep}'.compareTo('${b.day} ${b.dep}'));
  return (out, best.$2);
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

/// A PNG file made here, without the graphics chip. With [bgr] blue comes first.
Future<Uint8List> _png(Uint8List px, int w, int h, {bool bgr = false}) => compute(pngOf, (px, w, h, bgr));

Uint8List pngOf((Uint8List, int, int, bool) q) {
  final (px, w, h, bgr) = q;
  final rows = Uint8List((w * 3 + 1) * h), r = bgr ? 2 : 0;
  for (var y = 0, o = 0, p = 0; y < h; y++) {
    // Each row tells how much it differs from the left: that packs better.
    rows[o++] = 1;
    var a = 0, b = 0, c = 0;
    for (var x = 0; x < w; x++, p += 4) {
      // Clear parts become white paper.
      final white = 255 - px[p + 3], u = px[p + r] + white, v = px[p + 1] + white, z = px[p + 2 - r] + white;
      rows[o++] = u - a;
      rows[o++] = v - b;
      rows[o++] = z - c;
      a = u;
      b = v;
      c = z;
    }
  }
  final out = BytesBuilder()..add(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  void part(String name, List<int> d) {
    final l = Uint8List(d.length + 12), v = ByteData.sublistView(l)..setUint32(0, d.length);
    l.setAll(4, name.codeUnits);
    l.setAll(8, d);
    var c = 0xFFFFFFFF;
    for (var i = 4; i < l.length - 4; i++) {
      c = _crc[(c ^ l[i]) & 255] ^ (c >> 8);
    }
    v.setUint32(l.length - 4, c ^ 0xFFFFFFFF);
    out.add(l);
  }

  final head = ByteData(13)..setUint32(0, w)..setUint32(4, h)..setUint8(8, 8)..setUint8(9, 2);
  part('IHDR', head.buffer.asUint8List());
  part('IDAT', ZLibCodec(level: 1).encode(rows));
  part('IEND', const []);
  return out.takeBytes();
}

final _crc = [
  for (var n = 0; n < 256; n++)
    () {
      var c = n;
      for (var k = 0; k < 8; k++) {
        c = c.isOdd ? 0xEDB88320 ^ (c >> 1) : c >> 1;
      }
      return c;
    }()
];

Future<(List<String>, List<String>)> _pdf(Uint8List b) async {
  await pdfrxFlutterInitialize();
  final doc = await PdfDocument.openData(b);
  final codes = <String>[], words = StringBuffer(), again = StringBuffer();
  var scanned = false;
  try {
    for (final (i, page) in doc.pages.take(40).indexed) {
      final t = await page.loadText();
      final here = t?.fullText ?? '';
      words.write('$here\n');
      again.write('$here\n');
      if (i >= 8) continue;
      final k = (here.trim().length < 25 ? 1800 : 1500) / page.width;
      final img = await page.render(
          fullWidth: page.width * k, fullHeight: page.height * k, backgroundColor: 0xFFFFFFFF);
      if (img == null) continue;
      final px = Uint8List.fromList(img.pixels), g = _grey(px, img.width, img.height, true);
      // A scanned page is only a picture.
      if (here.trim().length < 25) {
        scanned = true;
        words.write('${await _cleanWords(g)}\n');
        again.write('${await readWords(await _png(px, img.width, img.height, bgr: true))}\n');
      }
      img.dispose();
      codes.addAll(await compute(scanGrey, g));
    }
  } finally {
    await doc.dispose();
  }
  return (codes, [words.toString(), if (scanned) again.toString()]);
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
  var codes = <String>[], texts = const <String>[];
  if (starts(const [0x25, 0x50, 0x44, 0x46])) {
    (codes, texts) = await _pdf(b);
  } else if (starts(const [0x50, 0x4b, 3, 4])) {
    final (c, w) = _wallet(b);
    (codes, texts) = (c, [w]);
  } else {
    try {
      codes = await _picture(b);
      if (codes.every((c) => readTripCode(c).isEmpty)) texts = await readPhoto(b);
    } catch (_) {
      if (b.length > 2000000) throw NotATicket();
      texts = [utf8.decode(b, allowMalformed: true)];
    }
  }
  // A trip shared from another PilgrimWings, as a message or as a code.
  for (final c in [...texts, ...codes]) {
    final l = readTripCode(c);
    if (l.isNotEmpty) return (l, const <String>[]);
  }
  final Vague a = {}, z = {};
  final passes = [for (final c in codes) ...readPass(c, at, vague: a)];
  final (text, words) = joinReadings(texts, at, vague: z);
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
