// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart' show IconData, Icons;

import 'i18n.dart';
import 'offline.dart';
import 'world.dart';

/// What can be shown inside an airport: name, icon, and how close the map has
/// to be. The first ones win when there is no room for all.
const groundKinds = <String, (String, IconData, double)>{
  'pray': ('Prayer room', Icons.church_rounded, 15),
  'lounge': ('Lounge', Icons.weekend_rounded, 15.2),
  'wc': ('Toilets', Icons.wc_rounded, 15.6),
  'water': ('Drinking water', Icons.water_drop_rounded, 15.6),
  'shower': ('Shower', Icons.shower_rounded, 15.6),
  'help': ('Pharmacy or first aid', Icons.medical_services_rounded, 15.6),
  'train': ('Train or bus', Icons.train_rounded, 15),
  'food': ('Food and drink', Icons.restaurant_rounded, 16.2),
  'cash': ('Cash and exchange', Icons.payments_rounded, 16.4),
  'taxi': ('Taxi', Icons.local_taxi_rounded, 15.6),
};

/// A place inside or beside a terminal.
class GroundPlace {
  final String kind, name, level;
  final Offset pos;
  const GroundPlace(this.kind, this.name, this.level, this.pos);

  String get title => name.isEmpty ? tr(groundKinds[kind]?.$1 ?? '') : name;
  String get label => level.isEmpty ? title : tr('{0}, level {1}', [title, level]);
}

double groundMetres(Airport a, Offset p, Offset q) =>
    (p - q).distance * 40075016 * math.cos(a.lat * math.pi / 180);

/// Corridors are never straight, so a third is added; 75 metres a minute is a
/// calm pace. Another building means stairs, doors or a bus.
int walkMinutes(double metres, {bool other = false}) =>
    math.max(1, (metres * 1.35 / 75).ceil()) + (other ? 4 : 0);

String gateKey(String s) =>
    s.toUpperCase().replaceAll('GATE', '').replaceAll(RegExp(r'[^A-Z0-9]'), '');

/// Gates that fit what was typed: the exact one, or else likely ones.
/// "7" also finds "07" and "B7".
List<(String, Offset)> findGates(AirMap m, String typed) {
  final k = gateKey(typed);
  if (k.isEmpty) return const [];
  String bare(String s) => s.replaceAllMapped(
      RegExp(r'(^|[A-Z])0+(\d)'), (x) => '${x[1]}${x[2]}');
  List<(String, Offset)> where(bool Function(String) f) =>
      [for (final g in m.gates) if (f(gateKey(g.$1))) g];
  for (final f in <bool Function(String)>[
    (g) => g == k,
    (g) => bare(g) == bare(k),
    (g) => RegExp(r'^\d+$').hasMatch(k) && g.replaceAll(RegExp(r'^[A-Z]+'), '') == k,
    (g) => g.startsWith(k),
  ]) {
    final l = where(f);
    if (l.isNotEmpty) return l..sort((a, b) => a.$1.compareTo(b.$1));
  }
  return const [];
}

/// The closest place of every kind, nearest first.
List<(GroundPlace, double)> closestPlaces(Airport a, AirMap m, Offset from) {
  final best = <String, (GroundPlace, double)>{};
  for (final p in m.places) {
    final d = groundMetres(a, from, p.pos), b = best[p.kind];
    if (b == null || d < b.$2) best[p.kind] = (p, d);
  }
  return best.values.toList()..sort((x, y) => x.$2.compareTo(y.$2));
}

/// Walking time between two places at one airport.
int walkBetween(Airport a, AirMap m, Offset p, Offset q) =>
    walkMinutes(groundMetres(a, p, q), other: m.buildingAt(p) != m.buildingAt(q));
