// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/services.dart' show rootBundle;

import 'geo.dart';
import 'i18n.dart';

/// A holy place, built into the app.
class Holy {
  final String kind, name, country, text, scripture;
  final double lat, lon;
  final int rank;
  late final Offset pos = project(lat, lon);

  /// The name and the words in other languages, for places outside the book.
  final Map? own;
  Holy(this.kind, this.name, this.country, this.lat, this.lon, this.rank, this.text, this.scripture, {this.own});

  /// A place can belong to several kinds: Saint Paul taught in Ephesus, and the
  /// Third Ecumenical Council met there.
  static const _also = {'Ephesus': {'council'}};
  Set<String> get sorts => {kind, ...?_also[name]};

  /// A Catholic holy place: shown only by its own switch, with a Latin cross.
  bool get latin => kind == 'catholic';
  String get about => latin ? 'Catholic holy places' : kinds[kind]!;
  LatLon get at => LatLon(lat, lon);

  /// Its number in the book of places, which every language shares.
  late final int number;

  /// The name, the words and the passage in the language of the app. [name]
  /// stays English, because the visited places are remembered by it.
  String get title => own != null ? own?[lang]?[0] as String? ?? name : _book?['places'][number][0] as String? ?? name;
  String get words => own != null ? own?[lang]?[1] as String? ?? text : _book?['places'][number][1] as String? ?? text;
  String get passage => passageText(scripture);

  static const kinds = {
    'bible': 'Places of the Bible',
    'council': 'Ecumenical Councils',
    'monastery': 'Monasteries',
    'church': 'Churches and saints',
  };
}

/// One of the seven Ecumenical Councils.
class Council {
  final int year;
  final String place;
  final Map _words;
  const Council(this.year, this.place, this._words);
  String get which => '${(_words[lang] ?? _words['en'])[0]}';
  String get faith => '${(_words[lang] ?? _words['en'])[1]}';
  static List<Council> all = const [];
}

final Map<String, Map> _books = {};
Map? get _book => _books[lang];

/// "Acts 27:39-28:10" the way the Bible of each language writes it.
String passageText(String s) {
  final names = _book?['books'] as Map?;
  if (names == null || s.isEmpty) return s;
  return s.split(', ').map((p) {
    final m = RegExp(r'^(.*?)(?: (\d[\d:\-]*))?$').firstMatch(p)!;
    final n = m[2] ?? '';
    return '${names[m[1]] ?? m[1]} ${lang == 'de' ? n.replaceAll(':', ',') : lang == 'ar' && n.isNotEmpty ? '\u2066$n\u2069' : n}'.trim();
  }).join(lang == 'ar' ? '، ' : '; ');
}

/// A journey from the Scriptures, stop by stop.
class HolyWay {
  final String name, scripture, text;
  final List<(String, LatLon)> stops;
  final int number;
  final Map? own;
  const HolyWay(this.name, this.scripture, this.text, this.stops, this.number, {this.own});
  String get title => own != null ? _own(0) ?? name : _book?['journeys'][number][0] as String? ?? name;
  String get words => own != null ? _own(1) ?? text : _book?['journeys'][number][1] as String? ?? text;
  String get passage => passageText(scripture);
  String? _own(int i) => (own?[lang] as List?)?[i] as String?;
  static Map _more = const {};
  static String stop(String s) => _book?['stops'][s] as String? ?? _more[s]?[lang] as String? ?? s;
}

class Pilgrim {
  final List<Holy> places;
  final List<HolyWay> ways;

  /// The holy places of the Catholics and their great walk: a guest list for
  /// travellers, never mixed with the Orthodox one.
  final List<Holy> catholic;
  final List<HolyWay> walks;

  /// The ways that Orthodox pilgrims walk today.
  final List<HolyWay> paths;
  const Pilgrim(this.places, this.ways, [this.catholic = const [], this.walks = const [], this.paths = const []]);

  List<Holy> get all => [...places, ...catholic];

  /// What the switches of the map ask for. A place that both have is shown once.
  /// [kinds] are the chosen kinds of Orthodox places; empty means all.
  List<Holy> shown(Set<String> layers, [Set<String> kinds = const {}]) {
    final a = layers.contains('pilgrim'), b = layers.contains('catholic');
    if (!b && kinds.isEmpty) return a ? places : const [];
    if (!a) return b ? catholic : const [];
    final key = '$b ${(kinds.toList()..sort()).join(' ')}';
    if (key == _key) return _both!;
    _key = key;
    return _both = [
      for (final h in places)
        if (kinds.isEmpty || h.sorts.any(kinds.contains))
          if (!b || !same.containsKey(h.name)) h,
      if (b) ...catholic,
    ];
  }

