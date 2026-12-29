// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:ui' as ui;

import 'package:flutter/services.dart';

/// The pictures of the games, read once when somebody plays.
class Art {
  final ui.Image pieces, harbours, pieces2, cities;
  Art(this.pieces, this.harbours, this.pieces2, this.cities);

  static Future<Art>? _all;
  static Future<Art> load() => _all ??= _load();
  static Art? now;

  static Future<Art> _load() async {
    Future<ui.Image> pic(String f) async {
      final b = await rootBundle.load('assets/play/$f');
      final c = await ui.instantiateImageCodec(b.buffer.asUint8List(b.offsetInBytes, b.lengthInBytes));
      return (await c.getNextFrame()).image;
    }

    return now = Art(await pic('pieces.png'), await pic('harbours.webp'), await pic('sea-pieces.png'), await pic('cities.png'));
  }
}
