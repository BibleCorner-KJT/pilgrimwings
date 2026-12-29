// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app.dart';
import '../i18n.dart';
import '../quiet.dart';
import '../solitaire.dart';
import '../sound.dart';
import '../widgets.dart';
import 'table.dart';

class SolitaireStart extends StatelessWidget {
  const SolitaireStart({super.key});
  @override
  Widget build(BuildContext context) => GameStart('Solitaire', 'The classic card game for one. Not every deal can be solved.',
          waiting: () => Solitaire.read(savedGame('solitaire')['state']) == null ? null : const SolitaireScreen(),
          ways: [
            ('New game', [('One card at a time', null, () => const SolitaireScreen(draw: 1)), ('Three cards at a time', null, () => const SolitaireScreen(draw: 3))]),
          ],
          rules: const [
            'Bring all cards to the four places at the top, each suit from the ace to the king.',
            'In the columns the cards go down one by one, red on black and black on red. Only a king goes into an empty column.',
            'Tap a card and it finds its place by itself, or pull it there. Tap the pile for new cards.',
          ]);
}

class SolitaireScreen extends StatefulWidget {
  /// A new game with this many cards at once; null goes on.
  final int? draw;
  final Solitaire? still;
  const SolitaireScreen({super.key, this.draw, this.still});
  @override
  State<SolitaireScreen> createState() => _SolitaireScreenState();
}

/// Where everything lies on a table of some size.
class CardTable {
  final double w, h, gap, left, top;
  final Size z;
  final Solitaire g;
  const CardTable._(this.g, this.z, this.w, this.h, this.gap, this.left, this.top);
  factory CardTable(Solitaire g, Size z) {
    // Seven columns side by side, and room for the longest one.
    final w = math.min(z.width / 7.75, z.height / 1.42 / 3.9).clamp(20.0, 128.0), gap = math.min(w * .22, (z.width - w * 7) / 8);
    return CardTable._(g, z, w, w * 1.42, gap, (z.width - w * 7 - gap * 6) / 2, 4);
  }

  double x(int column) => left + column * (w + gap);
  double get under => top + h + gap * 1.3;

  /// How far the cards of a column lie apart: closed ones close together.
  (double, double) steps(int p) {
    final n = g.piles[p].length, shut = g.hidden[p], room = z.height - under - h - 4;
    var a = h * .11, b = h * .27;
    final need = shut * a + math.max(0, n - shut - 1) * b;
    if (need > room) {
      a *= room / need;
      b *= room / need;
    }
    return (a, b);
  }

  Offset place(int pile, int at) {
    if (pile < 7) {
      final (a, b) = steps(pile);
      final shut = g.hidden[pile];
      return Offset(x(pile), under + math.min(at, shut) * a + math.max(0, at - shut) * b);
    }
    if (pile < 11) return Offset(x(pile - 7), top);
    if (pile == 12) return Offset(x(6), top);
    // Of the open cards the last three are seen.
    final n = g.piles[11].length, show = g.draw == 3 ? 3 : 1, k = math.max(0, at - math.max(0, n - show));
    return Offset(x(5) - (math.min(show, n) - 1 - k) * w * .28, top);
  }

  /// The pile and card under a point.
  (int, int)? hit(Offset p) {
    for (final pile in const [12, 11, 7, 8, 9, 10]) {
      final n = g.piles[pile].length;
      if ((place(pile, math.max(0, n - 1)) & Size(w, h)).contains(p)) return (pile, n - 1);
    }
    for (var c = 0; c < 7; c++) {
      if (p.dx < x(c) - gap / 2 || p.dx > x(c) + w + gap / 2 || p.dy < under) continue;
      final n = g.piles[c].length;
      for (var i = n - 1; i >= 0; i--) {
        final q = place(c, i);
        if (p.dy >= q.dy && (i < n - 1 || p.dy <= q.dy + h)) return (c, i);
      }
      return n == 0 ? (c, -1) : null;
    }
    return null;
  }

