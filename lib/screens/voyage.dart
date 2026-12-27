// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../app.dart';
import '../i18n.dart';
import '../pilgrim.dart';
import '../play.dart';
import '../quiet.dart';
import '../sound.dart';
import '../voyage.dart';
import '../widgets.dart';

const _gold = Color(0xFFF2C14E);
const _names = ['First journey', 'Second journey', 'Third journey', 'The way to Rome'];

/// The picture of each harbour, in the order of the sheet.
const _scenes = [
  'Salamis', 'Attalia', 'Seleucia', 'Neapolis', 'Athens', 'Ephesus', 'Caesarea', 'Troas', 'Miletus', 'Patara', 'Tyre',
  'Sidon', 'Myra', 'Fair Havens', 'Malta', 'Syracuse', 'Rhegium', 'Puteoli',
];

void paintHarbour(Canvas c, Art a, String name, Rect to) {
  final i = math.max(0, _scenes.indexOf(name));
  var from = Rect.fromLTWH(i % 3 * 480.0 + 1, i ~/ 3 * 270.0 + 1, 478, 268);
  final k = to.width / to.height;
  from = Rect.fromCenter(center: from.center, width: math.min(from.width, from.height * k), height: math.min(from.height, from.width / k));
  c.drawImageRect(a.harbours, from, to, Paint()..filterQuality = FilterQuality.medium);
}

/// A city with its own landmark; [foot] is where it touches the ground.
void paintCity(Canvas c, Art a, String name, Offset foot, double s, {double alpha = 1}) {
  final i = Sea.cities.keys.toList().indexOf(name);
  if (i < 0) return;
  c.drawImageRect(a.cities, Rect.fromLTWH(i % 6 * 192.0 + 1, i ~/ 6 * 192.0 + 1, 190, 190), Rect.fromLTWH(foot.dx - s / 2, foot.dy - s * .88, s, s),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(0, 0, 0, alpha));
}

/// One of the twelve pieces that stand or swim on the map.
void _piece(Canvas c, Art a, int i, Offset p, double s, {double turn = 0, bool flip = false, double alpha = 1}) {
  c.save();
  c.translate(p.dx, p.dy);
  if (turn != 0) c.rotate(turn);
  if (flip) c.scale(-1, 1);
  c.drawImageRect(a.pieces2, Rect.fromLTWH(i % 6 * 128.0, i ~/ 6 * 128.0, 128, 128), Rect.fromCenter(center: Offset.zero, width: s, height: s),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(0, 0, 0, alpha));
  c.restore();
}

class _Scene extends CustomPainter {
  final Art a;
  final String name;
  const _Scene(this.a, this.name);
  @override
  void paint(Canvas c, Size z) => paintHarbour(c, a, name, Offset.zero & z);
  @override
  bool shouldRepaint(_Scene o) => o.name != name;
}

Map<String, dynamic> _done() => store.games['paul'] is Map ? Map<String, dynamic>.from(store.games['paul'] as Map) : {};
int _stars(int leg) => _done()['$leg'] is int ? (_done()['$leg'] as int).clamp(0, 3) : 0;

/// Each journey may be started; its harbours follow one after the other.
bool open(Sea sea, Leg l) => l.number == 0 || sea.legs[l.number - 1].voyage != l.voyage || _stars(l.number - 1) > 0;

class PaulScreen extends StatefulWidget {
  const PaulScreen({super.key});
  @override
  State<PaulScreen> createState() => _PaulScreenState();
}

