// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/material.dart' show IconData, Icons, ValueNotifier;

import 'i18n.dart';
import 'offline.dart';
import 'world.dart';

/// What can be shown inside an airport: name, icon, and how close the map has
/// to be. The first ones win when there is no room for all.
const groundKinds = <String, (String, IconData, double)>{
  'exit': ('Exit or entrance', Icons.exit_to_app_rounded, 15.4),
  'pass': ('Passport control', Icons.badge_rounded, 14.8),
  'check': ('Security check', Icons.security_rounded, 14.8),
  'customs': ('Customs', Icons.gavel_rounded, 15),
  'bags': ('Baggage claim', Icons.luggage_rounded, 14.8),
  'park': ('Parking', Icons.local_parking_rounded, 14),
  'wc': ('Toilets', Icons.wc_rounded, 15.4),
  'duty': ('Duty free', Icons.shopping_bag_rounded, 15),
  'pray': ('Prayer room', Icons.church_rounded, 15),
  'lounge': ('Lounge', Icons.weekend_rounded, 15.2),
  'water': ('Drinking water', Icons.water_drop_rounded, 15.6),
  'shower': ('Shower', Icons.shower_rounded, 15.6),
  'help': ('Pharmacy or first aid', Icons.medical_services_rounded, 15.6),
  'train': ('Train or bus', Icons.train_rounded, 15),
  'food': ('Food and drink', Icons.restaurant_rounded, 16.2),
  'cash': ('Cash and exchange', Icons.payments_rounded, 16.4),
  'taxi': ('Taxi', Icons.local_taxi_rounded, 15.6),
};

/// Each kind has its own colour, dark enough for a white sign on it.
const groundColours = <String, Color>{
  'exit': Color(0xFF1B7F3B), 'pass': Color(0xFF3F4DB0), 'check': Color(0xFFA8431A), 'customs': Color(0xFF4E5D6C),
  'bags': Color(0xFF6D4C41), 'park': Color(0xFF0B4FA8), 'wc': Color(0xFF1673D1), 'duty': Color(0xFF7430A8),
  'pray': Color(0xFF8A6A00), 'lounge': Color(0xFF5B5470), 'water': Color(0xFF00808F), 'shower': Color(0xFF00796B),
  'help': Color(0xFFC62828), 'train': Color(0xFF37474F), 'food': Color(0xFFC05200), 'cash': Color(0xFF4B7A1E),
  'taxi': Color(0xFF8F6B00),
};

/// Signs that are square on the road too.
const squareSigns = {'park', 'exit'};

/// Only these kinds are drawn when somebody asked for them.
final groundOnly = ValueNotifier<Set<String>>(const {});

/// "A2" comes before "A10".
int gateOrder(String x, String y) {
  final r = RegExp(r'\d+|\D+'), a = [for (final m in r.allMatches(x)) m[0]!], b = [for (final m in r.allMatches(y)) m[0]!];
  for (var i = 0; i < a.length && i < b.length; i++) {
    final p = int.tryParse(a[i]), q = int.tryParse(b[i]);
    final c = p != null && q != null ? p.compareTo(q) : a[i].compareTo(b[i]);
    if (c != 0) return c;
  }
  return a.length - b.length;
}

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

final _termName = RegExp(r'(?:Terminal|Terminale|Terminál|Aérogare)\s*([0-9]{1,2}[A-Z]?|[A-Z])\b', caseSensitive: false);

/// "2E" of "Terminal 2E - Hall K"; empty for a building without a number.
String termOf(String building) => _termName.firstMatch(building)?[1]?.toUpperCase() ?? '';

/// "Terminal 2" is also right for 2A and 2B, as London writes them.
bool sameTerm(String building, String term) {
  final b = termOf(building), t = term.toUpperCase().replaceAll(RegExp('^T(?:ERMINAL)? ?(?=[0-9])'), '');
  return b.isNotEmpty && t.isNotEmpty && (b == t || RegExp(r'^\d+$').hasMatch(t) && RegExp('^$t[A-Z]\$').hasMatch(b));
}

/// The terminals from which planes leave, when there is more than one.
List<String> termsOf(AirMap m) {
  final l = {for (final g in m.gates) termOf(m.terminalAt(g.$2))}..remove('');
  final out = [for (final t in l) if (!RegExp(r'^\d+[A-Z]$').hasMatch(t) || !l.contains(t.substring(0, t.length - 1))) t];
  // A terminal whose gates are not on the map yet is still a terminal.
  for (final (n, _) in m.buildings) {
    final t = termOf(n);
    if (t.isNotEmpty && !out.any((x) => x == t || sameTerm('Terminal $t', x) || sameTerm('Terminal $x', t))) out.add(t);
  }
  out.sort(gateOrder);
  return out.length > 1 ? out : const [];
}

/// Walking time between two places at one airport.
int walkBetween(Airport a, AirMap m, Offset p, Offset q) =>
    walkMinutes(groundMetres(a, p, q), other: m.buildingAt(p) != m.buildingAt(q));
