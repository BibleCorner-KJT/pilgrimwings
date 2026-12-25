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
  Holy(this.kind, this.name, this.country, this.lat, this.lon, this.rank, this.text, this.scripture);
  LatLon get at => LatLon(lat, lon);

  /// Its number in the book of places, which every language shares.
  late final int number;

  /// The name, the words and the passage in the language of the app. [name]
  /// stays English, because the visited places are remembered by it.
  String get title => _book?['places'][number][0] as String? ?? name;
  String get words => _book?['places'][number][1] as String? ?? text;
  String get passage => passageText(scripture);

  static const kinds = {
    'bible': 'Places of the Bible',
    'council': 'Ecumenical Councils',
    'monastery': 'Monasteries',
    'church': 'Churches and saints',
  };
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
  const HolyWay(this.name, this.scripture, this.text, this.stops, this.number);
  String get title => _book?['journeys'][number][0] as String? ?? name;
  String get words => _book?['journeys'][number][1] as String? ?? text;
  String get passage => passageText(scripture);
  static String stop(String s) => _book?['stops'][s] as String? ?? s;
}

class Pilgrim {
  final List<Holy> places;
  final List<HolyWay> ways;
  const Pilgrim(this.places, this.ways);

  static Future<Pilgrim> load() async {
    final j = jsonDecode(await rootBundle.loadString('assets/pilgrim.json')) as Map;
    double n(dynamic v) => (v as num).toDouble();
    for (final l in languages.keys) {
      if (l != 'en') _books[l] = jsonDecode(await rootBundle.loadString('assets/pilgrim/$l.json')) as Map;
    }
    return Pilgrim([
      for (final (i, p) in (j['places'] as List).indexed) Holy(p[0], p[1], p[2], n(p[3]), n(p[4]), p[5], p[6], p[7])..number = i
    ]..sort((a, b) => a.rank.compareTo(b.rank)), [
      for (final (i, w) in (j['journeys'] as List).indexed)
        HolyWay(w[0], w[1], w[2],
            [for (final s in w[3] as List) ('${s[0]}', LatLon(n(s[1]), n(s[2])))], i)
    ]);
  }

  /// One place for every day of the year.
  Holy ofDay(DateTime d) => places[DateTime.utc(d.year, d.month, d.day).millisecondsSinceEpoch ~/ 86400000 % places.length];

  List<(Holy, double)> near(LatLon p, double km) => [
        for (final h in places)
          if ((h.lat - p.lat).abs() * 111 < km)
            if (distanceKm(h.at, p) case final d when d < km) (h, d)
      ]..sort((a, b) => a.$2.compareTo(b.$2));
}

Pilgrim pilgrim = const Pilgrim([], []);

/// The Orthodox cross in a field of [s] by [s]. The slanted bar for the feet
/// is raised on the viewer's left, on the side of the penitent thief.
void paintCross(Canvas canvas, Offset c, double s, Color color) {
  final p = Paint()
    ..color = color
    ..strokeWidth = math.max(1.1, s * .11)
    ..strokeCap = StrokeCap.butt;
  void bar(double x0, double y0, double x1, double y1) =>
      canvas.drawLine(c + Offset(x0 * s, y0 * s), c + Offset(x1 * s, y1 * s), p);
  bar(0, -.5, 0, .5);
  bar(-.14, -.34, .14, -.34);
  bar(-.3, -.14, .3, -.14);
  bar(-.17, .16, .17, .3);
}
