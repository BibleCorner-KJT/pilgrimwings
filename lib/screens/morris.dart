// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../morris.dart';
import '../quiet.dart';
import '../sound.dart';
import '../widgets.dart';
import 'table.dart';

/// The page before the game.
class MorrisStart extends StatelessWidget {
  const MorrisStart({super.key});
  @override
  Widget build(BuildContext context) => GameStart("Nine Men's Morris", 'An old game from Roman times. Three stones in a line are a mill, and a mill takes a stone away from the other.',
          waiting: () => (savedGame('morris')['moves'] as List?)?.isNotEmpty ?? false ? const MorrisScreen() : null,
          ways: [
            ('Two people', [('On one phone', Icons.people_rounded, () => const MorrisScreen(begin: -1))]),
            ('Against the app', [for (var i = 0; i < 3; i++) (levelNames[i], null, () => MorrisScreen(begin: i))]),
          ],
          rules: const [
            'Each side has nine stones. One after the other you put a stone on a free point.',
            'Three of your stones in a line along the board are a mill. Then you take one stone of the other side away, but not out of a mill while others are free.',
            'When all stones are on the board, you move one stone along a line to the next free point.',
            'With only three stones left you may jump to any free point.',
            'Who has only two stones left, or cannot move, has lost.',
          ]);
}

class MorrisScreen extends StatefulWidget {
  /// A new game: -1 for two people, 0 to 2 against the app; null goes on.
  final int? begin;

  /// A game to show, for the test pictures.
  final List<String>? moves;
  const MorrisScreen({super.key, this.begin, this.moves});
  @override
  State<MorrisScreen> createState() => _MorrisScreenState();
}

class _MorrisScreenState extends State<MorrisScreen> with SingleTickerProviderStateMixin, QuietGame, TableGame {
  late Morris g;
  late int level;
  int? held;
  bool thinking = false;
  late final slide = AnimationController(vsync: this, duration: const Duration(milliseconds: 280), value: 1);

  bool get alone => level >= 0;

  @override
  void initState() {
    super.initState();
    final s = savedGame('morris');
    level = widget.begin ?? (s['level'] as num?)?.toInt() ?? -1;
    g = Morris.replay(widget.moves ?? (widget.begin != null ? const [] : [for (final m in (s['moves'] as List?) ?? const []) '$m']));
    _answer();
  }

  @override
  void dispose() {
    slide.dispose();
    super.dispose();
  }

  bool get over => g.winner != 0 || g.draw;

  void _do(String m) {
    setState(() {
      g.play(m);
      held = null;
    });
    if (widget.moves == null) saveGame('morris', over ? {} : {'moves': g.moves, 'level': level});
    slide.forward(from: 0);
    Sound.play(m.startsWith('x') ? 'take' : 'stone', vary: .08);
    if (g.takes) Sound.play('colour', volume: .7);
    if (over) Sound.play('finish', volume: .8);
    _answer();
  }

  /// The app plays the dark stones.
  Future<void> _answer() async {
    if (!alone || g.turn > 0 || over || thinking) return;
    thinking = true;
    final at = g.moves.length, now = g;
    final m = await think(Morris.choose, ([...g.moves], level, math.Random().nextInt(1 << 30)));
    await Future<void>.delayed(const Duration(milliseconds: 380));
    thinking = false;
    if (!mounted || g != now || g.moves.length != at) return;
    _do(m);
  }

  void _tap(int p) {
    if (over || thinking || alone && g.turn < 0) return;
    if (g.takes) {
      if (g.takeable(-g.turn).contains(p)) _do('x$p');
      return;
    }
    if (g.hand(g.turn) > 0) {
      if (g.b[p] == 0) _do('$p');
      return;
    }
    if (g.b[p] == g.turn) return setState(() => held = held == p ? null : p);
    if (held != null && g.legal().contains('$held-$p')) _do('$held-$p');
  }

  void _undo() {
    if (g.moves.isEmpty || thinking) return;
    var l = [...g.moves]..removeLast();
    // Against the app: back to where one was at move oneself.
    while (alone && l.isNotEmpty && Morris.replay(l).turn < 0) {
      l = l..removeLast();
    }
    setState(() {
      g = Morris.replay(l);
      held = null;
      slide.value = 1;
    });
    saveGame('morris', {'moves': g.moves, 'level': level});
  }

  void _new() => setState(() {
        g = Morris();
        held = null;
        slide.value = 1;
        saveGame('morris', {});
      });