  /// The pile on which cards let go at [p], the middle of the first one, land.
  int? target(Offset p, List<int> cards) {
    int? best;
    var far = w * 1.1;
    for (var t = 0; t < 11; t++) {
      if (!g.fits(cards, t)) continue;
      final d = (place(t, math.max(0, g.piles[t].length - 1)) + Offset(w / 2, h / 2) - p).distance;
      if (d < far) (best, far) = (t, d);
    }
    return best;
  }
}

class _SolitaireScreenState extends State<SolitaireScreen> with SingleTickerProviderStateMixin, QuietGame, TableGame {
  late Solitaire g;
  late final fly = AnimationController(vsync: this, duration: const Duration(milliseconds: 210), value: 1);

  /// Cards that are pulled: from where, and how far.
  (int, int)? held;
  Offset by = Offset.zero;

  /// Cards that glide to their place: where each came from.
  Map<int, Offset> came = {};
  (int, int, int)? hint;
  Size? _z;
  bool _ending = false;

  @override
  void initState() {
    super.initState();
    g = widget.still ?? (widget.draw == null ? Solitaire.read(savedGame('solitaire')['state']) : null) ?? Solitaire.deal(widget.draw ?? 1, math.Random().nextInt(1 << 30));
  }

  @override
  void dispose() {
    fly.dispose();
    super.dispose();
  }

  void _save() {
    if (widget.still == null) saveGame('solitaire', g.won ? {} : {'state': g.state});
  }

  Map<int, Offset> _where() {
    final z = _z;
    if (z == null) return {};
    final t = CardTable(g, z);
    return {for (var p = 0; p < 13; p++) for (final (i, c) in g.piles[p].indexed) c: t.place(p, i)};
  }

  /// Does something to the cards and lets them glide.
  void _change(bool Function() f, {String sound = 'move', Map<int, Offset>? from}) {
    final old = from ?? _where();
    if (!f()) return;
    final now = _where();
    setState(() {
      came = {for (final e in old.entries) if (now[e.key] != e.value) e.key: e.value};
      hint = null;
      held = null;
      by = Offset.zero;
    });
    fly.forward(from: 0);
    Sound.play(g.won ? 'finish' : sound, vary: .06, volume: .7);
    _save();
  }

  void _tap(Offset p) {
    final hit = CardTable(g, _z!).hit(p);
    if (hit == null || _ending) return;
    final (pile, at) = hit;
    if (pile == 12) return _change(g.turn, sound: 'tick');
    if (at < 0) return;
    final to = g.goal(pile, at);
    if (to >= 0) _change(() => g.move(pile, at, to));
  }

  void _start(Offset p) {
    final hit = CardTable(g, _z!).hit(p);
    if (hit == null || hit.$2 < 0 || g.lift(hit.$1, hit.$2).isEmpty || _ending) return;
    setState(() {
      held = hit;
      by = Offset.zero;
      hint = null;
    });
  }

  void _let() {
    final h = held;
    if (h == null) return;
    final t = CardTable(g, _z!), cards = g.lift(h.$1, h.$2), at = t.place(h.$1, h.$2) + by;
    final to = t.target(at + Offset(t.w / 2, t.h / 2), cards);
    final from = _where();
    for (final (i, c) in cards.indexed) {
      from[c] = t.place(h.$1, h.$2 + i) + by;
    }
    if (to != null && to != h.$1) {
      _change(() => g.move(h.$1, h.$2, to), from: from);
    } else {
      setState(() {
        came = {for (final c in cards) c: from[c]!};
        held = null;
        by = Offset.zero;
      });
      fly.forward(from: 0);
    }
  }

  /// All cards are open: the rest goes up by itself.
  Future<void> _finish() async {
    _ending = true;
    while (mounted && !g.won) {
      final h = g.hint();
      if (h == null || h.$3 < 7) break;
      _change(() => g.move(h.$1, h.$2, h.$3), sound: 'tick');
      await Future<void>.delayed(const Duration(milliseconds: 95));
    }
    if (mounted) setState(() => _ending = false);
  }

