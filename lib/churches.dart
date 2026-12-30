// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:io' show gzip;
import 'dart:ui';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart' show rootBundle;

import 'app.dart' show live;
import 'geo.dart';
import 'i18n.dart';

/// A church of the directory of Knowing Jesus Today.
class Church {
  final double lat, lon;
  final int kind, jur;
  final String name, country, street, city, times, web, phone, english;
  late final Offset pos = project(lat, lon);
  Church(this.lat, this.lon, this.kind, this.jur, this.name, this.country, this.street, this.city, this.times, this.web, this.phone, this.english);

  factory Church.of(List r) {
    String s(int i) => i < r.length ? '${r[i]}' : '';
    return Church((r[0] as num).toDouble(), (r[1] as num).toDouble(), r[2] as int, r[3] as int, s(4), s(5), s(6), s(7), s(8), s(9), s(10), s(11));
  }

  LatLon get at => LatLon(lat, lon);

  /// Its own name; the English one beside it where that is known.
  String get title => name.isNotEmpty ? name : english.isNotEmpty ? english : tr('{0}, name not known', [tr(kinds[kind.clamp(0, 4)])]);
  String get place => [street, city].where((x) => x.isNotEmpty).join(', ');
  String get belongs => tr(jurs[jur.clamp(0, jurs.length - 1)]);

  static const kinds = ['Church', 'Cathedral', 'Monastery', 'Chapel', 'Mission'];
  static const jurs = [
    'Orthodox (jurisdiction not given)', 'Greek Orthodox', 'Antiochian Orthodox', 'Orthodox Church in America (OCA)',
    'Russian Orthodox (ROCOR or Moscow)', 'Serbian Orthodox', 'Romanian Orthodox', 'Bulgarian Orthodox', 'Ukrainian Orthodox',
    'Carpatho-Russian Orthodox (ACROD)', 'Georgian Orthodox', 'Albanian Orthodox', 'Patriarchate of Jerusalem',
    'Patriarchate of Alexandria', 'Ecumenical Patriarchate of Constantinople', 'Church of Cyprus', 'Polish Orthodox',
    'Orthodox Church of the Czech Lands and Slovakia', 'Russian Orthodox, Exarchate of Africa', //
  ];
  static const africa = 18;
}

List<Church> _read(List<int> b) => [for (final r in jsonDecode(utf8.decode(gzip.decode(b))) as List) Church.of(r as List)];

/// The whole directory is part of the app, in squares of five degrees. Looking
/// for a church tells nobody anything.
class Churches {
  static Set<String>? _there;
  static final Map<String, List<Church>> _squares = {};
  static final Set<String> _coming = {};

  static String _key(int a, int b) => '${a}_${(b + 36) % 72 - 36}';

  static Future<void> _load(String k) async {
    _there ??= {for (final x in jsonDecode(await rootBundle.loadString('assets/church/index.json')) as List) '$x'};
    if (_squares.containsKey(k)) return;
    if (!_there!.contains(k)) {
      _squares[k] = const [];
      return;
    }
    final d = await rootBundle.load('assets/church/$k.gz'), b = d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes);
    _squares[k] = live.paused || b.length < 20000 ? _read(b) : await compute(_read, b);
  }

  /// The closest ones, the nearest first; none that is further than [km].
  static Future<List<(Church, double)>> near(LatLon p, {int most = 80, double km = 400}) async {
    final a = (p.lat / 5).floor(), b = (p.lon / 5).floor(), out = <(Church, double)>[];
    for (var i = a - 1; i <= a + 1; i++) {
      for (var j = b - 1; j <= b + 1; j++) {
        final k = _key(i, j);
        await _load(k);
        for (final c in _squares[k]!) {
          if ((c.lat - p.lat).abs() * 111 > km) continue;
          final d = distanceKm(c.at, p);
          if (d <= km) out.add((c, d));
        }
      }
    }
    out.sort((x, y) => x.$2.compareTo(y.$2));
    return out.length > most ? out.sublist(0, most) : out;
  }

  /// Where there is no room for all: cathedrals and monasteries first, those without a name last.
  static int _weight(Church c) => const [2, 0, 1, 4, 3][c.kind.clamp(0, 4)] + (c.name.isEmpty ? 5 : 0);

  static (int, int, int)? _last;
  static List<Church> _shown = const [];

  /// Those on the part of the map one looks at closely. What is not read yet
  /// comes a moment later, and [then] is called.
  static List<Church> around(LatLon p, VoidCallback then) {
    final now = ((p.lat * 2).round(), (p.lon * 2).round(), _squares.length);
    if (now == _last) return _shown;
    final keys = {
      for (final x in const [-1.6, 0.0, 1.6])
        for (final y in const [-2.2, 0.0, 2.2]) _key(((p.lat + x) / 5).floor(), ((p.lon + y) / 5).floor())
    };
    for (final k in keys) {
      if (!_squares.containsKey(k) && _coming.add(k)) _load(k).then((_) => then()).whenComplete(() => _coming.remove(k));
    }
    _last = now;
    return _shown = [
      for (final k in keys)
        for (final c in _squares[k] ?? const <Church>[])
          if ((c.lat - p.lat).abs() < 1.6 && (c.lon - p.lon).abs() < 2.2) c
    ]..sort((x, y) => _weight(x).compareTo(_weight(y)));
  }
}