class _PaulScreenState extends State<PaulScreen> {
  @override
  Widget build(BuildContext context) => FutureBuilder(
      future: Future.wait([Art.load(), Sea.load()]),
      builder: (context, _) {
        final a = Art.now, sea = Sea.now;
        if (a == null || sea == null) return const Page2('In the Footsteps of Saint Paul', []);
        return Page2('In the Footsteps of Saint Paul', [
          Text(tr('Sail the great sea from harbour to harbour, through wind and storm'), style: txt(16, c: pal.muted)),
          if (sea.legs.every((l) => _stars(l.number) > 0))
            Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(tr('You have sailed every way of Saint Paul.'), style: txt(18, w: 700, c: pal.accent))),
          for (var v = 0; v < 4; v++) ...[
            Heading(_names[v]),
            Material(
                color: pal.raised,
                borderRadius: BorderRadius.circular(22),
                clipBehavior: Clip.antiAlias,
                child: Column(children: [
                  for (final l in sea.legs.where((l) => l.voyage == v)) _row(a, sea, l),
                ])),
          ],
        ], action: const SoundButton());
      });

  Widget _row(Art a, Sea sea, Leg l) {
    final free = open(sea, l), s = _stars(l.number);
    return InkWell(
        onTap: !free
            ? null
            : () async {
                await play(SailScreen(l));
                if (mounted) setState(() {});
              },
        child: Opacity(
            opacity: free ? 1 : .45,
            child: Padding(
                padding: const EdgeInsets.all(10),
                child: Row(children: [
                  ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(width: 104, height: 62, child: CustomPaint(painter: _Scene(a, l.to)))),
                  const SizedBox(width: 14),
                  Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(HolyWay.stop(l.to), style: txt(17, w: 700)),
                    Text(tr('from {0}', [HolyWay.stop(l.from)]), style: txt(14, c: pal.muted)),
                  ])),
                  if (!free) Icon(Icons.lock_outline_rounded, color: pal.muted) else StarRow(s),
                ]))));
  }
}

class StarRow extends StatelessWidget {
  final int n;
  final double size;
  const StarRow(this.n, {super.key, this.size = 20});
  @override
  Widget build(BuildContext context) => Semantics(
      label: '$n/3',
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        for (var i = 0; i < 3; i++) Icon(i < n ? Icons.star_rounded : Icons.star_outline_rounded, size: size, color: i < n ? _gold : pal.edge)
      ]));
}

class SailScreen extends StatefulWidget {
  final Leg leg;

  /// How far along the way, for the test pictures; 1 is the harbour.
  final double? at;
  const SailScreen(this.leg, {super.key, this.at});
  @override
  State<SailScreen> createState() => _SailScreenState();
}

class _SailScreenState extends State<SailScreen> with SingleTickerProviderStateMixin, WidgetsBindingObserver, QuietGame {
  final sea = Sea.now!, art = Art.now!;
  late Voyage v = Voyage(sea, widget.leg);
  late final Ticker ticker = createTicker(_tick);
  final frame = ValueNotifier(0);
  Duration _before = Duration.zero;
  Offset? finger;
  Offset centre = Offset.zero;
  double scale = 1, turn = 0;
  Size size = Size.zero;
  bool left = false, fast = false;

  /// The direction of the steering wheel, from 0 for east to 7, or null.
  int? wheel;
  ui.Image? map;
  Rect region = Rect.zero;
  double _drawnAt = 0;

  // What was heard last.
  int _hull = 3, _bread = 0;
  double _boost = 0, _loud = -1, _creak = 3;
  bool _light = false;

