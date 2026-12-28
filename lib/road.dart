// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'net.dart';
import 'app.dart';
import 'geo.dart';
import 'offline.dart';
import 'version.dart';

/// A town to start from. The list is part of the app, so looking for one
/// tells nobody anything.
class Town {
  final String name, country;
  final LatLon at;
  final List<String> other;
  const Town(this.name, this.country, this.at, this.other);
}

List<(String, Town)> _towns(Uint8List b) => [
      for (final l in const LineSplitter().convert(utf8.decode(gzip.decode(b))))
        if (l.split('\t') case [final n, final c, final la, final lo, final o])
          (
            [n, if (o.isNotEmpty) ...o.split('|')].map(plain).join('|'),
            Town(n, c, LatLon(double.parse(la), double.parse(lo)), o.isEmpty ? const [] : o.split('|'))
          )
    ];

class Roads {
  static const site = 'routing.openstreetmap.de';
  static List<(String, Town)>? _all;

  /// Towns that begin with what was typed, the largest first.
  static Future<List<Town>> towns(String typed) async {
    final k = plain(typed.trim());
    if (k.length < 2) return const [];
    if (_all == null) {
      final b = await rootBundle.load('assets/play/towns.bin');
      final l = b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes);
      _all = live.paused ? _towns(l) : await compute(_towns, l);
    }
    final out = <Town>[];
    for (final (n, t) in _all!) {
      if (n.startsWith(k) || n.contains('|$k')) out.add(t);
      if (out.length > 7) break;
    }
    return out;
  }

  /// The place as it may leave the device, and as it is kept.
  static LatLon blur(LatLon l) => LatLon((l.lat * 100).round() / 100, (l.lon * 100).round() / 100);

  /// The question that leaves the device. Two decimals are about a kilometre:
  /// the area, never the street or the house.
  static Uri question(LatLon from, LatLon to, String by) {
    String p(LatLon l) => '${l.lon.toStringAsFixed(2)},${l.lat.toStringAsFixed(2)}';
    return Uri.https(site, '/routed-$by/route/v1/${by == 'car' ? 'driving' : by}/${p(from)};${p(to)}', {'overview': 'false'});
  }

  static (int, double)? read(String body) {
    final j = jsonDecode(body);
    if (j is! Map || j['code'] != 'Ok' || j['routes'] is! List || (j['routes'] as List).isEmpty) return null;
    final r = (j['routes'] as List).first as Map;
    final s = (r['duration'] as num).toDouble(), m = (r['distance'] as num).toDouble();
    return s.isFinite && m.isFinite ? ((s / 60).ceil(), m / 1000) : null;
  }

  static DateTime _last = DateTime(2000);

  /// Minutes and kilometres by car, bike or foot. Null if there is no way;
  /// throws when the service cannot be reached.
  static Future<(int, double)?> ask(LatLon from, LatLon to, String by) async {
    // The service is free and asks for one question a second at most.
    final wait = _last.add(const Duration(milliseconds: 1200)).difference(DateTime.now());
    if (!wait.isNegative) await Future<void>.delayed(wait);
    _last = DateTime.now();
    final http = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..userAgent = appAgent;
    try {
      Net.ask(question(from, to, by));
      final req = await http.getUrl(question(from, to, by));
      req.followRedirects = false;
      final res = await req.close().timeout(const Duration(seconds: 15));
      final body = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 15));
      if (res.statusCode == 400 && body.contains('NoRoute')) return null;
      if (res.statusCode != 200) throw HttpException('${res.statusCode}');
      return read(body);
    } finally {
      http.close(force: true);
    }
  }
}
