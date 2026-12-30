// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter/widgets.dart';

import 'geo.dart';
import 'i18n.dart';

/// A great river: its line, ready to draw, and its name.
class River {
  final String _name;
  final int rank;
  final Path path = Path();
  final List<List<Offset>> pieces = [];
  late final Rect box;

  /// Named in every language of the app; the smaller ones only by their name on the spot.
  final List? _names;
  River(this._name, this.rank, List l, this._names) {
    var x0 = 9.0, y0 = 9.0, x1 = -9.0, y1 = -9.0;
    for (final p in l) {
      final v = p as List, pts = <Offset>[];
      for (var i = 0; i + 1 < v.length; i += 2) {
        final o = project((v[i + 1] as num) / 1000, (v[i] as num) / 1000);
        pts.add(o);
        final u = o * unit;
        i == 0 ? path.moveTo(u.dx, u.dy) : path.lineTo(u.dx, u.dy);
        if (o.dx < x0) x0 = o.dx;
        if (o.dx > x1) x1 = o.dx;
        if (o.dy < y0) y0 = o.dy;
        if (o.dy > y1) y1 = o.dy;
      }
      pieces.add(pts);
    }
    box = Rect.fromLTRB(x0, y0, x1, y1);
  }

  /// Paths are drawn in these units, so that they stay sharp.
  static const unit = 1e5;
  bool get known => _names != null;
  String get name {
    final i = _langs.indexOf(lang);
    return i < 0 || _names == null ? _name : '${_names[i]}';
  }

  static List<String> _langs = const [];
  /// The zoom from which it is drawn.
  double get from => const [2.6, 2.6, 3.0, 3.7, 4.3, 5.0, 5.6, 6.6][rank.clamp(0, 7)];
}

/// The name of a lake, and where on the water it stands.
class Lake {
  final Offset pos;
  final double from;
  final List _names;
  const Lake(this.pos, this.from, this._names);
  static List<String> _langs = const [];
  static List<Lake> all = const [];
  String get name => '${_names[3 + _langs.indexOf(lang).clamp(0, 6)]}';
}

class Rivers {
  static List<River>? _all;
  static bool _asked = false;

  /// Null until they are read; then [then] is called.
  static List<River>? ready(VoidCallback then) {
    if (_all == null && !_asked) {
      _asked = true;
      load().then((_) => then());
    }
    return _all;
  }

  static Future<List<River>> load() async {
    final j = jsonDecode(utf8.decode((await rootBundle.load('assets/rivers.json')).buffer.asUint8List())) as Map, names = j['names'] as Map;
    River._langs = [for (final l in j['langs'] as List) '$l'];
    final w = jsonDecode(utf8.decode((await rootBundle.load('assets/lakes.json')).buffer.asUint8List())) as Map;
    Lake._langs = [for (final l in w['langs'] as List) '$l'];
    Lake.all = [for (final x in w['lakes'] as List) Lake(project((x[1] as num).toDouble(), (x[0] as num).toDouble()), (x[2] as num).toDouble(), x as List)];
    return _all = [for (final r in j['rivers'] as List) River('${r[0]}', r[1] as int, r[2] as List, names[r[0]] as List?)];
  }
}
