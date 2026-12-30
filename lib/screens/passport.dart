// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

import '../app.dart';
import '../geo.dart';
import '../i18n.dart';
import '../offline.dart';
import '../people.dart';
import '../pilgrim.dart';
import '../store.dart';
import '../widgets.dart';
import '../world.dart';
import 'history.dart';
import 'people.dart';
import 'trips.dart';

const passportColours = [
  ('Navy', Color(0xFF12275A)), ('Burgundy', Color(0xFF6A1B2D)), ('Green', Color(0xFF17493A)),
  ('Black', Color(0xFF1B1B1F)),
];
const _gold = Color(0xFFE2BE6A), _paper = Color(0xFFF6F0DF), _inkBlue = Color(0xFF2B3A67);

/// A country the person flew to.
class Stamp {
  final String country, airport, day;
  final double km;
  final int times;
  const Stamp(this.country, this.airport, this.day, this.km, this.times);
}

/// One stamp for each country, with the first arrival there.
List<Stamp> stampsOf(Iterable<Trip> trips) {
  final l = [...trips]..sort((a, b) => '${a.day}${a.dep}'.compareTo('${b.day}${b.dep}'));
  final out = <String, Stamp>{};
  for (final t in l) {
    final a = offline.airport(t.from), b = offline.airport(t.to);
    if (a == null || b == null) continue;
    final s = out[b.country];
    out[b.country] = s == null
        ? Stamp(b.country, b.code, t.day, distanceKm(a.at, b.at), 1)
        : Stamp(s.country, s.airport, s.day, s.km, s.times + 1);
  }
  return out.values.toList();
}

class PassportScreen extends StatefulWidget {
  /// Whose passport; '' is the person who uses the app.
  final String who;
  const PassportScreen({super.key, this.who = ''});
  @override
  State<PassportScreen> createState() => _PassportScreenState();
}

class _PassportScreenState extends State<PassportScreen> {
  final pages = PageController(viewportFraction: .92);
  int at = 0;
  late String who = widget.who;

