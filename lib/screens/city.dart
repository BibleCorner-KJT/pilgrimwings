// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app.dart';
import '../cities.dart';
import '../i18n.dart';
import '../offline.dart';
import '../widgets.dart';

/// The two cities of a flight side by side, with their codes; null if there is
/// no photograph of either.
class CityBand extends StatelessWidget {
  final Airport a, b;
  final String dep, arr;
  final Widget plane;
  final double height;
  const CityBand(this.a, this.b, this.dep, this.arr, this.plane, {super.key, this.height = 218});

  static bool has(Airport a, Airport b) => Cities.photo(a) != null || Cities.photo(b) != null;

  static const _soft = [Shadow(color: Color(0xB3000000), blurRadius: 10)];

  Widget _port(Airport x, String time, bool right) => Expanded(
      child: Column(crossAxisAlignment: right ? CrossAxisAlignment.end : CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
        Text(x.code, style: figure(40, h: 1.05, c: Colors.white).copyWith(shadows: _soft)),
        Text(x.place, maxLines: 1, overflow: TextOverflow.ellipsis, style: txt(16, w: 600, c: Colors.white).copyWith(shadows: _soft)),
        if (time.isNotEmpty) Text(time, style: figure(20, c: Colors.white).copyWith(shadows: _soft)),
      ]));

  @override
  Widget build(BuildContext context) {
    final p = Cities.photo(a), q = a.iata == b.iata ? null : Cities.photo(b);
    return SizedBox(
        height: height,
        // A flight is written from left to right in every language.
        child: Directionality(
            textDirection: TextDirection.ltr,
            child: Stack(fit: StackFit.expand, children: [
                _Photos(p, q),
                const DecoratedBox(
                    decoration: BoxDecoration(
                        gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [Color(0x14000000), Color(0x33000000), Color(0xC7000000)],
                            stops: [0, .38, 1]))),
                Positioned(
                    left: 20,
                    right: 20,
                    bottom: 14,
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      _port(a, dep, false),
                      Padding(padding: const EdgeInsets.only(top: 6), child: plane),
                      _port(b, arr, true),
                    ])),
              ])));
  }
}

/// Two photographs that melt into each other. They are drawn in thin strips,
/// each a little stronger than the one before: masks and layers are drawn
/// wrongly by the graphics of some phones.
class _Photos extends StatefulWidget {
  final String? left, right;
  const _Photos(this.left, this.right);
  @override
  State<_Photos> createState() => _PhotosState();
}

class _PhotosState extends State<_Photos> {
  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_Photos o) {
    super.didUpdateWidget(o);
    if (o.left != widget.left || o.right != widget.right) _load();
  }

  Future<void> _load() async {
    for (final f in [widget.left, widget.right]) {
      if (f == null || Cities.ready.containsKey(f)) continue;
      try {
        await Cities.picture(f);
      } catch (_) {
        // Without the picture the codes stand on the plain colour.
      }
      if (mounted) setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) =>
      CustomPaint(painter: _PhotoPainter(Cities.ready[widget.left], Cities.ready[widget.right], MediaQuery.devicePixelRatioOf(context)));
}

class _PhotoPainter extends CustomPainter {
  final ui.Image? left, right;
  final double dpr;
  const _PhotoPainter(this.left, this.right, this.dpr);

  void _draw(Canvas c, ui.Image i, Rect to, Rect part, double alpha) {
    final k = math.max(to.width / i.width, to.height / i.height);
    final from = Rect.fromCenter(center: Offset(i.width / 2, i.height / 2), width: to.width / k, height: to.height / k);
    c.drawImageRect(i, Rect.fromLTRB(from.left + (part.left - to.left) / k, from.top, from.left + (part.right - to.left) / k, from.bottom), part,
        Paint()
          ..filterQuality = FilterQuality.medium
          ..isAntiAlias = false
          ..color = Color.fromRGBO(0, 0, 0, alpha));
  }

  @override
  void paint(Canvas c, Size z) {
    c.drawRect(Offset.zero & z, Paint()..color = const Color(0xFF274551));
    double snap(double x) => (x * dpr).round() / dpr;
    final both = left != null && right != null;
    final w = z.width * (both ? .56 : .74), soft = both ? z.width * .12 : z.width * .36;
    if (left case final i?) {
      final to = Rect.fromLTWH(0, 0, snap(w), z.height);
      _side(c, i, to, both ? 0 : soft, false, snap);
    }
    if (right case final i?) {
      final x = snap(z.width - w);
      _side(c, i, Rect.fromLTRB(x, 0, z.width, z.height), soft, true, snap);
    }
  }

  /// [soft] is the width of the melting edge; [start] says on which side.
  void _side(Canvas c, ui.Image i, Rect to, double soft, bool start, double Function(double) snap) {
    final full = soft == 0
        ? to
        : start
            ? Rect.fromLTRB(snap(to.left + soft), 0, to.right, to.bottom)
            : Rect.fromLTRB(to.left, 0, snap(to.right - soft), to.bottom);
    _draw(c, i, to, full, 1);
    if (soft == 0) return;
    const n = 40;
    final a = start ? to.left : full.right, b = start ? full.left : to.right;
    for (var k = 0; k < n; k++) {
      final x = snap(a + (b - a) * k / n), y = snap(a + (b - a) * (k + 1) / n);
      if (y <= x) continue;
      final v = (k + .5) / n, e = v * v * (3 - 2 * v);
      _draw(c, i, to, Rect.fromLTRB(x, 0, y, to.bottom), start ? e : 1 - e);
    }
  }

  @override
  bool shouldRepaint(_PhotoPainter o) => o.left != left || o.right != right || o.dpr != dpr;
}

/// Who took the photographs, and under which licence.
class CityCredits extends StatelessWidget {
  const CityCredits({super.key});
  @override
  Widget build(BuildContext context) {
    final seen = <String>{};
    final l = [
      for (final MapEntry(key: k, value: v) in Cities.all.entries)
        if (seen.add(v.$1)) (offline.airport(k)?.place ?? k, v)
    ]..sort((x, y) => x.$1.compareTo(y.$1));
    return Page2('City photographs', [
      Text(tr('From Wikimedia Commons, under free licences. Each was cut to size and made smaller. Tap one to see the original.'), style: txt(15, c: pal.muted)),
      const SizedBox(height: 10),
      for (final (place, (f, by, lic, page)) in l)
        ListTile(
            contentPadding: EdgeInsets.zero,
            leading: ClipRRect(
                borderRadius: BorderRadius.circular(10), child: Image.asset('assets/city/$f.webp', width: 72, height: 48, fit: BoxFit.cover, cacheWidth: 216)),
            title: Text(place, style: txt(16, w: 700)),
            subtitle: Text('$by, $lic', style: txt(13, c: pal.muted)),
            onTap: () => leaveApp(context, 'https://commons.wikimedia.org/wiki/$page', 'commons.wikimedia.org')),
    ]);
  }
}
