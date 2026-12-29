// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart' show rootBundle;

import 'geo.dart';
import 'i18n.dart';

/// Trains of the great cities, built into the app from OpenStreetMap. Nobody
/// learns which way somebody looks for.
class MetroStop {
  final String name, english;
  final LatLon at;
  const MetroStop(this.name, this.english, this.at);

  static final _foreign = RegExp(r'[^\u0000-\u024F\u1E00-\u206F]');

  /// Whether the name on the signs is in letters that many travellers cannot
  /// read. Then the English one comes first and the one on the sign after it.
  bool get foreign => english.isNotEmpty && _foreign.hasMatch(name);
  String get label => foreign ? english : name;
  String get full => foreign ? '$english  $name' : name;
  bool fits(String q) => _plain(name).contains(q) || _plain(english).contains(q);
}

String _plain(String s) {
  const from = 'àáâãäåçèéêëìíîïñòóôõöøùúûüýÿšžčćđłāēīōūășțşťğıěřůńśźżęąőűňŏďœæß', to = 'aaaaaaceeeeiiiinoooooouuuuyyszccdlaeiouaststgierunszzeaounodoas';
  final b = StringBuffer();
  for (final ch in s.toLowerCase().split('')) {
    final i = from.indexOf(ch);
    if (RegExp(r"[\s\-–—'’.,()/・]").hasMatch(ch)) continue;
    b.write(i < 0 ? ch : to[i]);
  }
  return b.toString();
}

final _extra = RegExp(r'^Station (?=\S)|\s*\((?:[^)]*\blines?|London)\)$|\s+[-–]\s*$');

/// Without "Station" in front and the names of lines behind.
String tidyStop(String s) => s.replaceAll(_extra, '');

String plainStop(String s) => _plain(s);

class MetroLine {
  final String ref, name, mode;
  final int colour;

  /// Every way the trains run, as numbers of stations.
  final List<List<int>> paths;
  const MetroLine(this.ref, this.name, this.mode, this.colour, this.paths);

  /// What stands on the train: "U7", "Victoria", "RER A".
  String get badge => ref.isEmpty || ref.length > 14 ? name : ref;
  String get title => name.isEmpty || name == ref ? ref : ref.isEmpty || name.contains(ref) ? name : '$ref  $name';

  /// Average speed with stops in km/h, and the usual wait in minutes.
  (double, double) get pace => switch (mode) { 'm' => (34, 3), 'l' => (30, 5), 't' => (55, 8), 'r' => (19, 5), _ => (22, 9) };
}

/// One part of the way: a ride, or a walk when [line] is null.
class MetroLeg {
  final MetroLine? line;
  final List<int> stops;
  final double minutes;

  /// The last station in this direction, as it stands on the train; on a ring
  /// the next one.
  final int towards;
  final bool ring;

  /// Other lines that go the same way without a change.
  final List<MetroLine> also;
  const MetroLeg(this.line, this.stops, this.minutes, this.towards, {this.ring = false, this.also = const []});
}

class MetroWay {
  final List<MetroLeg> legs;
  final double minutes;
  const MetroWay(this.legs, this.minutes);
  int get rides => legs.where((l) => l.line != null).length;
  int get changes => math.max(0, rides - 1);
  String get key => [for (final l in legs) '${l.line?.badge}:${l.stops.first}-${l.stops.last}'].join('|');
}

class MetroCity {
  final String name, country, date;
  final LatLon at;
  final List<String> airports;
  final List<MetroStop> stops;
  final List<MetroLine> lines;
  MetroCity(this.name, this.country, this.date, this.at, this.airports, this.stops, this.lines);

  factory MetroCity.fromJson(Map j) => MetroCity(
      '${j['n']}', '${j['c']}', '${j['d']}', LatLon((j['at'][0] as num).toDouble(), (j['at'][1] as num).toDouble()),
      [for (final a in j['a'] as List) '$a'],
      [for (final s in j['s'] as List) MetroStop(tidyStop('${s[0]}'), tidyStop('${s[1]}'), LatLon((s[2] as num).toDouble(), (s[3] as num).toDouble()))],
      [
        for (final l in j['l'] as List)
          MetroLine('${l['r']}', '${l['n']}', '${l['m']}', _colour('${l['c']}', '${l['r']}${l['n']}'),
              [for (final p in l['p'] as List) [for (final i in p as List) i as int]])
      ]);

  static int _colour(String c, String key) {
    var h = c.replaceFirst('#', '');
    if (h.length == 3) h = h.split('').map((x) => '$x$x').join();
    final v = h.length == 6 ? int.tryParse(h, radix: 16) : null;
    if (v != null) return 0xFF000000 | v;
    // Without a colour of its own a line always gets the same quiet one.
    const own = [0xFF5B7083, 0xFF6B6F47, 0xFF7A5C44, 0xFF4F7A78, 0xFF6A5A86, 0xFF80624A];
    return own[key.codeUnits.fold(0, (a, b) => (a * 31 + b) & 0xFFFF) % own.length];
  }