  Leg get leg => widget.leg;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (widget.at case final k?) {
      v.at = leg.way[((leg.way.length - 1) * k).round()];
      v.heading = (leg.way[math.min(leg.way.length - 1, ((leg.way.length - 1) * k).round() + 2)] - v.at).direction;
      v.want = k == 1 ? null : v.heading;
      v.speed = Offset.fromDirection(v.heading, leg.speed);
      v.time = 1;
      v.eaten.add(0);
      if (k == 1) v.state = Sail.arrived;
      frame.value = 1;
    } else {
      ticker.start();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s != AppLifecycleState.resumed) finger = wheel = null;
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    Sound.endLoops();
    ticker.dispose();
    frame.dispose();
    map?.dispose();
    super.dispose();
  }

  void _tick(Duration t) {
    var dt = (t - _before).inMicroseconds / 1e6;
    _before = t;
    if (dt > .1) dt = .1;
    // A fast wind: everything goes more quickly, the ship, the waves and the storm.
    if (fast) dt *= 1.8;
    if (wheel case final d?) {
      v.want = d * math.pi / 4;
    } else if (finger case final f?) {
      final d = (f - size.center(Offset.zero)) / scale + centre - v.at;
      v.want = d.distance < 4 ? null : d.direction;
    } else {
      v.want = null;
    }
    // Small steps, so that a slow phone does not jump over a cape.
    for (var k = (dt / .02).ceil(); k > 0; k--) {
      v.step(dt / (dt / .02).ceil());
    }
    if (v.speed.dx.abs() > 1.5) left = v.speed.dx < 0;
    turn += (((v.speed.dy / leg.speed).clamp(-1, 1) * .22 * (left ? -1 : 1)) - turn) * .08;
    _hear();
    if (v.state != Sail.going) {
      ticker.stop();
      if (v.state == Sail.arrived) {
        final d = _done();
        if (v.stars > _stars(leg.number)) d['${leg.number}'] = v.stars;
        store.games['paul'] = d;
        unawaited(store.save());
      }
      setState(() {});
    }
    frame.value++;
  }

  /// The sea, the wind, the rain and the wood, as it is just now.
  void _hear() {
    if (v.hull < _hull) Sound.play('hit', gap: 300);
    if (v.eaten.length > _bread) Sound.play('bread', volume: .8);
    if (v.boost > _boost + 1) Sound.play('splash', volume: .8, vary: .1, gap: 900);
    if (v.flash && !_light) Sound.play('thunder', vary: .12, gap: 2000);
    _hull = v.hull;
    _bread = v.eaten.length;
    _boost = v.boost;
    _light = v.flash;
    final run = (v.speed.distance / leg.speed).clamp(0.0, 1.3) / 1.3, wild = v.leg.storm || v.inCloud;
    if (v.time > _creak) {
      _creak = v.time + (wild ? 2 : 5) + math.Random().nextDouble() * 5;
      if (run > .2) Sound.play('creak', volume: wild ? .8 : .5, vary: .2);
    }
    if (v.state == Sail.arrived) {
      Sound.play('bell');
      Sound.loop('sea', .25);
      Sound.loop('wind', 0);
      Sound.loop('rain', 0);
    } else if (v.state == Sail.broken) {
      Sound.endLoops();
    } else if (v.time - _loud > .12 || v.time < _loud) {
      _loud = v.time;
      Sound.loop('sea', (.3 + .4 * run) * (leg.storm ? 1.3 : 1));
      Sound.loop('wind', wild ? .75 : .12 + .22 * run);
      Sound.loop('rain', leg.storm ? .6 : v.inCloud ? .35 : 0);
    }
  }

  void _again() {
    setState(() {
      v = Voyage(sea, leg);
      _hull = 3;
      _bread = 0;
      _boost = 0;
      _creak = 3;
      _loud = -1;
      finger = wheel = null;
      _before = Duration.zero;
    });
    ticker.start();
  }

  /// Draws land and shallows once for this crossing.
  void _paintMap(double dpr) {
    final want = scale * dpr;
    if (map != null && (_drawnAt - want).abs() < want * .15) return;
    _drawnAt = want;
    var r = Rect.fromPoints(leg.a, leg.b);
    for (final p in leg.way) {
      r = r.expandToInclude(Rect.fromCircle(center: p, radius: 1));
    }
    r = Rect.fromLTRB(r.left - size.width / scale * .9, r.top - size.height / scale * .9, r.right + size.width / scale * .9, r.bottom + size.height / scale * .9)
        .intersect(sea.box);
    region = r;
    final k = math.min(math.min(want, 3.0), 4000.0 / math.max(r.width, r.height));
    final rec = ui.PictureRecorder(), c = Canvas(rec);
    c.scale(k);
    c.translate(-r.left, -r.top);
    c.drawRect(r.inflate(4), Paint()..shader = ui.Gradient.linear(r.topCenter, r.bottomCenter, const [Color(0xFF3F9DB5), Color(0xFF2B7F9F)]));
    final land = Path()..fillType = PathFillType.evenOdd;
    for (final l in sea.coasts) {
      land.addPolygon(l, true);
    }
    for (final (w, col) in const [(26.0, 0x2EA8E0DC), (15.0, 0x47B4E8DF), (7.0, 0x73C9F0E2)]) {
      c.drawPath(land, Paint()..style = PaintingStyle.stroke..strokeJoin = StrokeJoin.round..strokeWidth = w..color = Color(col));
    }
    c.drawPath(land, Paint()..shader = ui.Gradient.linear(const Offset(0, 150), const Offset(0, 1150), const [Color(0xFFC6D09A), Color(0xFFE0D7A4), Color(0xFFEBD3A0)], const [0, .55, 1]));
    c.drawPath(land, Paint()..style = PaintingStyle.stroke..strokeJoin = StrokeJoin.round..strokeWidth = 1.3..color = const Color(0xFFA98A55));
    // Between Sicily and Italy the sea is so narrow that the coasts would touch.
    Path narrow(List<(double, double)> l) => Path()..addPolygon([for (final (lon, lat) in l) Offset((lon - sea.x0) * 100 * Sea.squeeze, (sea.y1 - lat) * 100)], false);
    final p0 = Paint()..style = PaintingStyle.stroke..strokeJoin = StrokeJoin.round;
    c.drawPath(narrow(const [(15.625, 38.15), (15.63, 38.18), (15.655, 38.24)]), p0..strokeWidth = 6.4..color = const Color(0xFFA98A55));
    c.drawPath(narrow(const [(15.61, 38.1), (15.63, 38.18), (15.66, 38.25), (15.675, 38.29)]), p0..strokeWidth = 4.4..strokeCap = StrokeCap.round..color = const Color(0xFF8CCFD0));
    for (final (p, i) in sea.deco.where((d) => r.inflate(20).contains(d.$1)).toList()..sort((x, y) => x.$1.dy.compareTo(y.$1.dy))) {
      _piece(c, art, i, p, i == 0 ? 25 : 18);
    }
    final pic = rec.endRecording();
    map?.dispose();
    map = pic.toImageSync((r.width * k).ceil(), (r.height * k).ceil());
    pic.dispose();
  }

  Widget _chip(Widget child) => Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(color: pal.surface.withValues(alpha: .88), borderRadius: BorderRadius.circular(16)),
      child: child);

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: const Color(0xFF2B7F9F),
      body: LayoutBuilder(builder: (context, b) {
        size = b.biggest;
        scale = math.max(size.shortestSide / leg.view, math.max(size.width / sea.box.width, size.height / sea.box.height));
        _paintMap(MediaQuery.devicePixelRatioOf(context));
        return Stack(fit: StackFit.expand, children: [
          Semantics(
              label: tr('From {0} to {1}', [HolyWay.stop(leg.from), HolyWay.stop(leg.to)]),
              child: Listener(
                  behavior: HitTestBehavior.opaque,
                  onPointerDown: (e) => finger = e.localPosition,
                  onPointerMove: (e) => finger = e.localPosition,
                  onPointerUp: (_) => finger = null,
                  onPointerCancel: (_) => finger = null,
                  child: CustomPaint(size: Size.infinite, painter: _SeaPainter(this)))),
          quietTop(context,
              frame: frame,
              title: tr('To {0}', [HolyWay.stop(leg.to)]),
              start: () => v.time < 7,
              score: () => Semantics(
                  label: tr('Ship {0} of 3, bread {1} of 3', [v.hull, v.eaten.length]),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    for (var i = 0; i < 3; i++)
                      Icon(i < v.hull ? Icons.favorite_rounded : Icons.favorite_border_rounded, size: 17, color: i < v.hull ? const Color(0xFFE0685A) : pal.edge),
                    const SizedBox(width: 6),
                    for (var i = 0; i < 3; i++)
                      Icon(Icons.shopping_basket_rounded, size: 17, color: i < v.eaten.length ? _gold : pal.edge),
                  ])),
              buttons: [
                SquareButton(Icons.arrow_back_rounded, tr('Back'), () => Navigator.of(context).pop()),
                SquareButton(Icons.air_rounded, fast ? tr('Normal wind') : tr('Fast wind'), () => setState(() => fast = !fast), on: fast),
                const SoundButton(),
              ]),
          if (v.state == Sail.going)
            Positioned(
                right: 12, bottom: 14 + MediaQuery.paddingOf(context).bottom,
                child: ShipWheel(wheel, (d) {
                  if (d != wheel) setState(() => wheel = d);
                })),
          Positioned(
              left: 16,
              right: size.width < 700 ? 16 : 220,
              bottom: (size.width < 700 ? 34 + ShipWheel.size : 20) + MediaQuery.paddingOf(context).bottom,
              child: ValueListenableBuilder(
                  valueListenable: frame,
                  builder: (_, __, ___) => v.state != Sail.going
                      ? const SizedBox.shrink()
                      : Column(mainAxisSize: MainAxisSize.min, children: [
                          if (v.time < 7)
                            _chip(Text(
                                leg.storm
                                    ? tr('A storm! Follow the lightning to Malta.')
                                    : leg.number.isEven || _done().isEmpty
                                        ? tr('Hold a handle of the wheel, or your finger where the ship should go. With the wind it is fast, against it slow.')
                                        : tr('Collect the three baskets of bread. Rocks hurt the ship, and dark clouds push it away.'),
                                textAlign: TextAlign.center, style: txt(16, w: 600))),
                          if (leg.storm && v.cargo)
                            Padding(
                                padding: const EdgeInsets.only(top: 10),
                                child: BigButton('Throw the cargo overboard', () {
                                  Sound.play('splash', pitch: .75);
                                  v.throwCargo();
                                }, icon: Icons.inventory_2_outlined)),
                        ]))),
          if (v.state != Sail.going) _end(),
        ]);
      }));

  Widget _end() {
    final won = v.state == Sail.arrived;
    final next = leg.number + 1 < sea.legs.length ? sea.legs[leg.number + 1] : null;
    final (words, passage) = leg.story;
    return ColoredBox(
        color: Colors.black.withValues(alpha: .45),
        child: SafeArea(
            child: Center(
                child: SingleChildScrollView(
                    padding: const EdgeInsets.all(18),
                    child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 520),
                        child: Material(
                            color: pal.surface,
                            borderRadius: BorderRadius.circular(26),
                            clipBehavior: Clip.antiAlias,
                            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, mainAxisSize: MainAxisSize.min, children: [
                              if (won) AspectRatio(aspectRatio: 16 / 9, child: CustomPaint(painter: _Scene(art, leg.to))),
                              Padding(
                                  padding: const EdgeInsets.all(20),
                                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                                    if (won) ...[
                                      Row(children: [
                                        Expanded(child: Text(HolyWay.stop(leg.to), style: txt(27, w: 700, h: 1.15))),
                                        StarRow(v.stars, size: 30),
                                      ]),
                                      const SizedBox(height: 10),
                                      Text(tr(words), style: txt(18, h: 1.45)),
                                      const SizedBox(height: 8),
                                      Text(passageText(passage), style: txt(16, w: 700, c: pal.accent)),
                                    ] else ...[
                                      Text(tr('The ship needs repair. Nobody is hurt.'), style: txt(22, w: 700)),
                                    ],
                                    const SizedBox(height: 18),
                                    if (won && next != null && next.voyage == leg.voyage)
                                      BigButton(tr('Sail on to {0}', [HolyWay.stop(next.to)]),
                                          () => Navigator.of(context).pushReplacement(MaterialPageRoute<void>(builder: (_) => SailScreen(next))),
                                          icon: Icons.sailing_rounded)
                                    else if (won)
                                      BigButton('Back to the harbours', () => Navigator.of(context).pop()),
                                    if (!won) BigButton('Try again', _again),
                                    if (won && v.stars < 3) ...[
                                      const SizedBox(height: 10),
                                      BigButton('Sail this way again', _again, quiet: true),
                                    ],
                                  ])),
                            ])))))));
  }
}