  void _new() => _change(() {
        g = Solitaire.deal(g.draw, math.Random().nextInt(1 << 30));
        return true;
      });

  @override
  Widget build(BuildContext context) => table(context,
      title: 'Solitaire',
      status: g.won ? tr('All in their place!') : tr('{0} moves', [g.moves]),
      buttons: [
        SquareButton(Icons.undo_rounded, tr('Undo'), () => _change(() {
              if (!g.canUndo) return false;
              g.undo();
              return true;
            })),
        SquareButton(Icons.lightbulb_outline_rounded, tr('Hint'), () {
          setState(() => hint = g.hint());
          if (hint == null) say(tr(g.piles[12].isEmpty && g.piles[11].isEmpty ? 'Nothing fits any more. Undo some moves, or begin a new game.' : 'Turn new cards'));
        }),
        SquareButton(Icons.refresh_rounded, tr('New game'), () async {
          if (g.won || g.moves == 0 || await askNew(context)) _new();
          if (mounted) hideMenu();
        }),
      ],
      body: (z) {
        _z = z;
        return Stack(fit: StackFit.expand, children: [
          GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (d) => _tap(d.localPosition),
              onPanStart: (d) => _start(d.localPosition),
              onPanUpdate: (d) => held == null ? null : setState(() => by += d.delta),
              onPanEnd: (_) => _let(),
              onPanCancel: _let,
              child: Semantics(label: tr('Solitaire'), child: AnimatedBuilder(animation: fly, builder: (_, __) => CustomPaint(painter: CardsPainter(g, held, by, came, Curves.easeOutCubic.transform(fly.value), hint, pal))))),
          if (g.open && !_ending) Positioned(left: 0, right: 0, bottom: 14, child: Center(child: SizedBox(width: 260, child: BigButton('Finish by itself', _finish, icon: Icons.auto_awesome_rounded)))),
          if (g.won && !_ending) GameOver(tr('All in their place! {0} moves.', [g.moves]), _new),
        ]);
      });
}

const _red = Color(0xFFC62F2B), _black = Color(0xFF1B2229);

/// Spade, heart, club or diamond, drawn so that every device shows the same.
Path suitPath(int suit, Offset m, double s) {
  final p = Path(), h = s / 2;
  switch (suit) {
    case 1:
      p
        ..moveTo(m.dx, m.dy + h)
        ..cubicTo(m.dx - h * 1.5, m.dy - h * .15, m.dx - h * .75, m.dy - h * 1.25, m.dx, m.dy - h * .4)
        ..cubicTo(m.dx + h * .75, m.dy - h * 1.25, m.dx + h * 1.5, m.dy - h * .15, m.dx, m.dy + h);
    case 3:
      p.addPolygon([m + Offset(0, -h), m + Offset(h * .74, 0), m + Offset(0, h), m + Offset(-h * .74, 0)], true);
    case 0:
      p
        ..moveTo(m.dx, m.dy - h)
        ..cubicTo(m.dx + h * 1.5, m.dy + h * .1, m.dx + h * .75, m.dy + h * 1.05, m.dx + h * .08, m.dy + h * .38)
        ..lineTo(m.dx + h * .34, m.dy + h)
        ..lineTo(m.dx - h * .34, m.dy + h)
        ..lineTo(m.dx - h * .08, m.dy + h * .38)
        ..cubicTo(m.dx - h * .75, m.dy + h * 1.05, m.dx - h * 1.5, m.dy + h * .1, m.dx, m.dy - h);
    default:
      p
        ..fillType = PathFillType.nonZero
        ..addOval(Rect.fromCircle(center: m + Offset(0, -h * .48), radius: h * .46))
        ..addOval(Rect.fromCircle(center: m + Offset(-h * .5, h * .18), radius: h * .46))
        ..addOval(Rect.fromCircle(center: m + Offset(h * .5, h * .18), radius: h * .46))
        ..addPolygon([m + Offset(-h * .1, -h * .1), m + Offset(h * .1, -h * .1), m + Offset(h * .34, h), m + Offset(-h * .34, h)], true);
  }
  return p;
}