  /// One and the same place in both lists. Being close is not enough: two houses
  /// can stand side by side, as in Harissa.
  static const same = {
    "Rome, Saint Peter's": "Vatican, Saint Peter's Basilica",
    'Compostela': 'Santiago de Compostela, Cathedral',
  };

  /// The entry of the other list for the same place.
  Holy? other(Holy h) {
    final n = h.latin ? same.entries.where((e) => e.value == h.name).firstOrNull?.key : same[h.name];
    return n == null ? null : (h.latin ? places : catholic).where((x) => x.name == n).firstOrNull;
  }

  static List<Holy>? _both;
  static String _key = '-';

  static Future<Pilgrim> load() async {
    _key = '-';
    final j = jsonDecode(await rootBundle.loadString('assets/pilgrim.json')) as Map;
    final c = jsonDecode(await rootBundle.loadString('assets/catholic.json')) as Map;
    final g = jsonDecode(await rootBundle.loadString('assets/walks.json')) as Map;
    HolyWay._more = {...c['stops'] as Map, ...g['stops'] as Map};
    Council.all = [for (final x in jsonDecode(await rootBundle.loadString('assets/councils.json')) as List) Council(x[0] as int, '${x[1]}', x[2] as Map)];
    double n(dynamic v) => (v as num).toDouble();
    List<HolyWay> walked(Map m) => [
          for (final (i, w) in (m['ways'] as List).indexed)
            HolyWay(w[0], '', w[1], [for (final s in w[2] as List) ('${s[0]}', LatLon(n(s[1]), n(s[2])))], i, own: w[3] as Map)
        ];
    for (final l in languages.keys) {
      if (l != 'en') _books[l] = jsonDecode(await rootBundle.loadString('assets/pilgrim/$l.json')) as Map;
    }
    return Pilgrim([
      for (final (i, p) in (j['places'] as List).indexed) Holy(p[0], p[1], p[2], n(p[3]), n(p[4]), p[5], p[6], p[7])..number = i,
      // Old places in the West, from the time when the Church was one.
      for (final p in c['early'] as List) Holy('church', p[0], p[1], n(p[2]), n(p[3]), p[4], p[5], '', own: p[6] as Map)
    ]..sort((a, b) => a.rank.compareTo(b.rank)), [
      for (final (i, w) in (j['journeys'] as List).indexed)
        HolyWay(w[0], w[1], w[2],
            [for (final s in w[3] as List) ('${s[0]}', LatLon(n(s[1]), n(s[2])))], i)
    ], [
      for (final p in c['places'] as List) Holy('catholic', p[0], p[1], n(p[2]), n(p[3]), p[4], p[5], '', own: p[6] as Map)
    ], walked(c), walked(g));
  }

  /// One place for every day of the year.
  Holy ofDay(DateTime d) => places[DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000 % places.length];

  List<(Holy, double)> near(LatLon p, double km, [List<Holy>? among]) => [
        for (final h in among ?? places)
          if ((h.lat - p.lat).abs() * 111 < km)
            if (distanceKm(h.at, p) case final d when d < km) (h, d)
      ]..sort((a, b) => a.$2.compareTo(b.$2));
}

Pilgrim pilgrim = const Pilgrim([], []);

/// The Orthodox cross in a field of [s] by [s]. A [latin] one has a single
/// bar and is only for Catholic places. The slanted bar for the feet
/// is raised on the viewer's left, on the side of the penitent thief.
void paintCross(Canvas canvas, Offset c, double s, Color color, {bool latin = false}) {
  final p = Paint()
    ..color = color
    ..strokeWidth = math.max(1.1, s * .11)
    ..strokeCap = StrokeCap.butt;
  void bar(double x0, double y0, double x1, double y1) =>
      canvas.drawLine(c + Offset(x0 * s, y0 * s), c + Offset(x1 * s, y1 * s), p);
  bar(0, -.5, 0, .5);
  if (latin) return bar(-.3, -.17, .3, -.17);
  bar(-.14, -.34, .14, -.34);
  bar(-.3, -.14, .3, -.14);
  bar(-.17, .16, .17, .3);
}
