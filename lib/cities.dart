import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'offline.dart';

/// Photographs of cities, built into the app, so that nobody learns where a
/// person is going.
class Cities {
  static Map<String, (String, String, String, String)> all = {};

  static Future<void> load() async {
    final j = jsonDecode(await rootBundle.loadString('assets/city/cities.json')) as Map;
    all = {
      for (final MapEntry(key: k, value: v) in j.entries)
        for (final c in ['$k', ...(v as List)[0] as List]) '$c': ('$k', '${v[1]}', '${v[2]}', '${v[3]}')
    };
  }

  static String? photo(Airport? a) => switch (all[a?.iata]) { (final f, _, _, _) => 'assets/city/$f.webp', _ => null };
}