class CardsPainter extends CustomPainter {
  final Solitaire g;
  final (int, int)? held;
  final Offset by;
  final Map<int, Offset> came;
  final double t;
  final (int, int, int)? hint;
  final Pal look;
  const CardsPainter(this.g, this.held, this.by, this.came, this.t, this.hint, this.look);

  static const ranks = ['A', '2', '3', '4', '5', '6', '7', '8', '9', '10', 'J', 'Q', 'K'];
  static final Map<(int, int, bool), TextPainter> _texts = {};
  static TextPainter _rank(int r, double size, bool red) {
    if (_texts.length > 200) _texts.clear();
    return _texts[(r, (size * 4).round(), red)] ??= TextPainter(text: TextSpan(text: ranks[r], style: figure(size, c: red ? _red : _black)), textDirection: TextDirection.ltr)..layout();
  }

  /// One card, face up.
  static void face(Canvas c, int card, Rect r) {
    final w = r.width, red = Solitaire.red(card), suit = Solitaire.suit(card), k = Solitaire.rank(card), col = Paint()..color = red ? _red : _black;
    final box = RRect.fromRectAndRadius(r, Radius.circular(w * .1));
    c.drawRRect(box.shift(Offset(0, w * .02)).inflate(w * .012), Paint()..color = const Color(0x40000000));
    c.drawRRect(box, Paint()..color = const Color(0xFFFDFBF5));
    final n = _rank(k, w * .33, red);
    n.paint(c, r.topLeft + Offset(w * .08, w * .03));
    c.drawPath(suitPath(suit, r.topLeft + Offset(w * .78, w * .21), w * .24), col);
    final m = r.center + Offset(0, w * .17);
    if (k < 10) {
      c.drawPath(suitPath(suit, m, w * .6), col);
      return;
    }
    // Jack, queen and king: a medal in the colour of the suit, with a crown.
    c.drawCircle(m, w * .33, Paint()..color = (red ? _red : const Color(0xFF26455F)).withValues(alpha: .14));
    c.drawCircle(m, w * .33, Paint()..style = PaintingStyle.stroke..strokeWidth = w * .022..color = const Color(0xFFC79A3A));
    final gold = Paint()..color = const Color(0xFFD6A53C), y = m.dy - w * .1;
    if (k == 10) {
      c.drawPath(Path()..moveTo(m.dx - w * .19, y + w * .05)..quadraticBezierTo(m.dx, y - w * .16, m.dx + w * .19, y + w * .05)..close(), gold);
      c.drawPath(Path()..moveTo(m.dx + w * .1, y - w * .02)..quadraticBezierTo(m.dx + w * .3, y - w * .2, m.dx + w * .16, y - w * .2)..quadraticBezierTo(m.dx + w * .1, y - w * .13, m.dx + w * .1, y - w * .02), col);
    } else {
      final up = k == 12 ? .17 : .12;
      c.drawPath(
          Path()
            ..moveTo(m.dx - w * .19, y + w * .05)
            ..lineTo(m.dx - w * .21, y - w * up)
            ..lineTo(m.dx - w * .09, y - w * .04)
            ..lineTo(m.dx, y - w * (up + .04))
            ..lineTo(m.dx + w * .09, y - w * .04)
            ..lineTo(m.dx + w * .21, y - w * up)
            ..lineTo(m.dx + w * .19, y + w * .05)
            ..close(),
          gold);
      for (final (x, v) in [(-.21, up), (.0, up + .04), (.21, up)]) {
        c.drawCircle(Offset(m.dx + w * x, y - w * v), w * .025, col);
      }
    }
    c.drawPath(suitPath(suit, m + Offset(0, w * .12), w * .24), col);
  }

