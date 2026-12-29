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

  /// From a timetable, where there is one: the speed in km/h, half the time
  /// between two runs, and from when to when it runs on a weekday, a Saturday
  /// and a Sunday, in minutes of the day.
  final double? speed, wait;
  final List<(int, int)?>? hours;

  /// One of the many buses of a city. They are not drawn on the whole map, and
  /// each of their paths goes in one direction only.
  final bool quiet;

  /// How many trains run on a day, for the trains between cities.
  final int daily;
  const MetroLine(this.ref, this.name, this.mode, this.colour, this.paths, {this.speed, this.wait, this.hours, this.quiet = false, this.daily = 0});

  bool get bus => mode == 'b';

  /// A train between cities.
  bool get far => mode == 'i';

  /// What stands on the train: "U7", "Victoria", "RER A".
  String get badge => mode == 'x' ? tr('Across {0}', [tr(name)]) : far ? tr(ref.isEmpty ? 'Train' : ref) : name.isNotEmpty && (ref.isEmpty || ref.length > 14 || name == 'REM $ref') ? name : ref;

  /// As somebody would say it: "Bus 747", "Metro 1", "REM A1".
  String get spoken {
    final b = badge, low = b.toLowerCase();
    if (name.startsWith('REM ') || far || mode == 'x') return b;
    final (word, own) = switch (mode) {
      'b' => ('Bus {0}', 'bus'),
      'm' => ('Metro {0}', 'metro'),
      't' => ('Train {0}', 'train'),
      'r' => ('Tram {0}', 'tram'),
      _ => ('Light train {0}', 'train'),
    };
    return low.contains(own) ? b : tr(word, [b]);
  }
  String get title => name.isEmpty || name == ref ? ref : ref.isEmpty || name.contains(ref) ? name : '$ref  $name';

  /// Average speed with stops in km/h, and the usual wait in minutes.
  (double, double) get pace => speed != null ? (speed!, wait!) : switch (mode) { 'm' => (34, 3), 'l' => (30, 5), 't' => (55, 8), 'r' => (19, 5), _ => (22, 9) };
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
  double get walked => legs.fold(0, (a, l) => l.line == null ? a + l.minutes : a);
  String get key => [for (final l in legs) '${l.line?.badge}:${l.stops.first}-${l.stops.last}'].join('|');
}

/// Where somebody is or wants to go, when it is not a station.
class CitySpot {
  final String name, english, kind;
  final LatLon at;
  const CitySpot(this.name, this.at, {this.english = '', this.kind = ''});
  static final _foreign = RegExp(r'[^\u0000-\u024F\u1E00-\u206F]');
  String get label => english.isNotEmpty && _foreign.hasMatch(name) ? english : name;
  String get full => label == name ? name : '$english  $name';
  bool fits(String q) => _plain(name).contains(q) || _plain(english).contains(q);
}

/// A taxi in a city, very roughly: streets are longer than the straight line,
/// and long ways are faster than short ones.
double taxiMinutes(double km) {
  final road = km * 1.35;
  return 4 + road / (18 + math.min(45, road * 1.7)) * 60;
}

/// How long one walks there, with the corners.
double footMinutes(double km) => km * 1.22 * 1000 / 75;

class _Places {
  /// Every place of every path: line, path, number, and its station.
  final List<(int, int, int)> where = [];
  final List<int> at = [];
  final List<List<int>> here;
  _Places(MetroCity c) : here = [for (final _ in c.stops) <int>[]] {
    for (final (k, l) in c.lines.indexed) {
      for (final (p, path) in l.paths.indexed) {
        for (final (i, s) in path.indexed) {
          here[s].add(where.length);
          where.add((k, p, i));
          at.add(s);
        }
      }
    }
  }
}

class MetroCity {
  final String name, country, date;
  final LatLon at;
  final List<String> airports;
  final List<MetroStop> stops;
  final List<MetroLine> lines;
  MetroCity(this.name, this.country, this.date, this.at, this.airports, this.stops, this.lines, {this.timed = false, this.part = false, this.thanks = '', this.journey = false, this.gates = const {}}) : base = null, begin = null, end = null;

  /// Whether the hours of the lines are known.
  final bool timed;

  /// Some bus companies of this city do not share their data.
  final bool part;

  /// Who gave the lines and hours of the buses.
  final String thanks;

  /// Two cities and the trains between them.
  final bool journey;