/// The steering wheel of a ship. Its eight handles are the eight directions;
/// the ship sails that way while one is held. A finger may slide around.
class ShipWheel extends StatelessWidget {
  final int? at;
  final ValueChanged<int?> turn;
  const ShipWheel(this.at, this.turn, {super.key});
  static const size = 176.0;

  void _to(Offset p) {
    final d = p - const Offset(size / 2, size / 2);
    turn(d.distance < 17 ? null : ((d.direction / (math.pi / 4)).round() + 8) % 8);
  }

  @override
  Widget build(BuildContext context) => Semantics(
      label: tr('Steering wheel'),
      child: Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: (e) => _to(e.localPosition),
          onPointerMove: (e) => _to(e.localPosition),
          onPointerUp: (_) => turn(null),
          onPointerCancel: (_) => turn(null),
          child: RepaintBoundary(child: CustomPaint(size: const Size.square(size), painter: _WheelPainter(at, lang)))));
}

class _WheelPainter extends CustomPainter {
  final int? at;
  final String language;
  _WheelPainter(this.at, this.language);

  /// The letters of the directions, as sailors of each language write them.
  List<String> get _points => switch (language) {
        'es' || 'it' => const ['E', 'SE', 'S', 'SO', 'O', 'NO', 'N', 'NE'],
        'fr' => const ['E', 'SE', 'S', 'SO', 'O', 'NO', 'N', 'NE'],
        'de' => const ['O', 'SO', 'S', 'SW', 'W', 'NW', 'N', 'NO'],
        'ar' => const ['ق', 'ج ق', 'ج', 'ج غ', 'غ', 'ش غ', 'ش', 'ش ق'],
        'el' => const ['Α', 'ΝΑ', 'Ν', 'ΝΔ', 'Δ', 'ΒΔ', 'Β', 'ΒΑ'],
        _ => const ['E', 'SE', 'S', 'SW', 'W', 'NW', 'N', 'NE'],
      };

