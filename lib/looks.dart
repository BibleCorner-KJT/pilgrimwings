// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';

import 'airline_colors.dart';
import 'app.dart';
import 'live.dart';

/// The groups that can be told apart at a glance, with an example outline.
const planeClasses = <String, (String, String)>{
  'airliner': ('Airlines', 'a320'),
  'cargo': ('Cargo', 'b763'),
  'private': ('Private jets', 'glf5'),
  'small': ('Small planes', 'c172'),
  'heli': ('Helicopters', 'helicopter'),
  'military': ('Military', 'typhoon'),
};

const _dark = {
  'cargo': Color(0xFFFFB454), 'private': Color(0xFFB9A4FF), 'small': Color(0xFFFFE98A),
  'heli': Color(0xFF43E0CF), 'military': Color(0xFF9BEF3C),
};
const _light = {
  'cargo': Color(0xFF9A4F00), 'private': Color(0xFF5636B8), 'small': Color(0xFF6B5B00),
  'heli': Color(0xFF00695F), 'military': Color(0xFF2F6B00),
};

/// The colour of a group; airliners use the plain ink of the map.
Color classColor(String c) =>
    (pal.brightness == Brightness.dark ? _dark : _light)[c] ?? pal.ink;

const emergencyColor = Color(0xFFFF8A5C);

/// One rule for every plane: emergencies and military first, then the
/// airline's own colour, then the colour of its group.
Color colorOf(Aircraft a) {
  if (a.emergency != null) return emergencyColor;
  final c = classOf(a);
  if (c == 'military') return classColor(c);
  if (a.onGround) return pal.muted;
  return (store.liveries && (c == 'airliner' || c == 'cargo')
          ? planeColor(a.callsign, onDark: pal.brightness == Brightness.dark)
          : null) ??
      classColor(c);
}

String classOf(Aircraft a) =>
    a.kind ??= offline.classOf(a.callsign, a.type, a.category, a.military);