  /// For a journey: the large stations of both ends, by the name of its file.
  final Map<String, List<int>> gates;

  /// The same city with a place where somebody is, and one to go to.
  final MetroCity? base;
  final int? begin, end;
  MetroCity._ends(MetroCity c, CitySpot? a, CitySpot? b)
      : base = c, name = c.name, country = c.country, date = c.date, at = c.at, airports = c.airports, lines = c.lines, timed = c.timed, part = c.part, thanks = c.thanks, journey = c.journey, gates = c.gates,
        stops = [...c.stops, for (final x in [a, b]) if (x != null) MetroStop(x.name, x.english, x.at)],
        begin = a == null ? null : c.stops.length,
        end = b == null ? null : c.stops.length + (a == null ? 0 : 1);
  MetroCity withEnds(CitySpot? a, CitySpot? b) => a == null && b == null ? base ?? this : MetroCity._ends(base ?? this, a, b);

  /// How many of the stops are real ones.
  int get real => base?.stops.length ?? stops.length;

  /// Adds every bus and suburban train from a timetable to the lines of the map.
  static Map _joined(Map j, Map more) {
    final add = more['l'] as List, trains = more['whole'] == 1;
    final names = {for (final l in add) if (l['m'] == 'b') '${l['r']}'};
    final keep = [
      for (final l in j['l'] as List)
        if (!(l['m'] == 't' && trains) && !(l['m'] == 'b' && names.contains('${l['r']}'))) l as Map
    ];
    final used = {for (final l in keep) for (final p in l['p'] as List) ...(p as List).cast<int>()}.toList()..sort();
    final no = {for (final (k, i) in used.indexed) i: k}, n = used.length, h = more['h'] as Map? ?? const {};
    return {
      ...j,
      'timed': true,
      'part': more['part'] == 1,
      'by': more['by'],
      's': [for (final i in used) (j['s'] as List)[i], for (final s in more['s'] as List) [s[0], (s as List).length > 3 ? s[3] : '', s[1], s[2]]],
      'l': [
        for (final l in keep) {...l, 'p': [for (final p in l['p'] as List) [for (final i in p as List) no[i]]], 'o': h[l['r']] ?? h[l['n']]},
        for (final l in add) {...l as Map, 'quiet': l['m'] == 'b', 'one': true, 'p': [for (final p in l['p'] as List) [for (final i in p as List) (i as int) + n]]},
      ],
    };
  }