  @override
  void dispose() {
    pages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final all = {'', ...store.names};
        if (!all.contains(who)) who = '';
        final own = flown(DateTime.now(), who: who);
        final stamps = stampsOf(own);
        final holy = [for (final h in pilgrim.all) if (who.isEmpty && store.visited.contains(h.name)) h];
        final f = Flown.of(own);
        final years = {for (final t in own) t.day.substring(0, 4)}.toList()..sort((a, b) => b.compareTo(a));
        final cover = passportColours[store.passport.clamp(0, passportColours.length - 1)].$2;
        final leaves = <Widget>[
          _Cover(cover, nameOf(who), show: all.length > 1 || (personOf('')?.name.isNotEmpty ?? false)),
          _Leaf(child: _facts(f, stamps.length, holy.length)),
          for (var i = 0; i < stamps.length; i += 4)
            _Leaf(child: _four([for (final s in stamps.skip(i).take(4)) CustomPaint(painter: StampPainter(s))])),
          for (var i = 0; i < holy.length; i += 4)
            _Leaf(child: _four([for (final h in holy.skip(i).take(4)) CustomPaint(painter: HolyStampPainter(h))])),
          if (stamps.isEmpty && holy.isEmpty)
            _Leaf(child: Center(
                child: Padding(
                    padding: const EdgeInsets.all(30),
                    child: Text(tr('The first stamp comes when the first flight has landed. You can also add flights you took before.'),
                        textAlign: TextAlign.center, style: txt(18, c: _inkBlue))))),
        ];
        return Page2(who.isEmpty ? tr('My passport') : tr('Passport of {0}', [who]), [
          AlsoHere([('My history', () => openTrips(past: true)), ('Travellers', () => go(const PeopleScreen()))]),
          if (all.length > 1)
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final n in all)
                Chip2(nameOf(n), n == who, () {
                  pages.jumpToPage(0);
                  setState(() { who = n; at = 0; });
                }),
            ]),
          const SizedBox(height: 8),
          SizedBox(
              height: 470,
              child: PageView(
                  controller: pages,
                  onPageChanged: (i) => setState(() => at = i),
                  children: [
                    for (final l in leaves)
                      Padding(padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 6), child: l)
                  ])),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            IconButton(
                tooltip: tr('Page back'),
                onPressed: at == 0 ? null : () => pages.previousPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
                icon: const Icon(Icons.chevron_left_rounded)),
            Text(tr('Page {0} of {1}', [at + 1, leaves.length]), style: txt(15, c: pal.muted)),
            IconButton(
                tooltip: tr('Next page'),
                onPressed: at >= leaves.length - 1 ? null : () => pages.nextPage(duration: const Duration(milliseconds: 300), curve: Curves.easeOut),
                icon: const Icon(Icons.chevron_right_rounded)),
          ]),
          const SizedBox(height: 10),
          BigButton('Add a flight you took', () => addTrip(context, past: true), icon: Icons.add_rounded),
          if (years.isNotEmpty) ...[
            const Heading('My travel story'),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final y in years) Chip2(y, false, () => go(StoryScreen(y, who: who))),
              if (years.length > 1) Chip2('All years', false, () => go(StoryScreen('', who: who))),
            ]),
          ],
          const Heading('Cover'),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (i, (n, _)) in passportColours.indexed)
              Chip2(n, store.passport == i, () => store.change(() => store.passport = i)),
          ]),
          const SizedBox(height: 16),
          Text(tr('A keepsake, not a travel document. It stays only on this device and in your own backups.'),
              style: txt(14, c: pal.muted)),
        ]);
      });

  Widget _four(List<Widget> l) => Padding(
      padding: const EdgeInsets.all(10),
      child: Column(children: [
        for (var r = 0; r < 2; r++)
          Expanded(
              child: Row(children: [
            for (var c = 0; c < 2; c++)
              Expanded(child: r * 2 + c < l.length ? SizedBox.expand(child: l[r * 2 + c]) : const SizedBox.shrink()),
          ])),
      ]));

  Widget _facts(Flown f, int countries, int holy) {
    Widget row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
          Expanded(child: Text(k, style: txt(16, c: _inkBlue))),
          Text(v, style: figure(20, c: const Color(0xFF14213F))),
        ]));
    return Padding(
        padding: const EdgeInsets.fromLTRB(26, 26, 26, 14),
        child: ListView(padding: EdgeInsets.zero, children: [
          Text(nameOf(who), style: txt(26, w: 700, c: const Color(0xFF14213F))),
          const SizedBox(height: 10),
          row(tr('Flights'), '${f.flights}'),
          row(tr('Countries'), '$countries'),
          row(tr('Airports'), '${f.airports.length}'),
          row(tr('Distance'), distText(f.km)),
          row(tr('In the air'), '${f.time.inHours} h'),
          row(tr('Around the earth'), tr('{0} times', [(f.km / 40075).toStringAsFixed(1)])),
          if (holy > 0) row(tr('Holy places'), '$holy'),
          const SizedBox(height: 12),
          Text(
              switch (world.verses('121:8')) {
                final v? => '${v[1]} ${v[0]}',
                _ => 'The LORD shall preserve thy going out and thy coming in. Psalm 121:8'
              },
              style: txt(15, c: _inkBlue)),
        ]));
  }
}

class _Cover extends StatelessWidget {
  final Color c;
  final String name;
  final bool show;
  const _Cover(this.c, this.name, {this.show = false});
  @override
  Widget build(BuildContext context) => Container(
      decoration: BoxDecoration(
          color: c,
          borderRadius: const BorderRadius.horizontal(left: Radius.circular(8), right: Radius.circular(24)),
          border: Border.all(color: _gold.withValues(alpha: .35), width: 1.5)),
      padding: const EdgeInsets.symmetric(vertical: 34, horizontal: 20),
      child: Column(children: [
        FittedBox(child: Text('KJT PilgrimWings™\u200E', style: txt(30, w: 700, c: _gold))),
        const Spacer(),
        const CustomPaint(size: Size(190, 190), painter: _GlobePainter()),
        const Spacer(),
        Text(tr('Passport'), style: txt(34, w: 700, c: _gold)),
        if (show) FittedBox(child: Text(name, style: txt(24, w: 600, c: _gold))),
        const SizedBox(height: 4),
        Text(tr('Made by the KJT team'), style: txt(14, c: _gold)),
      ]));
}