  @override
  void paint(Canvas c, Size z) {
    final m = z.center(Offset.zero), r = z.width / 2, rim = r * .56;
    const wood = Color(0xFF9A5F2E), dark = Color(0xFF5E3717), light = Color(0xFFC98A4B);
    c.drawCircle(m, r, Paint()..color = const Color(0x40101820));
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4, u = Offset.fromDirection(a), on = i == at;
      c.drawLine(m, m + u * (r * .7), Paint()..strokeWidth = 9..color = dark);
      c.drawLine(m, m + u * (r * .7), Paint()..strokeWidth = 5.5..color = wood);
      // The handle is the button, large enough for a thumb.
      final p = m + u * (r * .8), b = on ? 20.0 : 18.0;
      c.drawCircle(p + const Offset(0, 1.5), b + 1.5, Paint()..color = dark);
      c.drawCircle(p, b, Paint()..shader = ui.Gradient.radial(p - Offset(b * .3, b * .4), b * 1.6, on ? const [Color(0xFFFFE9A8), Color(0xFFE0A42A)] : const [light, wood]));
      final t = TextPainter(
          text: TextSpan(text: _points[i],
              style: txt(i.isEven ? 16 : 12.5, w: 800, c: on ? const Color(0xFF3A2208) : Colors.white, h: 1)),
          textDirection: TextDirection.ltr)
        ..layout();
      t.paint(c, p - Offset(t.width / 2, t.height / 2));
    }
    c.drawCircle(m, rim, Paint()..style = PaintingStyle.stroke..strokeWidth = 15..color = dark);
    c.drawCircle(m, rim, Paint()..style = PaintingStyle.stroke..strokeWidth = 11..color = wood);
    c.drawCircle(m, rim + 2.5, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = light);
    for (var i = 0; i < 16; i++) {
      c.drawCircle(m + Offset.fromDirection((i + .5) * math.pi / 8, rim), 1.6, Paint()..color = const Color(0xFFF2C14E));
    }
    c.drawCircle(m, 17, Paint()..color = dark);
    c.drawCircle(m, 14.5, Paint()..shader = ui.Gradient.radial(m - const Offset(4, 5), 20, const [Color(0xFFFFE08A), Color(0xFFB87A1C)]));
    c.drawCircle(m, 4.5, Paint()..color = dark);
  }

  @override
  bool shouldRepaint(_WheelPainter o) => o.at != at || o.language != language;
}

