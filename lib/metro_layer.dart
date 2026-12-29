// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:ui' show Offset;

import 'geo.dart';
import 'metro.dart';

/// The trains of one city, ready to be drawn on the world map.
class MetroLayer {
  final List<Offset> spots;
  final List<String> names;

  /// Pieces between two stations, with the colours of the lines on them.
  final Map<(int, int), List<int>> segments;
  const MetroLayer(this.spots, this.names, this.segments);

  static final Map<String, MetroLayer> _all = {};
  static List<MetroEntry>? _list;
  static final _asked = <String>{};

  static MetroLayer? at(LatLon mid, void Function() then) {
    if (_list == null) {
      if (_asked.add('')) Metros.list().then((l) { _list = l; then(); });
      return null;
    }
    MetroEntry? e;
    var far = 60.0;
    for (final x in _list!) {
      final d = distanceKm(x.at, mid);
      if (d < far) (e, far) = (x, d);
    }
    if (e == null) return null;
    final f = e.file;
    if (_all[f] == null && _asked.add(f)) {
      Metros.city(e).then((c) {
        _all[f] = MetroLayer.of(c);
        then();
      });
    }
    return _all[f];
  }

  factory MetroLayer.of(MetroCity c) {
    // The stops of the many buses are left out: the map would be full of them.
    final kept = [for (var i = 0; i < c.stops.length; i++) if (c.linesAt[i].any((k) => !c.lines[k].quiet)) i];
    final no = {for (final (k, i) in kept.indexed) i: k};
    final m = <(int, int), List<int>>{};
    for (final l in c.lines) {
      if (l.quiet) continue;
      for (final p in l.paths) {
        for (var i = 1; i < p.length; i++) {
          final x = no[p[i - 1]]!, y = no[p[i]]!;
          final v = m[x < y ? (x, y) : (y, x)] ??= [];
          if (!v.contains(l.colour)) v.add(l.colour);
        }
      }
    }
    return MetroLayer([for (final i in kept) project(c.stops[i].at.lat, c.stops[i].at.lon)], [for (final i in kept) c.stops[i].label], m);
  }
}
