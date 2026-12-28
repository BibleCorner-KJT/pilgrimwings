// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:ui' show Offset;

import 'package:flutter/services.dart' show rootBundle;

import 'geo.dart';
import 'i18n.dart';
import 'offline.dart';

/// A radio beacon on the ground, by which aircraft find their way.
class Beacon {
  final String ident, name;

  /// 0 for a VOR, 1 for a DME or TACAN, 2 for an NDB.
  final int kind, khz;
  final Offset pos;
  const Beacon(this.ident, this.name, this.kind, this.khz, this.pos);
  String get freq => kind == 2 ? '$khz kHz' : '${(khz / 1000).toStringAsFixed(2)} MHz';
}

/// Beacons and airport frequencies, built in, from the public domain data of
/// OurAirports.
class AirRadio {
  final List<Beacon> beacons;
  final Map _air;
  AirRadio._(this.beacons, this._air);

  static AirRadio? _now;
  static bool _asked = false;

  /// Read when it is first needed; [then] is called when it is there.
  static AirRadio? ready(void Function() then) {
    if (_now == null && !_asked) {
      _asked = true;
      load().then((_) => then());
    }
    return _now;
  }

  static Future<AirRadio> load() async {
    if (_now case final r?) return r;
    final j = jsonDecode(await rootBundle.loadString('assets/radio.json')) as Map;
    return _now = AirRadio._([
      for (final b in j['nav'] as List)
        Beacon('${b[0]}', '${b[1]}', b[2] as int, b[3] as int, project((b[4] as num).toDouble(), (b[5] as num).toDouble()))
    ], j['air'] as Map);
  }

  static const _order = ['ATIS', 'CLD', 'GND', 'TWR', 'DEP', 'ARR', 'APP'];

  /// What is spoken where: "Tower", the name, 119.9.
  List<(String, String, double)> of(Airport a) {
    final l = [for (final f in (_air[a.icao] ?? const []) as List) ('${f[0]}', '${f[1]}', (f[2] as num).toDouble())];
    int rank(String k) => _order.contains(k) ? _order.indexOf(k) : 20;
    l.sort((x, y) => rank(x.$1) != rank(y.$1) ? rank(x.$1) - rank(y.$1) : x.$3.compareTo(y.$3));
    return [
      for (final (k, n, f) in l)
        (
          switch (k) {
            'ATIS' => tr('Weather and runways, on tape'),
            'CLD' || 'CLNC DEL' || 'DEL' => tr('Permission for the route'),
            'GND' => tr('Ground'),
            'TWR' || 'TOWER' => tr('Tower'),
            'DEP' => tr('Departures'),
            'ARR' || 'DIR' => tr('Arrivals'),
            'APP' || 'APP/DEP' => tr('Approach'),
            _ => k
          },
          n, f)
    ];
  }

  static String mhz(double f) {
    final s = f.toStringAsFixed(3);
    return s.endsWith('0') ? s.substring(0, s.length - 1) : s;
  }
}