class _SeaPainter extends CustomPainter {
  final _SailScreenState s;
  _SeaPainter(this.s) : super(repaint: s.frame);

  static final _drops = () {
    final r = math.Random(5);
    return [for (var i = 0; i < 90; i++) Offset(r.nextDouble(), r.nextDouble())];
  }();

  @override
  void paint(Canvas c, Size z) {
    final v = s.v, k = s.scale, t = v.time, box = s.sea.box;
    c.clipRect(Offset.zero & z);
    final hw = z.width / k / 2, hh = z.height / k / 2;
    // A little ahead of the ship, and never beyond the edge of the map.
    final ahead = v.at + Offset(math.cos(v.heading), math.sin(v.heading)) * 14;
    s.centre = Offset(ahead.dx.clamp(math.min(hw, box.center.dx), math.max(box.right - hw, box.center.dx)),
        ahead.dy.clamp(math.min(hh, box.center.dy), math.max(box.bottom - hh, box.center.dy)));
    final sh = v.shake > 0 ? Offset(math.sin(t * 70), math.cos(t * 57)) * 4 * v.shake : Offset.zero;
    c.save();
    c.translate(z.width / 2 + sh.dx, z.height / 2 + sh.dy);
    c.scale(k);
    c.translate(-s.centre.dx, -s.centre.dy);
    final view = Rect.fromCenter(center: s.centre, width: hw * 2 + 40, height: hh * 2 + 40);
    if (s.map case final m?) {
      c.drawImageRect(m, Rect.fromLTWH(0, 0, m.width.toDouble(), m.height.toDouble()), s.region, Paint()..filterQuality = FilterQuality.low);
    }
    // Small waves run with the wind.
    final wind = v.wind, w = Paint()..style = PaintingStyle.stroke..strokeWidth = 1.1..strokeCap = StrokeCap.round;
    const cell = 34.0;
    for (var gx = (view.left / cell).floor(); gx * cell < view.right; gx++) {
      for (var gy = (view.top / cell).floor(); gy * cell < view.bottom; gy++) {
        final q = (gx * 73856093 ^ gy * 19349663) & 1023, ph = (t * .33 + q / 1023) % 1;
        final p = Offset((gx + (q % 31) / 31) * cell, (gy + (q % 17) / 17) * cell) + Offset.fromDirection(wind, ph * 22);
        if (s.sea.isLand(p)) continue;
        w.color = Colors.white.withValues(alpha: .5 * math.sin(ph * math.pi));
        final u = Offset.fromDirection(wind, 5.5), n = Offset(-u.dy, u.dx) * .28;
        c.drawPath(Path()..moveTo(p.dx, p.dy)..quadraticBezierTo(p.dx + u.dx * .5 + n.dx, p.dy + u.dy * .5 + n.dy, p.dx + u.dx, p.dy + u.dy), w);
      }
    }
    final big = v.leg.view * .125;
    void name(String text, Offset at, double size, [double alpha = 1]) {
      final tp = TextPainter(
          text: TextSpan(text: text, style: txt(size / k, w: 700, c: Colors.white.withValues(alpha: alpha)).copyWith(shadows: [Shadow(color: Colors.black87, blurRadius: 5 / k)])),
          textDirection: lang == 'ar' ? TextDirection.rtl : TextDirection.ltr)
        ..layout();
      tp.paint(c, at + Offset(-tp.width / 2, 0));
    }

    // The other cities along the way, each with what it is known for.
    final shown = <Offset>[];
    for (final (n, p) in [...s.sea.sights]..sort((x, y) => x.$2.dy.compareTo(y.$2.dy))) {
      if (n == v.leg.from || n == v.leg.to || !view.inflate(big).contains(p)) continue;
      if ((p - v.leg.a).distance < big * 1.4 || (p - v.leg.b).distance < big * 1.4) continue;
      if (shown.any((o) => (o - p).distance < big)) continue;
      shown.add(p);
      paintCity(c, s.art, n, p, big * 1.15);
      name(n == 'Alexandria' ? tr('Alexandria') : HolyWay.stop(n), p + Offset(0, big * .06), 13, .92);
    }
    // Harbours: where it began, and where it goes.
    for (final (p, harbour, goal) in [(v.leg.a, v.leg.from, false), (v.leg.b, v.leg.to, true)]) {
      if (goal) {
        final r = (t * .6) % 1;
        c.drawCircle(p, 8 + 12 * r, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.6..color = _gold.withValues(alpha: 1 - r));
      }
      // The harbour lies at the shore; its city stands on the land behind it.
      final town = s.sea.sights.where((x) => x.$1 == harbour).firstOrNull?.$2;
      final foot = town == null ? p : p + (town - p) * math.min(1, big * .5 / math.max(.1, (town - p).distance));
      town == null ? _piece(c, s.art, 10, p - Offset(0, big * .3), big * .9) : paintCity(c, s.art, harbour, foot, big * 1.5);
      name(HolyWay.stop(harbour), Offset(p.dx, math.max(p.dy + 6, foot.dy + big * .1)), 15);
    }
    for (final (i, f) in v.leg.food.indexed) {
      if (v.eaten.contains(i)) continue;
      c.drawCircle(f, big * .42, Paint()..shader = ui.Gradient.radial(f, big * .45, const [Color(0x99FFE9A8), Color(0x00FFE9A8)]));
      _piece(c, s.art, 7, f + Offset(0, math.sin(t * 2 + i) * 1.2), big * .52);
    }
    for (final (i, d) in v.dolphins.indexed) {
      final a = t * 1.1 + i * 2, up = math.sin(a);
      if (up > -.15) _piece(c, s.art, 8, d + Offset(math.cos(a) * -11, -up * 6), big * .6, turn: math.cos(a) * -.5, alpha: (up * 4 + .6).clamp(0, 1));
    }
    // The wake, then the ship on its waves.
    final back = v.speed.distance / v.leg.speed;
    if (back > .12) {
      final u = Offset.fromDirection(v.speed.direction + math.pi), n = Offset(-u.dy, u.dx);
      for (final m in const [-1, 1]) {
        c.drawPath(
            Path()
              ..moveTo(v.at.dx + u.dx * 3 + n.dx * 2 * m, v.at.dy + 3 + u.dy * 3 + n.dy * 2 * m)
              ..quadraticBezierTo(v.at.dx + u.dx * 13 + n.dx * 3 * m, v.at.dy + 3 + u.dy * 13 + n.dy * 3 * m, v.at.dx + (u.dx * 26 + n.dx * 8 * m) * back,
                  v.at.dy + 3 + (u.dy * 26 + n.dy * 8 * m) * back),
            Paint()..style = PaintingStyle.stroke..strokeWidth = 1.7..strokeCap = StrokeCap.round..color = Colors.white.withValues(alpha: .55 * back.clamp(0, 1)));
      }
    }
    final rough = v.leg.storm || v.inCloud ? 2.4 : 1;
    _piece(c, s.art, 6, v.at + Offset(0, math.sin(t * 2.3) * .7 * rough - big * .1), big, turn: s.turn + math.sin(t * 1.7) * .035 * rough, flip: s.left);
    for (final cl in v.clouds) {
      final p = cl.at(t);
      c.drawOval(Rect.fromCenter(center: p + const Offset(0, 8), width: cl.size * 2, height: cl.size * 1.1), Paint()..color = const Color(0x33101A2C));
      _piece(c, s.art, 9, p, cl.size * 2.5, alpha: .9);
    }
    c.restore();

    if (v.leg.storm) {
      // Night, rain and lightning.
      final light = v.flash ? 1 - (t % 5) / 1.7 : 0.0;
      final eye = (v.at - s.centre) * k + z.center(Offset.zero);
      c.drawRect(Offset.zero & z, Paint()..shader = ui.Gradient.radial(eye, z.shortestSide * .8,
          [Color.fromRGBO(10, 16, 40, .28 * (1 - light)), Color.fromRGBO(8, 12, 32, .82 * (1 - light * .8))]));
      if (t % 5 < .12) c.drawRect(Offset.zero & z, Paint()..color = const Color(0x66E8EEFF));
      final rain = Paint()..color = const Color(0x55CFE0F4)..strokeWidth = 1.4;
      final d = Offset.fromDirection(math.pi / 2 + .45, 26);
      for (final p in _drops) {
        final q = Offset((p.dx * 1.3 * z.width - (t * 210 + p.dy * 400) % (z.width * .3)), (p.dy * z.height + t * 760) % (z.height + 40) - 20);
        c.drawLine(q, q + d, rain);
      }
    }
    _guide(c, z, k);
  }