/// A gold globe with a plane over it.
class _GlobePainter extends CustomPainter {
  const _GlobePainter();
  @override
  void paint(Canvas canvas, Size s) {
    final c = s.center(Offset.zero), r = s.width * .42;
    final p = Paint()
      ..color = _gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.2;
    canvas.drawCircle(c, r, p);
    for (final k in const [.36, .74]) {
      canvas.drawOval(Rect.fromCenter(center: c, width: r * 2 * k, height: r * 2), p);
    }
    for (final k in const [-.5, 0.0, .5]) {
      final w = math.sqrt(1 - k * k) * r;
      canvas.drawLine(c + Offset(-w, k * r), c + Offset(w, k * r), p);
    }
    final shape = offline.shapes['b789']!;
    canvas.save();
    canvas.translate(c.dx, c.dy);
    canvas.rotate(math.pi / 4);
    canvas.scale(s.width * .62 / shape.size);
    canvas.drawPath(shape.path, Paint()..color = _gold);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_GlobePainter o) => false;
}

class _Leaf extends StatelessWidget {
  final Widget child;
  const _Leaf({required this.child});
  @override
  Widget build(BuildContext context) => ClipRRect(
      borderRadius: const BorderRadius.horizontal(left: Radius.circular(8), right: Radius.circular(24)),
      child: CustomPaint(painter: const _PaperPainter(), child: child));
}

/// Paper with fine waving lines, as in a real passport.
class _PaperPainter extends CustomPainter {
  const _PaperPainter();
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = _paper);
    for (final (k, c) in const [(0, Color(0x24427A9C)), (1, Color(0x20B08A3C))]) {
      final p = Paint()
        ..color = c
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1;
      for (var i = -3; i < s.height / 13 + 3; i++) {
        final path = Path();
        for (var x = 0.0; x <= s.width; x += 6) {
          final y = i * 13.0 + 11 * math.sin(x / 46 + i * .32 + k * 1.9) + 5 * math.sin(x / 19 + k);
          x == 0 ? path.moveTo(x, y) : path.lineTo(x, y);
        }
        canvas.drawPath(path, p);
      }
    }
  }

  @override
  bool shouldRepaint(_PaperPainter o) => false;
}

/// A steady number for a word, so that a stamp always looks the same.
int _seed(String s) => s.codeUnits.fold(7, (a, b) => (a * 31 + b) & 0xffffff);

void _text(Canvas canvas, String s, Offset c, double width, double size, Color ink, {bool code = false}) {
  final t = TextPainter(
      text: TextSpan(text: s, style: (code ? figure(size, c: ink) : txt(size, w: 700, c: ink)).copyWith(height: 1)),
      textDirection: TextDirection.ltr,
      maxLines: 1)
    ..layout();
  final k = math.min(1.0, width / t.width);
  canvas.save();
  canvas.translate(c.dx, c.dy);
  canvas.scale(k);
  t.paint(canvas, Offset(-t.width / 2, -t.height / 2));
  canvas.restore();
}

/// The outline of a stamp: round, square, oval or with six or eight corners.
Path _outline(int kind, double r) => switch (kind) {
      0 => Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: r)),
      1 => Path()..addRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: r * 2, height: r * 1.74), Radius.circular(r * .16))),
      2 => Path()..addOval(Rect.fromCenter(center: Offset.zero, width: r * 2.04, height: r * 1.76)),
      _ => Path()
        ..addPolygon([
          for (var i = 0, n = kind == 3 ? 6 : 8; i < n; i++)
            Offset.fromDirection(2 * math.pi * (i + (kind == 3 ? 0 : .5)) / n, r * 1.04)
        ], true),
    };

class StampPainter extends CustomPainter {
  final Stamp s;
  const StampPainter(this.s);