  /// The back: deep blue with a compass rose.
  static void back(Canvas c, Rect r) {
    final w = r.width, box = RRect.fromRectAndRadius(r, Radius.circular(w * .1));
    c.drawRRect(box.shift(Offset(0, w * .02)).inflate(w * .012), Paint()..color = const Color(0x40000000));
    c.drawRRect(box, Paint()..color = const Color(0xFFFDFBF5));
    final i = RRect.fromRectAndRadius(r.deflate(w * .06), Radius.circular(w * .06));
    c.drawRRect(i, Paint()..shader = ui.Gradient.linear(r.topLeft, r.bottomRight, const [Color(0xFF1C5C93), Color(0xFF0D3558)]));
    c.drawRRect(i.deflate(w * .05), Paint()..style = PaintingStyle.stroke..strokeWidth = w * .016..color = const Color(0x99D6A53C));
    final m = r.center;
    for (final (n, long, col) in const [(4, .27, Color(0xFFD6A53C)), (4, .17, Color(0xFFBFD3E4))]) {
      for (var k = 0; k < n; k++) {
        final a = k * math.pi / 2 + (long < .2 ? math.pi / 4 : 0), u = Offset(math.cos(a), math.sin(a)), v = Offset(-u.dy, u.dx);
        c.drawPath(Path()..addPolygon([m + u * (w * long), m + v * (w * .045), m - v * (w * .045)], true), Paint()..color = col);
      }
    }
    c.drawCircle(m, w * .035, Paint()..color = const Color(0xFFFDFBF5));
  }

  @override
  void paint(Canvas c, Size z) {
    final q = CardTable(g, z), size = Size(q.w, q.h);
    final empty = Paint()..style = PaintingStyle.stroke..strokeWidth = 1.6..color = look.edge;
    for (final p in const [7, 8, 9, 10, 12, 0, 1, 2, 3, 4, 5, 6]) {
      if (g.piles[p].isNotEmpty && p < 7) continue;
      final r = q.place(p, 0) & size;
      c.drawRRect(RRect.fromRectAndRadius(r.deflate(1), Radius.circular(q.w * .1)), empty);
      if (p > 6 && p < 11) c.drawPath(suitPath(p - 7, r.center, q.w * .42), Paint()..color = look.edge.withValues(alpha: .5));
      if (p == 12) {
        c.drawArc(Rect.fromCircle(center: r.center, radius: q.w * .2), -.6, 5.2, false, Paint()..style = PaintingStyle.stroke..strokeWidth = q.w * .05..strokeCap = StrokeCap.round..color = look.edge);
      }
    }
    final last = <void Function()>[];
    for (final p in const [12, 7, 8, 9, 10, 11, 0, 1, 2, 3, 4, 5, 6]) {
      final l = g.piles[p], begin = p < 7 ? 0 : math.max(0, l.length - (p == 11 ? 4 : 2));
      for (var i = begin; i < l.length; i++) {
        final up = p < 7 ? i >= g.hidden[p] : p != 12, card = l[i];
        var at = q.place(p, i);
        final glides = t < 1 && came[card] != null, lifted = held != null && held!.$1 == p && i >= held!.$2;
        if (glides) at = Offset.lerp(came[card], at, t)!;
        if (lifted) at += by;
        final r = at & size;
        void draw() {
          up ? face(c, card, r) : back(c, r);
          if (hint case final h? when h.$1 == p && i >= h.$2) {
            c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(q.w * .1)), Paint()..style = PaintingStyle.stroke..strokeWidth = 3.5..color = const Color(0xFFF2C14E));
          }
        }

        glides || lifted ? last.add(draw) : draw();
      }
    }
    if (hint case final h?) {
      final r = q.place(h.$3, math.max(0, g.piles[h.$3].length - 1)) & size;
      c.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(q.w * .1)), Paint()..style = PaintingStyle.stroke..strokeWidth = 3.5..color = const Color(0xFFF2C14E));
    }
    for (final f in last) {
      f();
    }
  }

  @override
  bool shouldRepaint(CardsPainter o) => true;
}