  factory MetroCity.fromJson(Map plain, [Map? more]) {
    final j = more == null ? plain : _joined(plain, more);
    return MetroCity(
      '${j['n']}', '${j['c']}', '${j['d']}', LatLon((j['at'][0] as num).toDouble(), (j['at'][1] as num).toDouble()),
      [for (final a in j['a'] as List) '$a'],
      [for (final s in j['s'] as List) MetroStop(tidyStop('${s[0]}'), tidyStop('${s[1]}'), LatLon((s[2] as num).toDouble(), (s[3] as num).toDouble()))],
      [
        for (final l in j['l'] as List)
          MetroLine('${l['r']}', '${l['n']}', '${l['m']}', _colour('${l['c']}', '${l['r']}${l['n']}'),
              [for (final p in l['p'] as List) [for (final i in p as List) i as int]],
              speed: (l['v'] as num?)?.toDouble(), wait: (l['w'] as num?)?.toDouble(), quiet: l['quiet'] == true,
              hours: (l['o'] as List?)?.every((x) => x == 0) ?? true ? null : [for (final x in l['o'] as List) x == 0 ? null : (x[0] as int, x[1] as int)])
      ], timed: j['timed'] == true, part: j['part'] == true, thanks: '${j['by'] ?? ''}');
  }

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
    final l = near(p), named = [for (final i in l) if (_port.hasMatch('${stops[i].name} ${stops[i].english}')) i];
    // With all the buses of a city, many stop in the streets around it.
    final own = timed && named.isNotEmpty ? named : [for (final i in l) if (named.contains(i) || distanceKm(stops[i].at, p) < 1.4) i];
    return (stops: own.isEmpty ? l.take(1).toList() : own, inside: own.isNotEmpty);
  }

  /// The stations at an airport, the closest first.
  List<int> near(LatLon p, {double km = 2.7}) =>
      [for (var i = 0; i < real; i++) if (distanceKm(stops[i].at, p) < km) i]
        ..sort((a, b) => distanceKm(stops[a].at, p).compareTo(distanceKm(stops[b].at, p)));

  /// The stations close to each station, on foot.
  List<List<(int, double)>>? _given;
  late final List<List<(int, double)>> _walks = () {
    if (base case final b?) return b._walks;
    if (_given case final w?) return w;
    const cell = .005;
    final grid = <(int, int), List<int>>{};
    final wide = cell / math.max(.2, math.cos(at.lat * math.pi / 180));
    (int, int) of(LatLon p) => ((p.lat / cell).floor(), (p.lon / wide).floor());
    for (var i = 0; i < stops.length; i++) {
      (grid[of(stops[i].at)] ??= []).add(i);
    }
    return [
      for (var i = 0; i < stops.length; i++)
        () {
          final (y, x) = of(stops[i].at);
          return [
            for (var a = -1; a < 2; a++)
              for (var b = -1; b < 2; b++)
                for (final j in grid[(y + a, x + b)] ?? const <int>[])
                  if (i != j)
                    if (distanceKm(stops[i].at, stops[j].at) case final d when d < .42) (j, d * 1000 / 70 + 1.5)
          ];
        }()
    ];
  }();

  /// The stations one can walk to from any place: the close ones, and trains
  /// a little further away. Where there is nothing, the three nearest.
  List<(int, double)> _reach(LatLon p) {
    final l = [for (var i = 0; i < real; i++) if (distanceKm(stops[i].at, p) case final d when d < 7) (i, d)]..sort((a, b) => a.$2.compareTo(b.$2));
    final out = <(int, double)>[];
    var buses = 0;
    for (final (i, d) in l) {
      if (d > 1.7) break;
      final rail = linesAt[i].any((k) => !lines[k].bus);
      if (rail || d < 1.2 && buses++ < 45) out.add((i, footMinutes(d)));
    }
    return out.isEmpty ? [for (final (i, d) in l.take(3)) (i, footMinutes(d))] : out;
  }

  late final List<(int, double)> _fromHere = begin == null ? const [] : _reach(stops[begin!].at);
  late final Map<int, double> _toGoal = end == null ? const {} : {for (final (i, m) in _reach(stops[end!].at)) i: m};

  Iterable<(int, double)> _onFoot(int x) sync* {
    if (x == begin) {
      yield* _fromHere;
      if (end case final e?) {
        if (distanceKm(stops[x].at, stops[e].at) case final d when d < 3) yield (e, footMinutes(d));
      }
    } else if (x < real) {
      yield* _walks[x];
      if (_toGoal[x] case final m?) yield (end!, m);
    }
  }

  late final _Places _places = base?._places ?? _Places(this);

  /// Whether a line runs at a moment: minutes of the day, and 0 for a weekday,
  /// 1 for Saturday, 2 for Sunday, today and yesterday.
  bool runs(MetroLine l, (int, int, int) now) {
    if (!timed || l.far || l.mode == 'x') return true;
    final h = l.hours ?? switch (l.mode) { 't' => const [(330, 1400), (400, 1400), (400, 1400)], _ => const [(330, 1500), (330, 1500), (330, 1500)] };
    final (t, day, before) = now;
    bool open((int, int)? o, int t) => o != null && t >= o.$1 - 15 && t <= o.$2 + 5;
    return open(h[day], t) || open(h[before], t + 1440);
  }

  /// The lines at every station.
  late final List<Set<int>> linesAt = () {
    if (base case final b?) return [...b.linesAt, for (var i = real; i < stops.length; i++) <int>{}];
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

  /// The best ways between two groups of stations: the fastest, one with
  /// fewer changes, and one with less walking, when there are such. [now] is a
  /// moment as [runs] wants it; without it every line counts.
  List<MetroWay> ways(List<int> from, List<int> to, {(int, int, int)? now}) {
    if (from.isEmpty || to.isEmpty || from.any(to.contains)) return const [];
    final on = [for (final l in lines) now == null || runs(l, now)];
    final out = <MetroWay>[];
    for (final extra in const [2.0, 12.0]) {
      final w = _find(from, to, extra, 1, on);
      if (w != null && !out.any((x) => x.key == w.key) && (out.isEmpty || w.rides < out.first.rides)) out.add(w);
    }
    if (out.isNotEmpty && (begin != null || end != null)) {
      final w = _find(from, to, 3, 2.6, on);
      if (w != null && !out.any((x) => x.key == w.key) && w.walked < out.first.walked - 3 && w.minutes < out.first.minutes * 1.5 + 8) out.add(w);
      // Another line, for those who just missed the first one.
      if (!journey && out.length < 3 && out.first.rides > 0) {
        final first = {for (final l in out.first.legs) if (l.line case final x?) if (x.quiet) x.badge};
        if (first.isNotEmpty) {
          final w = _find(from, to, 3, 1, [for (final (k, l) in lines.indexed) on[k] && !first.contains(l.badge)]);
          if (w != null && w.rides > 0 && !out.any((x) => x.key == w.key) && w.minutes < out.first.minutes * 1.4 + 6) out.add(w);
        }
      }
      if (begin != null && end != null && out.every((x) => x.rides > 0)) {
        final km = distanceKm(stops[begin!].at, stops[end!].at);
        if (km < 2.4) out.add(MetroWay([MetroLeg(null, [begin!, end!], footMinutes(km), end!)], footMinutes(km)));
      }
    }
    return out;
  }

  /// Dijkstra over stations and the places of every line. [extra] is what a
  /// change costs in the choice, [foot] how much worse walking is than riding.
  MetroWay? _find(List<int> from, List<int> to, double extra, double foot, List<bool> on) {
    final n = stops.length, where = _places.where, at = _places.at, here = _places.here;
    final all = n + where.length;
    // On board, the direction counts: forth in the first half, back in the other.
    final cost = List.filled(n + 2 * where.length, double.infinity), real = List.filled(cost.length, 0.0), came = List.filled(cost.length, -1);
    final rode = List.filled(cost.length, false), done = List.filled(cost.length, false), queue = _Heap(), goal = to.toSet();
    for (final s in from) {
      cost[s] = 0;
      queue.add(0, s);
    }
    var end = -1;
    void go(int a, int b, double c, double minutes) {
      final t = cost[a] + c;
      if (t < cost[b] - 1e-9) {
        cost[b] = t;
        real[b] = real[a] + minutes;
        rode[b] = rode[a] || a >= n;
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
        if (x < here.length) {
          for (final q in here[x]) {
            final k = where[q].$1;
            if (!on[k]) continue;
            final l = lines[k], c = l.pace.$2;
            go(x, n + q, c + (rode[x] ? extra : 0), c + (rode[x] ? 2 : 0));
            if (!l.quiet) go(x, all + q, c + (rode[x] ? extra : 0), c + (rode[x] ? 2 : 0));
          }
        }
        for (final (y, m) in _onFoot(x)) {
          go(x, y, m * foot, m);
        }
      } else {
        final back = x >= all, q = back ? x - all : x - n;
        final (k, p, i) = where[q];
        final path = lines[k].paths[p];
        go(x, at[q], .3, .3);
        final j = back ? i - 1 : i + 1;
        if (j < 0 || j >= path.length) continue;
        final d = distanceKm(stops[path[i]].at, stops[path[j]].at), m = math.max(lines[k].quiet ? .4 : .9, d * 1.12 / lines[k].pace.$1 * 60);
        go(x, x + (back ? -1 : 1), m, m);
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
        final m = real[l[i + 1]] - real[l[i]];
        // At the station already: no walk to speak of.
        if (m < 1 && l.length > 2 && (l[i] == begin || l[i + 1] == this.end)) {
          i++;
          continue;
        }
        // Two walks one after the other are one.
        if (legs.isNotEmpty && legs.last.line == null) {
          final a = legs.removeLast();
          legs.add(MetroLeg(null, [a.stops.first, l[i + 1]], a.minutes + m, l[i + 1]));
        } else {
          legs.add(MetroLeg(null, [l[i], l[i + 1]], m, l[i + 1]));
        }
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
      legs.add(MetroLeg(lines[k], ids, real[ride.last] - real[ride.first], ring ? ids[1] : back ? path.first : path.last,
          ring: ring, also: _also(k, ids, on)));
    }
    if (legs.isEmpty) return null;
    return MetroWay(legs, real[end]);
  }

  /// Other lines from the first to the last station of a ride, with no more
  /// than two stops in addition.
  List<MetroLine> _also(int k, List<int> ids, List<bool> on) {
    final out = <MetroLine>[];
    for (final (j, l) in lines.indexed) {
      if (j == k || !on[j] || l.badge == lines[k].badge || !linesAt[ids.first].contains(j) || !linesAt[ids.last].contains(j)) continue;
      for (final p in l.paths) {
        final a = p.indexOf(ids.first), b = p.indexOf(ids.last);
        if (l.quiet && b < a) continue;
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

  /// Whether every bus of the city is there too.
  final bool buses;
  const MetroEntry(this.name, this.country, this.at, this.airports, this.file, this.lines, this.stops, {this.buses = false});

  /// Two cities, or stations, and the trains between them.
  bool get journey => file.contains('+');
}

class Metros {
  static List<MetroEntry>? _list;
  static final _cities = <String, MetroCity>{};

  static Future<List<MetroEntry>> list() async => _list ??= [
        for (final e in jsonDecode(await rootBundle.loadString('assets/metro/index.json')) as List)
          MetroEntry('${e[0]}', '${e[1]}', LatLon((e[2] as num).toDouble(), (e[3] as num).toDouble()), [for (final a in e[4] as List) '$a'], '${e[5]}',
              e[6] as int, e[7] as int, buses: (e as List).length > 8 && e[8] == 1)
      ];

  static Future<MetroCity> city(MetroEntry e) async => _cities[e.file] ??= e.journey
      ? await _journey(e)
      : MetroCity.fromJson(await _read('metro/${e.file}'), e.buses ? await _read('metro/more/${e.file}') : null);

  // -------------------------------------------------- from city to city

  static MetroCity? _rail;

  /// The trains between cities, with a line through each great city from one
  /// of its large stations to the others.
  static Future<MetroCity> rail() async {
    if (_rail case final r?) return r;
    final j = await _read('metro/rail');
    double n(Object? v) => (v as num).toDouble();
    final stops = [for (final s in j['s'] as List) MetroStop('${s[0]}', (s as List).length > 3 ? '${s[3]}' : '', LatLon(n(s[1]), n(s[2])))];
    final lines = [
      for (final l in j['l'] as List)
        MetroLine('${l['r']}', '${l['n'] ?? ''}', 'i', MetroCity._colour('${l['c'] ?? ''}', '${l['r']}'), [[for (final i in (l['p'] as List).first as List) i as int]],
            speed: n(l['v']), wait: l['t'] == null ? 20 : (960 / n(l['t']) / 2).clamp(5, 60), quiet: true, daily: (l['t'] as int?) ?? 0)
    ];
    final busy = List.filled(stops.length, 0);
    for (final l in lines) {
      for (final i in l.paths.first) {
        busy[i]++;
      }
    }
    for (final e in await list()) {
      final near = [for (var i = 0; i < stops.length; i++) if (busy[i] > 5 && (stops[i].at.lat - e.at.lat).abs() < .15 && distanceKm(stops[i].at, e.at) < 13) i]..sort((a, b) => busy[b].compareTo(busy[a]));
      final l = near.take(8).toList();
      for (final a in l) {
        for (final b in l) {
          if (a != b && distanceKm(stops[a].at, stops[b].at) > .7) lines.add(MetroLine('', e.name, 'x', 0xFF5B7083, [[a, b]], speed: 17, wait: 7, quiet: true));
        }
      }
    }
    return _rail = MetroCity('', '', '${j['d']}', const LatLon(0, 0), const [], stops, lines, thanks: (j['by'] as List).join('; '));
  }

  /// The largest station of a city, for the trains between cities.
  static Future<int?> mainStation(MetroEntry e) async {
    final r = await rail();
    int? best;
    var most = 0.0;
    for (var i = 0; i < r.stops.length; i++) {
      if ((r.stops[i].at.lat - e.at.lat).abs() > .16) continue;
      final d = distanceKm(r.stops[i].at, e.at);
      if (d > 14) continue;
      // Fast trains count more than many slow ones.
      final v = r.linesAt[i].fold(0.0, (a, k) => a + (r.lines[k].far ? math.pow(r.lines[k].speed! / 80, 2) : 0)) / (1 + d / 8);
      if (v > most) (best, most) = (i, v);
    }
    return best;
  }

  /// The large stations of a city, for a journey that may begin at any of them.
  static Future<List<int>> _gates(MetroEntry e) async {
    final r = await rail();
    double far(int i) => distanceKm(r.stops[i].at, e.at);
    // Fast trains, often, and not far out of town.
    double worth(int i) =>
        r.linesAt[i].fold(0.0, (a, k) {
          final l = r.lines[k];
          return l.far ? a + math.pow((l.speed ?? 60) / 80, 2) * math.sqrt(math.max(1, l.daily)) : a;
        }) *
        math.exp(-far(i) / 6);
    final l = [
      for (var i = 0; i < r.stops.length; i++)
        if ((r.stops[i].at.lat - e.at.lat).abs() < .2 && far(i) < 20) (i, worth(i)),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    if (l.isEmpty) return const [];
    return [for (final (i, v) in l.take(12)) if (v >= l.first.$2 * (far(i) < 5 ? .08 : .38)) i];
  }

  /// A journey as something to open: each end is a city or a station "r12".
  static MetroEntry between(String a, String b, String nameA, String nameB, LatLon p, LatLon q) =>
      MetroEntry('$nameA  –  $nameB', '', LatLon((p.lat + q.lat) / 2, (p.lon + q.lon) / 2), const [], '$a+$b', 0, 0);

  static Future<MetroCity> _journey(MetroEntry e) async {
    final r = await rail(), all = await list();
    final ends = [
      for (final f in {...e.file.split('+')})
        if (all.where((x) => x.file == f).firstOrNull case final x?) await city(x)
    ];
    final stops = <MetroStop>[], lines = <MetroLine>[], walks = <List<(int, double)>>[];
    for (final c in [...ends, r]) {
      final n = stops.length;
      stops.addAll(c.stops);
      for (final l in c.lines) {
        lines.add(MetroLine(l.ref, l.name, l.mode, l.colour, [for (final p in l.paths) [for (final i in p) i + n]], speed: l.speed, wait: l.wait, hours: l.hours, quiet: l.quiet, daily: l.daily));
      }
      walks.addAll([for (final w in c._walks) [for (final (j, m) in w) (j + n, m)]]);
    }
    // From the trains to the buses and metros in front of the station.
    final first = stops.length - r.stops.length;
    for (final (k, c) in ends.indexed) {
      final n = k == 0 ? 0 : ends.first.stops.length;
      for (final (i, s) in r.stops.indexed) {
        if ((s.at.lat - c.at.lat).abs() > .4 || distanceKm(s.at, c.at) > 45) continue;
        for (final (j, t) in c.stops.indexed) {
          if ((t.at.lat - s.at.lat).abs() > .0065) continue;
          final d = distanceKm(t.at, s.at);
          if (d > .7) continue;
          final m = d * 1000 / 70 + 2;
          walks[first + i].add((n + j, m));
          walks[n + j].add((first + i, m));
        }
      }
    }
    return MetroCity(e.name, '', r.date, e.at, [for (final c in ends) ...c.airports], stops, lines,
        timed: true, journey: true, gates: {
          for (final f in e.file.split('+'))
            f: [for (final i in RegExp(r'^r\d+$').hasMatch(f) ? [int.parse(f.substring(1))] : await _gates(all.firstWhere((x) => x.file == f))) first + i]
        }, part: ends.any((c) => c.part), thanks: {for (final c in ends) if (c.thanks.isNotEmpty) c.thanks, r.thanks}.join('; '))
      .._given = walks;
  }

  static Future<Map> _read(String f) async => jsonDecode(await rootBundle.loadString('assets/$f.json')) as Map;

  static final _spots = <String, List<CitySpot>>{};

  /// Museums, hospitals, churches and other known places of a city.
  static Future<List<CitySpot>> places(MetroEntry e) async => _spots[e.file] ??= e.journey
      ? [for (final x in await list()) if (e.file.split('+').contains(x.file)) ...await places(x)]
      : [
        for (final x in jsonDecode(await rootBundle.loadString('assets/places/${e.file}.json')) as List)
          CitySpot('${x[0]}', LatLon((x[2] as num).toDouble(), (x[3] as num).toDouble()), english: '${x[1]}', kind: '${x[4]}')
      ];

  /// The city around a place, the closest one.
  static Future<MetroEntry?> around(LatLon p, {double km = 45}) async {
    final l = [for (final e in await list()) if (distanceKm(e.at, p) < km) e]..sort((a, b) => distanceKm(a.at, p).compareTo(distanceKm(b.at, p)));
    return l.firstOrNull;
  }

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