  /// The wind, and an arrow to the harbour while it cannot be seen.
  void _guide(Canvas c, Size z, double k) {
    final v = s.v, m = Offset(46, z.height - 52);
    c.drawCircle(m, 30, Paint()..color = pal.surface.withValues(alpha: .85));
    c.save();
    c.translate(m.dx, m.dy);
    c.rotate(v.wind);
    final p = Paint()..color = pal.ink..style = PaintingStyle.stroke..strokeWidth = 3..strokeCap = StrokeCap.round;
    for (final (y, l) in const [(-7.0, 13.0), (0.0, 19.0), (7.0, 13.0)]) {
      c.drawPath(Path()..moveTo(-l * .9, y)..quadraticBezierTo(-l * .2, y - 4, l * .3, y)..lineTo(l * .75, y), p);
    }
    c.drawPath(Path()..moveTo(12, -7)..lineTo(19, 0)..lineTo(12, 7), p);
    c.restore();
    if (v.state != Sail.going) return;
    final at = (v.at - s.centre) * k + z.center(Offset.zero), to = (v.leg.b - s.centre) * k + z.center(Offset.zero);
    final seen = Rect.fromLTRB(20, 90, z.width - 20, z.height - 40).contains(to);
    if (seen || v.leg.storm && !v.flash) return;
    final a = (to - at).direction, q = at + Offset.fromDirection(a, 78);
    c.save();
    c.translate(q.dx, q.dy);
    c.rotate(a);
    final arrow = Path()..moveTo(20, 0)..lineTo(-12, -14)..lineTo(-5, 0)..lineTo(-12, 14)..close();
    c.drawPath(arrow, Paint()..color = _gold);
    c.drawPath(arrow, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = const Color(0xCC3A2A08));
    c.restore();
  }

  @override
  bool shouldRepaint(_SeaPainter o) => true;
}