  String get _status {
    final me = g.turn > 0;
    if (g.winner != 0) return alone ? tr(g.winner > 0 ? 'You have won!' : 'The app has won.') : tr(g.winner > 0 ? 'Light has won!' : 'Dark has won!');
    if (g.draw) return tr('A draw: nobody can win any more.');
    if (alone && !me) return tr('The app is thinking');
    if (g.takes) return tr(alone ? 'A mill! Take a dark stone away.' : me ? 'A mill! Light takes a stone away.' : 'A mill! Dark takes a stone away.');
    if (g.hand(g.turn) > 0) return tr(alone ? 'Put a stone on a free point' : me ? 'Light puts a stone down' : 'Dark puts a stone down');
    if (g.flies(g.turn)) return tr(alone ? 'You have three stones: jump where you like' : me ? 'Light may jump where it likes' : 'Dark may jump where it likes');
    return tr(alone ? 'Move one of your stones' : me ? 'Light moves a stone' : 'Dark moves a stone');
  }

  @override
  Widget build(BuildContext context) => table(context,
      title: "Nine Men's Morris",
      status: _status,
      important: g.takes || over,
      buttons: [
        SquareButton(Icons.undo_rounded, tr('Undo'), _undo),
        SquareButton(Icons.refresh_rounded, tr('New game'), () async {
          if (g.moves.isEmpty || over || await askNew(context)) _new();
          if (mounted) hideMenu();
        }),
      ],
      body: (z) {
        final wide = z.width > z.height * 1.25, row = (z.shortestSide * .085).clamp(26.0, 50.0);
        final s = math.min(wide ? z.width - row * 3 : z.width, wide ? z.height : z.height - row * 2 - 16);
        final board = SizedBox.square(
            dimension: s,
            child: GestureDetector(
                onTapUp: (d) {
                  var best = -1;
                  var far = s * .075;
                  for (var i = 0; i < 24; i++) {
                    final q = (MorrisBoard.spot(i, s) - d.localPosition).distance;
                    if (q < far) (best, far) = (i, q);
                  }
                  if (best >= 0) _tap(best);
                },
                child: Semantics(label: _status, child: AnimatedBuilder(animation: slide, builder: (_, __) => CustomPaint(painter: MorrisBoard(g, held, Curves.easeOutCubic.transform(slide.value), hints: !over && !(alone && g.turn < 0)))))));
        Widget hand(int side) => SizedBox(
            width: wide ? row : s,
            height: wide ? s : row,
            child: CustomPaint(painter: _Hand(g.hand(side), side, wide)));
        return Stack(alignment: Alignment.center, children: [
          Flex(direction: wide ? Axis.horizontal : Axis.vertical, mainAxisSize: MainAxisSize.min, children: [hand(-1), const SizedBox.square(dimension: 8), board, const SizedBox.square(dimension: 8), hand(1)]),
          if (over) GameOver(_status, _new),
        ]);
      });
}

void paintStone(Canvas c, Offset p, double r, bool light) {
  // The shadow is a gradient, not a blur: a blur for each stone asks too much
  // of the graphics of small phones.
  final sh = p + Offset(r * .1, r * .2);
  c.drawCircle(sh, r * 1.25, Paint()..shader = ui.Gradient.radial(sh, r * 1.25, const [Color(0x66000000), Color(0x66000000), Color(0x00000000)], const [0, .7, 1]));
  c.drawCircle(p, r, Paint()..shader = ui.Gradient.radial(p - Offset(r * .35, r * .4), r * 1.7, light ? const [Color(0xFFFFFBEF), Color(0xFFE6D8B6), Color(0xFFB9A578)] : const [Color(0xFF5F6B75), Color(0xFF2A333B), Color(0xFF12181D)], const [0, .55, 1]));
  for (final k in const [.72, .4]) {
    c.drawCircle(p, r * k, Paint()..style = PaintingStyle.stroke..strokeWidth = r * .07..color = light ? const Color(0x66866F3F) : const Color(0x55B8C6D1));
  }
}

class _Hand extends CustomPainter {
  final int n, side;
  final bool wide;
  const _Hand(this.n, this.side, this.wide);
  @override
  void paint(Canvas c, Size z) {
    final long = wide ? z.height : z.width, step = math.min(long / 9, z.shortestSide * 1.05), r = math.min(step, z.shortestSide) * .42;
    for (var i = 0; i < n; i++) {
      final x = long / 2 + (i - (n - 1) / 2) * step;
      paintStone(c, wide ? Offset(z.width / 2, x) : Offset(x, z.height / 2), r, side > 0);
    }
  }