  @override
  void paint(Canvas canvas, Size z) {
    final n = _seed(s.country), r = math.min(z.width, z.height) * .46;
    var ink = world.flagColors(s.country)?.$1 ?? _inkBlue;
    // Real stamps are dark: light colours of a flag are deepened.
    if (ink.computeLuminance() > .28) ink = Color.lerp(ink, const Color(0xFF101830), .55)!;
    ink = Color.lerp(ink, const Color(0xFF1A1420), .28)!;
    canvas.save();
    canvas.translate(z.width / 2, z.height / 2);
    canvas.rotate(((n >> 4) % 17 - 8) * math.pi / 180);
    final kind = n % 5;
    canvas.drawPath(_outline(kind, r), Paint()..color = ink..style = PaintingStyle.stroke..strokeWidth = 3);
    canvas.drawPath(_outline(kind, r * .92), Paint()..color = ink..style = PaintingStyle.stroke..strokeWidth = 1);
    final name = world.country(s.country);
    _text(canvas, name, Offset(0, -r * .53), r * 1.22, r * .24, ink);
    final sign = [for (final e in world.emblems) if (e.name == world.countryEnglish(s.country)) e].firstOrNull;
    if (sign != null) {
      world.draw(canvas, [(sign.icon, Offset(0, -r * .1), r * .58)], alpha: .9);
    } else if (world.flagRect(world.countryCode(s.country)) case final f?) {
      canvas.drawImageRect(world.flags, f, Rect.fromCenter(center: Offset(0, -r * .1), width: r * .7, height: r * .5),
          Paint()..filterQuality = FilterQuality.medium);
    }
    final d = DateTime.parse(s.day);
    _text(canvas, '${s.airport}  ${d.day}.${d.month}.${d.year}', Offset(0, r * .34), r * 1.5, r * .19, ink, code: true);
    _text(canvas, s.times > 1 ? tr('{0} visits', [s.times]) : distText(s.km), Offset(0, r * .58), r * 1.1, r * .16, ink);
    canvas.restore();
  }

  @override
  bool shouldRepaint(StampPainter o) => o.s != s;
}

class HolyStampPainter extends CustomPainter {
  final Holy h;
  const HolyStampPainter(this.h);

  @override
  void paint(Canvas canvas, Size z) {
    const ink = Color(0xFF7A1F2B);
    final n = _seed(h.name), r = math.min(z.width, z.height) * .46;
    canvas.save();
    canvas.translate(z.width / 2, z.height / 2);
    canvas.rotate((n % 11 - 5) * math.pi / 180);
    canvas.drawCircle(Offset.zero, r, Paint()..color = ink..style = PaintingStyle.stroke..strokeWidth = 3);
    canvas.drawCircle(Offset.zero, r * .92, Paint()..color = ink..style = PaintingStyle.stroke..strokeWidth = 1);
    paintCross(canvas, Offset(0, -r * .3), r * .74, ink, latin: h.latin);
    final p = h.title.split(RegExp('[,،] '));
    _text(canvas, p.first, Offset(0, r * .32), r * 1.6, r * .22, ink);
    _text(canvas, p.length > 1 ? p[1] : h.country, Offset(0, r * .58), r * 1.2, r * .16, ink);
    canvas.restore();
  }

  @override
  bool shouldRepaint(HolyStampPainter o) => o.h != h;
}

/// A picture of one year of travelling, to keep or to share.
class StoryScreen extends StatelessWidget {
  final String year, who;
  const StoryScreen(this.year, {super.key, this.who = ''});

  static final _card = GlobalKey();

