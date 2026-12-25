// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:typed_data';

/// The built-in list of flights and the airports they serve. Every record is
/// eight bytes (the callsign after its airline code, then where its airports
/// start), sorted, so one flight is found without reading the rest.
class RouteBook {
  final ByteData _d;
  final List<String> codes = [];
  final Map<String, (int, int)> _airlines = {};
  late final int _stops, _records;

  RouteBook(this._d) {
    final nCodes = _d.getUint32(0, Endian.little);
    final nStops = _d.getUint32(4, Endian.little);
    final nAirlines = _d.getUint32(8, Endian.little);
    var o = 12;
    for (var i = 0; i < nCodes; i++, o += 4) {
      codes.add(_text(o, 4));
    }
    _stops = o;
    o += nStops * 2;
    for (var i = 0; i < nAirlines; i++, o += 12) {
      _airlines[_text(o, 3)] =
          (_d.getUint32(o + 4, Endian.little), _d.getUint32(o + 8, Endian.little));
    }
    _records = o;
  }

  String _text(int o, int n) =>
      String.fromCharCodes([for (var i = 0; i < n; i++) _d.getUint8(o + i)]).trim();

  int _start(int record) {
    final o = _records + record * 8 + 5;
    return _d.getUint8(o) | _d.getUint8(o + 1) << 8 | _d.getUint8(o + 2) << 16;
  }

  List<int> _airportsAt(int start) {
    final out = <int>[];
    for (var i = start;; i++) {
      final v = _d.getUint16(_stops + i * 2, Endian.little);
      out.add(v & 0x7fff);
      if (v & 0x8000 != 0) return out;
    }
  }

  /// Airport codes in order, or nothing when the flight is not listed.
  List<String> find(String callsign) {
    if (callsign.length < 4 || callsign.length > 8) return const [];
    final span = _airlines[callsign.substring(0, 3)];
    if (span == null) return const [];
    final want = callsign.substring(3).padRight(5).codeUnits;
    var lo = span.$1, hi = span.$1 + span.$2 - 1;
    while (lo <= hi) {
      final mid = (lo + hi) >> 1;
      var c = 0;
      for (var i = 0; i < 5 && c == 0; i++) {
        c = _d.getUint8(_records + mid * 8 + i) - want[i];
      }
      if (c == 0) return [for (final a in _airportsAt(_start(mid))) codes[a]];
      c < 0 ? lo = mid + 1 : hi = mid - 1;
    }
    return const [];
  }

  /// Every airport reached without a stop from [code], with the airlines that
  /// go there, most flights first.
  List<(String, List<String>)> from(String code) {
    final me = codes.indexOf(code);
    if (me < 0) return const [];
    final next = <int, List<int>>{};
    final flights = <int, int>{};
    final lines = <int, Map<String, int>>{};
    _airlines.forEach((line, span) {
      for (var r = span.$1; r < span.$1 + span.$2; r++) {
        final s = _start(r);
        final to = next[s] ??= () {
          final a = _airportsAt(s);
          return [for (var i = 0; i + 1 < a.length; i++) if (a[i] == me) a[i + 1]];
        }();
        for (final t in to) {
          flights[t] = (flights[t] ?? 0) + 1;
          final l = lines[t] ??= {};
          l[line] = (l[line] ?? 0) + 1;
        }
      }
    });
    final order = flights.keys.toList()..sort((a, b) => flights[b]!.compareTo(flights[a]!));
    return [
      for (final t in order)
        if (t != me)
          (
            codes[t],
            (lines[t]!.keys.toList()
              ..sort((a, b) => lines[t]![b]!.compareTo(lines[t]![a]!)))
          )
    ];
  }

  /// Every flight that goes from [from] to [to] without a stop. With [line]
  /// only that airline is looked through.
  List<String> between(String from, String to, {String? line, int limit = 400}) {
    final a = codes.indexOf(from), b = codes.indexOf(to);
    if (a < 0 || b < 0) return const [];
    final hit = <int, bool>{};
    final out = <String>[];
    for (final e in _airlines.entries) {
      if (line != null && e.key != line) continue;
      for (var r = e.value.$1; r < e.value.$1 + e.value.$2; r++) {
        final yes = hit[_start(r)] ??= () {
          final l = _airportsAt(_start(r));
          for (var i = 0; i + 1 < l.length; i++) {
            if (l[i] == a && l[i + 1] == b) return true;
          }
          return false;
        }();
        if (!yes) continue;
        out.add('${e.key}${_text(_records + r * 8, 5)}');
        if (out.length >= limit) return out;
      }
    }
    return out;
  }

  /// How many of an airline's flights call at an airport, which shows
  /// whether that is one of its home airports.
  int calls(String line, String code) {
    final span = _airlines[line], me = codes.indexOf(code);
    if (span == null || me < 0) return 0;
    var n = 0;
    for (var r = span.$1; r < span.$1 + span.$2; r++) {
      if (_airportsAt(_start(r)).contains(me)) n++;
    }
    return n;
  }

  /// All flights of one airline.
  List<String> ofAirline(String line) {
    final span = _airlines[line];
    return span == null
        ? const []
        : [
            for (var r = span.$1; r < span.$1 + span.$2; r++)
              '$line${_text(_records + r * 8, 5)}'
          ];
  }
}
