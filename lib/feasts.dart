// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'app.dart';
import 'i18n.dart';
import 'pilgrim.dart';
import 'screens/timeline.dart' show landingOf;
import 'store.dart';

/// Orthodox Easter on the civil calendar, 1900 to 2099.
DateTime pascha(int y) {
  final d = (19 * (y % 19) + 15) % 30, e = (2 * (y % 4) + 4 * (y % 7) + 6 * d + 6) % 7;
  return DateTime(y, 3, 22 + d + e + 13);
}

/// The day on which a holy place keeps its feast.
class Feast {
  final Holy place;
  final List<String> _names;

  /// Days from Pascha, or a month and a day.
  final int? move;
  final int month, day;

  /// n: a day of the civil calendar. o: a day of the old calendar, 13 days
  /// later on the civil one until 2100. g: Saint George and Saint Mark, who
  /// wait until after Pascha.
  final String kind;
  const Feast(this.place, this._names, this.kind, {this.move, this.month = 0, this.day = 0});

  static List<String> _langs = const [];
  String get name {
    final i = _langs.indexOf(lang);
    return _names[i < 0 ? 0 : i];
  }

  DateTime inYear(int y) {
    if (move case final n?) {
      final p = pascha(y);
      return DateTime(p.year, p.month, p.day + n);
    }
    if (kind == 'o') return DateTime(y, month, day + 13);
    final d = DateTime(y, month, day);
    if (kind != 'g') return d;
    final p = pascha(y), first = DateTime(p.year, p.month, p.day + (day == 23 ? 1 : 2));
    return d.isBefore(first) ? first : d;
  }

  /// The next one, today included.
  DateTime next(DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    // A feast of the end of December on the old calendar falls in January.
    for (final y in [today.year - 1, today.year, today.year + 1]) {
      final d = inYear(y);
      if (!d.isBefore(today)) return d;
    }
    return inYear(today.year + 2);
  }

  static Map<String, Feast> _of = const {};
  static Iterable<Feast> get all => _of.values;
  static Feast? of(Holy h) => _of[h.name];

  static Future<void> load() async {
    final j = jsonDecode(await rootBundle.loadString('assets/feasts.json')) as Map;
    _langs = [for (final l in j['langs'] as List) '$l'];
    final names = {for (final e in (j['names'] as Map).entries) e.key: [for (final n in e.value as List) '$n']};
    final places = {for (final h in pilgrim.all) h.name: h};
    _of = {
      for (final a in j['at'] as List)
        if (places[a[0]] case final h?)
          h.name: a[2] is int
              ? Feast(h, names[a[1]]!, '${a[3]}', move: a[2] as int)
              : Feast(h, names[a[1]]!, '${a[3]}', month: int.parse('${a[2]}'.substring(0, 2)), day: int.parse('${a[2]}'.substring(3))),
    };
  }

  /// The coming feasts among [places], the next one first.
  static List<(Feast, DateTime)> coming(Iterable<Holy> places, DateTime now, {int days = 400}) {
    final end = now.add(Duration(days: days));
    return [
      for (final h in places)
        if (of(h) case final f?)
          if (f.next(now) case final d when d.isBefore(end)) (f, d)
    ]..sort((a, b) => a.$2.compareTo(b.$2));
  }
}

/// What a person may meet: the feasts close to home in the next two weeks, and
/// those close to where a trip leads, while one is there. The third says for
/// which trip.
List<(Feast, DateTime, Trip?)> feastsAround(DateTime now, {List<Trip>? trips, bool home = true}) {
  final places = store.layers.contains('catholic') ? pilgrim.all : pilgrim.places;
  final out = <String, (Feast, DateTime, Trip?)>{};
  for (final t in trips ?? store.trips) {
    // The day on which one arrives there, on the calendar of that place: after a
    // night in the air it is not the day of the ticket.
    final b = offline.airport(t.to), land = landingOf(t), there = b == null || land == null ? null : zoneTime(b, land);
    final come = there == null ? DateTime.tryParse(t.day) : DateTime(there.year, there.month, there.day);
    if (b == null || come == null || come.difference(now).inDays > 200) continue;
    // Until the next flight out of there, or ten days.
    var end = come.add(const Duration(days: 10));
    for (final x in store.trips) {
      final d = DateTime.tryParse(x.day);
      if (x.who == t.who && x.from == t.to && d != null && d.isAfter(come) && d.isBefore(end)) end = d;
    }
    for (final (h, _) in pilgrim.near(b.at, 120, places)) {
      final f = Feast.of(h);
      if (f == null) continue;
      final d = f.next(come);
      if (!d.isAfter(end) && !d.isBefore(DateTime(now.year, now.month, now.day))) out[h.name] ??= (f, d, t);
    }
  }
  final own = home ? offline.airport(store.homePort) : null;
  if (own != null) {
    for (final (h, _) in pilgrim.near(own.at, 120, places)) {
      final f = Feast.of(h);
      if (f != null && f.next(now).difference(now).inDays < 14) out[h.name] ??= (f, f.next(now), null);
    }
  }
  return out.values.toList()..sort((a, b) => a.$2.compareTo(b.$2));
}