  Future<void> _share() async {
    final o = _card.currentContext?.findRenderObject();
    if (o is! RenderRepaintBoundary) return;
    final img = await o.toImage(pixelRatio: 3);
    final b = (await img.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
    img.dispose();
    try {
      if (Platform.isAndroid) return await Native.sharePicture(b);
      final to = await getSaveLocation(suggestedName: 'travel-story${year.isEmpty ? '' : '-$year'}.png');
      if (to == null) return;
      await File(to.path).writeAsBytes(b, flush: true);
      say(tr('Picture saved'));
    } catch (_) {
      say(tr('The picture could not be saved there'));
    }
  }

  @override
  Widget build(BuildContext context) {
    final mine = flown(DateTime.now(), who: who), own = [for (final t in mine) if (t.day.startsWith(year)) t];
    final f = Flown.of(own);
    final before = {for (final t in mine) if (t.day.compareTo(year) < 0) ...[offline.airport(t.from)?.country, offline.airport(t.to)?.country]};
    final fresh = f.countries.where((c) => !before.contains(c)).length;
    final cross = own.where((t) => (offline.airport(t.from)?.lat ?? 1) * (offline.airport(t.to)?.lat ?? 1) < 0).length;
    const white = Color(0xFFFDF8EA), soft = Color(0xFFC0CBE8);
    Widget big(String n, String what) => Expanded(
        child: Column(children: [
          FittedBox(child: Text(n, style: figure(32, c: _gold))),
          Text(what, textAlign: TextAlign.center, style: txt(14, c: soft)),
        ]));
    return Page2(year.isEmpty ? tr('All my travels') : tr('My travels in {0}', [year]), [
      const SizedBox(height: 8),
      RepaintBoundary(
          key: _card,
          child: Container(
              color: const Color(0xFF0A1F4D),
              padding: const EdgeInsets.fromLTRB(18, 24, 18, 18),
              child: Column(children: [
                Text(who.isEmpty
                        ? year.isEmpty ? tr('My travels') : tr('My travels in {0}', [year])
                        : year.isEmpty ? tr('Travels of {0}', [who]) : tr('Travels of {0} in {1}', [who, year]), style: txt(26, w: 700, c: white)),
                const SizedBox(height: 16),
                AspectRatio(aspectRatio: 1.62, child: CustomPaint(painter: _WorldPainter(own))),
                const SizedBox(height: 18),
                Row(children: [
                  big('${f.flights}', f.flights == 1 ? 'flight' : 'flights'),
                  big('${f.countries.length}', f.countries.length == 1 ? 'country' : 'countries'),
                  big('${f.airports.length}', 'airports'),
                ]),
                const SizedBox(height: 14),
                Row(children: [
                  big(distText(f.km), 'flown'),
                  big('${f.time.inHours} h', tr('in the air')),
                  big((f.km / 40075).toStringAsFixed(2), tr('times around the earth')),
                ]),
                const SizedBox(height: 16),
                if (f.longest case final l?)
                  Text(tr('Longest: {0} to {1}', [offline.airport(l.$1.from)!.place, offline.airport(l.$1.to)!.place]),
                      textAlign: TextAlign.center, style: txt(16, c: white)),
                if (year.isNotEmpty && fresh > 0)
                  Text(fresh == 1 ? tr('One new country') : tr('{0} new countries', [fresh]), style: txt(16, c: white)),
                if (cross > 0)
                  Text(cross == 1 ? tr('Over the equator once') : tr('Over the equator {0} times', [cross]), style: txt(16, c: white)),
                const SizedBox(height: 14),
                Text(tr('PilgrimWings, made by the KJT team'), style: txt(13, c: soft)),
              ]))),
      const SizedBox(height: 16),
      BigButton(Platform.isAndroid ? tr('Share this picture') : tr('Save this picture'), _share,
          icon: Platform.isAndroid ? Icons.share_rounded : Icons.download_rounded),
      const SizedBox(height: 12),
      Text(tr('Nothing is sent unless you share it yourself. Times are worked out from the distance.'),
          style: txt(14, c: pal.muted)),
    ]);
  }
}

class _WorldPainter extends CustomPainter {
  final List<Trip> trips;
  const _WorldPainter(this.trips);

  @override
  void paint(Canvas canvas, Size s) {
    final tier = offline.tiers[0], n = tier.n, w = s.width;
    // From the far north to the tip of South America.
    final top = project(76, 0).dy * w;
    canvas.clipRect(Offset.zero & s);
    canvas.translate(0, -top);
    final land = Paint()..color = const Color(0xFF3A5596);
    for (var j = 0; j < n; j++) {
      for (var i = 0; i < n; i++) {
        final p = tier.cell(i, j, 0);
        if (p == null) continue;
        canvas.save();
        canvas.translate(i / n * w, j / n * w);
        canvas.scale(w / n / MapTier.unit);
        canvas.drawPath(p, land);
        canvas.restore();
      }
    }
    final line = Paint()
      ..color = _gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    for (final t in trips) {
      final a = offline.airport(t.from), b = offline.airport(t.to);
      if (a == null || b == null) continue;
      final g = greatCircle(a.at, b.at);
      for (final shift in const [-1.0, 0.0, 1.0]) {
        final path = Path();
        for (final (i, q) in g.indexed) {
          final p = (q + Offset(shift, 0)) * w;
          i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
        }
        canvas.drawPath(path, line);
      }
      for (final p in [a, b]) {
        canvas.drawCircle(p.pos * w, 2.6, Paint()..color = const Color(0xFFFDF8EA));
      }
    }
  }

  @override
  bool shouldRepaint(_WorldPainter o) => o.trips != trips;
}