  @override
  bool shouldRepaint(_Hand o) => o.n != n || o.wide != wide;
}

class MorrisBoard extends CustomPainter {
  final Morris g;
  final int? held;
  final double t;
  final bool hints;
  const MorrisBoard(this.g, this.held, this.t, {this.hints = true});

  static Offset spot(int i, double s) {
    final (x, y) = Morris.spots[i];
    return Offset(s * (.1 + x * .8 / 6), s * (.1 + y * .8 / 6));
  }

  @override
  void paint(Canvas c, Size z) {
    final s = z.width, all = RRect.fromRectAndRadius(Offset.zero & z, Radius.circular(s * .05));
    c.drawRRect(all, Paint()..shader = ui.Gradient.linear(Offset.zero, Offset(s, s), const [Color(0xFFD9A866), Color(0xFFC08A48), Color(0xFFCF9C5B)], const [0, .55, 1]));
    c.save();
    c.clipRRect(all);
    // The grain of the wood.
    final r = math.Random(7);
    for (var i = 0; i < 26; i++) {
      final y = s * (i + r.nextDouble()) / 26, a = s * .012 * (r.nextDouble() + .4);
      c.drawPath(Path()..moveTo(0, y)..cubicTo(s * .3, y - a * 2, s * .6, y + a * 3, s, y - a),
          Paint()..style = PaintingStyle.stroke..strokeWidth = s * (.002 + r.nextDouble() * .004)..color = const Color(0xFF7A4B1C).withValues(alpha: .1 + r.nextDouble() * .12));
    }
    c.restore();
    c.drawRRect(all.deflate(s * .012), Paint()..style = PaintingStyle.stroke..strokeWidth = s * .008..color = const Color(0x66532F0E));
    // Lines cut into the wood: dark, with a light edge below.
    for (final (off, col) in [(Offset(0, s * .004), const Color(0x80FFE9C2)), (Offset.zero, const Color(0xFF55310F))]) {
      final p = Paint()..strokeWidth = s * .0095..strokeCap = StrokeCap.round..color = col;
      for (final m in Morris.mills) {
        c.drawLine(spot(m.first, s) + off, spot(m.last, s) + off, p);
      }
      for (var i = 0; i < 24; i++) {
        c.drawCircle(spot(i, s) + off, s * .015, Paint()..color = col);
      }
    }
    final last = g.moves.lastOrNull, R = s * .047;
    var from = -1, to = -1;
    if (last != null && !last.startsWith('x')) {
      final p = last.split('-');
      to = int.parse(p.last);
      if (p.length > 1) from = int.parse(p.first);
    }
    // A closed mill shines.
    for (final m in Morris.mills) {
      if (g.b[m[0]] != 0 && g.b[m[0]] == g.b[m[1]] && g.b[m[1]] == g.b[m[2]] && m.contains(to)) {
        c.drawLine(spot(m.first, s), spot(m.last, s), Paint()..strokeWidth = s * .03..strokeCap = StrokeCap.round..color = const Color(0xFFF2C14E).withValues(alpha: .75 * t));
      }
    }
    final take = g.takes && hints ? g.takeable(-g.turn) : const <int>[];
    for (var i = 0; i < 24; i++) {
      if (g.b[i] == 0) continue;
      var q = spot(i, s);
      var k = 1.0;
      if (i == to && t < 1) from >= 0 ? q = Offset.lerp(spot(from, s), q, t)! : k = 1.5 - .5 * t;
      if (i == held) c.drawCircle(q, R * 1.35, Paint()..color = const Color(0xFFF2C14E));
      paintStone(c, q, R * k, g.b[i] > 0);
      if (take.contains(i)) c.drawCircle(q, R * 1.22, Paint()..style = PaintingStyle.stroke..strokeWidth = s * .011..color = const Color(0xFFE0483E));
    }
    if (last != null && last.startsWith('x') && t < 1) {
      paintStone(c, spot(int.parse(last.substring(1)), s), R * (1 - t), g.turn > 0);
    }
    if (held != null) {
      for (final m in g.legal()) {
        final p = m.split('-');
        if (p.length == 2 && p[0] == '$held') c.drawCircle(spot(int.parse(p[1]), s), s * .021, Paint()..color = const Color(0xFFF2C14E));
      }
    }
  }

  @override
  bool shouldRepaint(MorrisBoard o) => true;
}
