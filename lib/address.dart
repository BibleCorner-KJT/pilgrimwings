// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:io';

import 'geo.dart';
import 'i18n.dart';
import 'metro.dart';
import 'net.dart';
import 'version.dart';

/// Street addresses, from the search of OpenStreetMap. Only what was typed and
/// the name of the city's area go out, never where somebody is, and only
/// after a tap on the button for it.
class Addresses {
  static const site = 'nominatim.openstreetmap.org';

  static Uri question(String typed, LatLon city) {
    const h = .32;
    String n(double v) => v.toStringAsFixed(2);
    return Uri.https(site, '/search', {
      'q': typed.trim(),
      'format': 'jsonv2',
      'limit': '8',
      'bounded': '1',
      'viewbox': '${n(city.lon - h * 1.5)},${n(city.lat + h)},${n(city.lon + h * 1.5)},${n(city.lat - h)}',
    });
  }

  /// The name, and as much of the address as helps to know it again.
  static List<CitySpot> read(String body) {
    final j = jsonDecode(body);
    if (j is! List) return const [];
    final out = <CitySpot>[];
    for (final x in j) {
      if (x is! Map) continue;
      final la = double.tryParse('${x['lat']}'), lo = double.tryParse('${x['lon']}');
      final parts = '${x['display_name'] ?? ''}'.split(', ');
      if (la == null || lo == null || parts.first.isEmpty) continue;
      final number = RegExp(r'^\d+\S{0,3}$').hasMatch(parts.first);
      final name = parts.take(number ? 3 : 2).join(number ? ' ' : ', ');
      if (!out.any((o) => o.name == name)) out.add(CitySpot(number && parts.length > 2 ? '${parts[0]} ${parts[1]}, ${parts[2]}' : name, LatLon(la, lo), kind: 'a'));
    }
    return out;
  }

  static DateTime _last = DateTime(2000);

  static Future<List<CitySpot>> ask(String typed, LatLon city) async {
    // The service is free and asks for one question a second at most.
    final wait = _last.add(const Duration(milliseconds: 1200)).difference(DateTime.now());
    if (!wait.isNegative) await Future<void>.delayed(wait);
    _last = DateTime.now();
    final u = question(typed, city);
    final http = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..userAgent = appAgent;
    try {
      Net.ask(u);
      final req = await http.getUrl(u);
      req.followRedirects = false;
      req.headers.set('accept-language', lang);
      final res = await req.close().timeout(const Duration(seconds: 15));
      final body = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) throw HttpException('${res.statusCode}');
      return read(body);
    } finally {
      http.close(force: true);
    }
  }
}
