// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import 'net.dart';
import 'app.dart';
import 'store.dart';
import 'version.dart';

/// What the airports themselves say about a flight, through AeroDataBox and
/// the person's own key.
class Official {
  final DateTime? leaves, planned, lands, landsPlanned;
  final String gate, terminal, desk, gateIn, terminalIn, belt, status;
  final DateTime asked;
  const Official(this.leaves, this.planned, this.lands, this.landsPlanned, this.gate, this.terminal, this.desk, this.gateIn,
      this.terminalIn, this.belt, this.status, this.asked);

  bool get cancelled => status == 'Canceled';
  Duration? get late => leaves == null || planned == null ? null : leaves!.difference(planned!);

  static DateTime? _time(dynamic side, List<String> names) {
    if (side is! Map) return null;
    for (final n in names) {
      final v = side[n];
      if (v is Map && v['utc'] is String) {
        final d = DateTime.tryParse('${v['utc']}'.trim().replaceFirst(' ', 'T'));
        if (d != null) return d.toUtc();
      }
    }
    return null;
  }

  /// Takes the flight that leaves from [from]; the same number can fly several
  /// legs on one day.
  static Official? read(String body, String from, DateTime now) {
    if (body.trim().isEmpty) return null;
    final j = jsonDecode(body);
    final l = j is List ? j : j is Map && j['data'] is List ? j['data'] as List : const [];
    for (final f in l) {
      if (f is! Map) continue;
      final d = f['departure'], a = f['arrival'];
      if (d is! Map || d['airport'] is! Map || (d['airport'] as Map)['icao'] != from) continue;
      String w(dynamic side, String k) {
        final v = side is Map ? side[k] : null;
        // Short, plain values only: they are shown and kept.
        return v is String && RegExp(r'^[\w ,./-]{1,16}$').hasMatch(v) ? v : '';
      }

      return Official(_time(d, const ['runwayTime', 'revisedTime', 'predictedTime', 'scheduledTime']), _time(d, const ['scheduledTime']),
          _time(a, const ['runwayTime', 'revisedTime', 'predictedTime', 'scheduledTime']), _time(a, const ['scheduledTime']), w(d, 'gate'),
          w(d, 'terminal'), w(d, 'checkInDesk'), w(a, 'gate'), w(a, 'terminal'), w(a, 'baggageBelt'), w(f, 'status'), now);
    }
    return null;
  }
}

enum OfficialTrouble { none, key, limit, unknown, network }

class Officials extends ChangeNotifier {
  final Map<String, Official> known = {};
  final Map<String, DateTime> _tried = {};
  String busy = '';
  OfficialTrouble trouble = OfficialTrouble.none;

  static String _id(Trip t) => '${t.callsign} ${t.day} ${t.from}';
  Official? of(Trip t) => known[_id(t)];

  /// "ME 202" is asked as ME202; an airline without a short code by its call sign.
  static Uri question(String callsign, String label, String day, String from) {
    final n = label.replaceAll(' ', '');
    final path = '${RegExp(r'^(?=.*[A-Z])[A-Z0-9]{2}\d{1,4}[A-Z]?$').hasMatch(n) ? 'number/$n' : 'callsign/$callsign'}/$day';
    const q = {'dateLocalRole': 'Departure', 'withAircraftImage': 'false', 'withLocation': 'false'};
    return from == 'rapid'
        ? Uri.https('aerodatabox.p.rapidapi.com', '/flights/$path', q)
        : Uri.https('prod.api.market', '/api/v1/aedbx/aerodatabox/flights/$path', q);
  }

  /// Asks by itself only on the day, and at most twice an hour.
  void maybe(Trip t, DateTime? leaves, DateTime now) {
    if (store.dataKey.isEmpty || leaves == null || busy.isNotEmpty) return;
    final d = leaves.difference(now), last = _tried[_id(t)];
    if (d.inHours >= 10 || d.inHours < -14 || last != null && now.difference(last).inMinutes < 30) return;
    ask(t);
  }

  Future<void> ask(Trip t) async {
    if (busy.isNotEmpty || store.dataKey.isEmpty || t.callsign.isEmpty || live.paused) return;
    final id = busy = _id(t);
    _tried[id] = DateTime.now();
    trouble = OfficialTrouble.none;
    notifyListeners();
    final http = HttpClient()
      ..connectionTimeout = const Duration(seconds: 12)
      ..userAgent = appAgent;
    try {
      final at = question(t.callsign, offline.flightLabel(t.callsign), t.day, store.dataFrom);
      Net.ask(at);
      final req = await http.getUrl(at);
      // The key must never follow to another address.
      req.followRedirects = false;
      if (store.dataFrom == 'rapid') {
        req.headers.set('X-RapidAPI-Key', store.dataKey);
        req.headers.set('X-RapidAPI-Host', 'aerodatabox.p.rapidapi.com');
      } else {
        req.headers.set('x-api-market-key', store.dataKey);
      }
      final res = await req.close().timeout(const Duration(seconds: 20));
      final body = await res.transform(utf8.decoder).join().timeout(const Duration(seconds: 20));
      if (res.statusCode == 401 || res.statusCode == 403) {
        trouble = OfficialTrouble.key;
      } else if (res.statusCode == 429 || res.statusCode == 402) {
        trouble = OfficialTrouble.limit;
      } else if (res.statusCode == 204 || res.statusCode == 404) {
        trouble = OfficialTrouble.unknown;
      } else if (res.statusCode != 200) {
        trouble = OfficialTrouble.network;
      } else {
        final o = Official.read(body, t.from, DateTime.now());
        if (o == null) {
          trouble = OfficialTrouble.unknown;
        } else {
          known[id] = o;
          final x = store.trips.where((x) => x.together(t)).firstOrNull;
          if (x != null) {
            String? v(String s) => s.isEmpty ? null : s;
            store.setTrip(x.copy(gate: v(o.gate), gateIn: v(o.gateIn), term: v(o.terminal), termIn: v(o.terminalIn)));
          }
        }
      }
    } catch (_) {
      trouble = OfficialTrouble.network;
    } finally {
      http.close(force: true);
      busy = '';
      notifyListeners();
    }
  }
}

final officials = Officials();