  static final _port = RegExp(r'air ?port|a[eé]ro|flug|\bluft|lento|lufthavn|terminal|leti[sš]|havaliman|gatwick|heathrow|malpensa|linate|fiumicino|schiphol|arlanda|gardermoen|bandara|аэропорт|аеро|空港|机场|機場|공항', caseSensitive: false);

  /// The stations of an airport, the closest first. [inside] is false when
  /// the trains only pass near it and the last part goes by bus or taxi.
  ({List<int> stops, bool inside}) atAirport(LatLon p) {
    final l = near(p), own = [for (final i in l) if (distanceKm(stops[i].at, p) < 1.4 || _port.hasMatch('${stops[i].name} ${stops[i].english}')) i];
    return (stops: own.isEmpty ? l.take(1).toList() : own, inside: own.isNotEmpty);
  }

  /// The stations at an airport, the closest first.
  List<int> near(LatLon p, {double km = 2.7}) =>
      [for (var i = 0; i < stops.length; i++) if (distanceKm(stops[i].at, p) < km) i]
        ..sort((a, b) => distanceKm(stops[a].at, p).compareTo(distanceKm(stops[b].at, p)));

  late final List<List<(int, double)>> _walks = [
    for (var i = 0; i < stops.length; i++)
      [
        for (var j = 0; j < stops.length; j++)
          if (i != j && (stops[i].at.lat - stops[j].at.lat).abs() < .005)
            if (distanceKm(stops[i].at, stops[j].at) case final d when d < .42) (j, d * 1000 / 70 + 1.5)
      ]
  ];

  /// The lines at every station.
  late final List<Set<int>> linesAt = () {
    final l = [for (final _ in stops) <int>{}];
    for (final (k, x) in lines.indexed) {
      for (final p in x.paths) {
        for (final i in p) {
          l[i].add(k);
        }
      }
    }
    return l;
  }();

  /// The best ways between two groups of stations: the fastest, and one with
  /// fewer changes when there is one.
  List<MetroWay> ways(List<int> from, List<int> to) {
    if (from.isEmpty || to.isEmpty || from.any(to.contains)) return const [];
    final out = <MetroWay>[];
    for (final extra in const [2.0, 12.0]) {
      final w = _find(from, to, extra);
      if (w != null && !out.any((x) => x.key == w.key) && (out.isEmpty || w.rides < out.first.rides)) out.add(w);
    }
    return out;
  }

  /// Dijkstra over stations and the places of every line.
  MetroWay? _find(List<int> from, List<int> to, double extra) {
    final n = stops.length;
    // Every place of every path is a point of its own.
    final where = <(int, int, int)>[], at = <int>[];
    final here = [for (var i = 0; i < n; i++) <int>[]];
    for (final (k, l) in lines.indexed) {
      for (final (p, path) in l.paths.indexed) {
        for (final (i, s) in path.indexed) {
          here[s].add(n + where.length);
          where.add((k, p, i));
          at.add(s);
        }
      }
    }
    final all = n + where.length;
    // On board, the direction counts: forth in the first half, back in the other.
    final cost = List.filled(n + 2 * where.length, double.infinity), came = List.filled(n + 2 * where.length, -1);
    final done = List.filled(cost.length, false), queue = _Heap(), goal = to.toSet();
    for (final s in from) {
      cost[s] = 0;
      queue.add(0, s);
    }
    var end = -1;
    void go(int a, int b, double c) {
      final t = cost[a] + c;
      if (t < cost[b] - 1e-9) {
        cost[b] = t;
        came[b] = a;
        queue.add(t, b);
      }
    }

    while (!queue.empty) {
      final x = queue.take();
      if (done[x]) continue;
      done[x] = true;
      if (x < n) {
        if (goal.contains(x)) {
          end = x;
          break;
        }
        final boarded = came[x] >= 0;
        for (final p in here[x]) {
          final l = lines[where[p - n].$1], c = l.pace.$2 + (boarded ? extra : 0);
          go(x, p, c);
          go(x, p + where.length, c);
        }
        for (final (y, m) in _walks[x]) {
          go(x, y, m);
        }
      } else {
        final back = x >= all, q = (back ? x - where.length : x) - n;
        final (k, p, i) = where[q];
        final path = lines[k].paths[p];
        go(x, at[q], .3);
        final j = back ? i - 1 : i + 1;
        if (j < 0 || j >= path.length) continue;
        final d = distanceKm(stops[path[i]].at, stops[path[j]].at);
        go(x, x + (back ? -1 : 1), math.max(.9, d * 1.12 / lines[k].pace.$1 * 60));
      }
    }
    if (end < 0) return null;
    final steps = <int>[];
    for (var x = end; x >= 0; x = came[x]) {
      steps.add(x);
    }
    final l = steps.reversed.toList(), legs = <MetroLeg>[];
    for (var i = 0; i + 1 < l.length;) {
      if (l[i + 1] < n) {
        legs.add(MetroLeg(null, [l[i], l[i + 1]], cost[l[i + 1]] - cost[l[i]], l[i + 1]));
        i++;
        continue;
      }
      final a = i;
      i++;
      while (l[i] >= n) {
        i++;
      }
      final ride = l.sublist(a + 1, i), back = ride.first >= all;
      final (k, p, _) = where[(back ? ride.first - where.length : ride.first) - n];
      final path = lines[k].paths[p], ids = [for (final x in ride) at[(back ? x - where.length : x) - n]];
      if (ids.length < 2) continue;
      final ring = path.first == path.last;
      legs.add(MetroLeg(lines[k], ids, cost[ride.last] - cost[ride.first], ring ? ids[1] : back ? path.first : path.last,
          ring: ring, also: _also(k, ids)));
    }
    if (legs.isEmpty) return null;
    // The time of the first wait and of every change belongs to the whole.
    var minutes = cost[end];
    minutes -= math.max(0, legs.where((x) => x.line != null).length - 1) * (extra - 2);
    return MetroWay(legs, minutes);
  }

