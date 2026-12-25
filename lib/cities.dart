// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:ui' as ui;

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

  /// The last few pictures stay ready.
  static final Map<String, ui.Image> ready = {};

  static Future<ui.Image> picture(String f) async {
    if (ready[f] case final i?) return i;
    final b = await rootBundle.load(f);
    final c = await ui.instantiateImageCodec(b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes));
    final i = (await c.getNextFrame()).image;
    if (ready.length > 7) ready.remove(ready.keys.first);
    return ready[f] = i;
  }

  static String? photo(Airport? a) => switch (all[a?.iata]) { (final f, _, _, _) => 'assets/city/$f.webp', _ => null };
}