  /// Other lines from the first to the last station of a ride, with no more
  /// than two stops in addition.
  List<MetroLine> _also(int k, List<int> ids) {
    final out = <MetroLine>[];
    for (final (j, l) in lines.indexed) {
      if (j == k || l.badge == lines[k].badge || !linesAt[ids.first].contains(j) || !linesAt[ids.last].contains(j)) continue;
      for (final p in l.paths) {
        final a = p.indexOf(ids.first), b = p.indexOf(ids.last);
        if (a >= 0 && b >= 0 && (a - b).abs() <= ids.length + 1 && (a - b).abs() >= 1 && p.where(ids.contains).length >= ids.length * .6) {
          out.add(l);
          break;
        }
      }
    }
    return out.take(4).toList();
  }
}

class _Heap {
  final _l = <(double, int)>[];
  bool get empty => _l.isEmpty;
  void add(double c, int x) {
    _l.add((c, x));
    var i = _l.length - 1;
    while (i > 0) {
      final p = (i - 1) >> 1;
      if (_l[p].$1 <= _l[i].$1) break;
      final t = _l[p];
      _l[p] = _l[i];
      _l[i] = t;
      i = p;
    }
  }

  int take() {
    final x = _l.first.$2, last = _l.removeLast();
    if (_l.isNotEmpty) {
      _l[0] = last;
      for (var i = 0;;) {
        var m = i;
        for (final c in [2 * i + 1, 2 * i + 2]) {
          if (c < _l.length && _l[c].$1 < _l[m].$1) m = c;
        }
        if (m == i) break;
        final t = _l[m];
        _l[m] = _l[i];
        _l[i] = t;
        i = m;
      }
    }
    return x;
  }
}

/// A city in the list: all that is known before its map is opened.
class MetroEntry {
  final String name, country, file;
  final LatLon at;
  final List<String> airports;
  final int lines, stops;
  const MetroEntry(this.name, this.country, this.at, this.airports, this.file, this.lines, this.stops);
}

class Metros {
  static List<MetroEntry>? _list;
  static final _cities = <String, MetroCity>{};

  static Future<List<MetroEntry>> list() async => _list ??= [
        for (final e in jsonDecode(await rootBundle.loadString('assets/metro/index.json')) as List)
          MetroEntry('${e[0]}', '${e[1]}', LatLon((e[2] as num).toDouble(), (e[3] as num).toDouble()), [for (final a in e[4] as List) '$a'], '${e[5]}',
              e[6] as int, e[7] as int)
      ];

  static Future<MetroCity> city(MetroEntry e) async =>
      _cities[e.file] ??= MetroCity.fromJson(jsonDecode(await rootBundle.loadString('assets/metro/${e.file}.json')) as Map);

  /// The city whose trains go to this airport, by its three letters.
  static Future<MetroEntry?> forAirport(String iata) async {
    if (iata.isEmpty) return null;
    return (await list()).where((e) => e.airports.contains(iata)).firstOrNull;
  }

  static const groups = {
    'Canada': {'CA'},
    'East Asia': {'JP', 'KR', 'CN', 'HK', 'MO', 'TW', 'SG', 'MY', 'TH', 'PH', 'ID', 'VN'},
    'Other cities': {'QA', 'AE', 'EC'},
  };
  static String groupOf(MetroEntry e) => groups.entries.where((g) => g.value.contains(e.country)).firstOrNull?.key ?? 'Europe';
}

String minutesText(double m) => m < 60 ? tr('about {0} min', [m.round()]) : tr('about {0} h {1} min', [m.round() ~/ 60, m.round() % 60]);
