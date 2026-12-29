// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app.dart';
import '../chess.dart';
import '../i18n.dart';
import '../play.dart';
import '../sound.dart';
import '../widgets.dart';
import 'tower.dart';
import 'traveller.dart';
import 'voyage.dart';

/// Games that need no internet and can stop at any moment.
class GamesScreen extends StatelessWidget {
  const GamesScreen({super.key});

  Widget _card(String name, String note, CustomPainter? art, Widget page, {Widget? picture}) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Material(
          color: pal.raised,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
              onTap: () => go(page),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(height: 150, child: ClipRect(child: picture ?? (art == null ? null : CustomPaint(painter: art)))),
                Padding(
                    padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(tr(name), style: txt(21, w: 700)),
                      Text(tr(note), style: txt(15, c: pal.muted)),
                    ])),
              ]))));

  @override
  Widget build(BuildContext context) => FutureBuilder(
      future: Art.load(),
      initialData: Art.now,
      builder: (context, s) {
        final a = s.data;
        return Page2('Games', [
          Text(tr('They need no internet, and they are silent until you turn the sound on. Stop whenever you like; your game waits for you.'),
              style: txt(16, c: pal.muted)),
          _card('The Missing Traveller', 'A suitcase without its owner, six places in the world, and a riddle behind every clue', null, const TravellerScreen(), picture: const TravellerArt()),
          _card('In the Footsteps of Saint Paul', 'Sail the great sea from harbour to harbour, through wind and storm', a == null ? null : _Strip(a, 3), const PaulScreen()),
          _card('Control Tower', 'Lead every plane safely to its runway, from Beirut to New York', const TowerArt(), const TowerScreen()),
          _card('Chess for two', 'One phone, passed from seat to seat', a == null ? null : _Strip(a, 2), const ChessScreen()),
        ], action: const SoundButton());
      });
}

/// The picture on each card of the list.
class _Strip extends CustomPainter {
  final Art a;
  final int which;
  _Strip(this.a, this.which);

  @override
  void paint(Canvas c, Size z) {
    switch (which) {
      case 3:
        paintHarbour(c, a, 'Caesarea', Offset.zero & z);
      default:
        final s = z.height * .62;
        for (var x = 0; x * s < z.width; x++) {
          for (var y = -1; y < 2; y++) {
            c.drawRect(Rect.fromLTWH(x * s, z.height - (y + 1) * s, s, s), Paint()..color = _square(x + y));
          }
        }
        for (final (i, p) in const [6, -5, 2, -6, 3, -2, 4].indexed) {
          paintPiece(c, a, p, Offset((i + .5) * s, z.height - s * .08), s);
        }
    }
  }

  @override
  bool shouldRepaint(_Strip o) => o.which != which;
}

// ---------------------------------------------------------------- Chess

Map<String, dynamic> _saved(String game) {
  final m = store.games[game];
  return m is Map ? Map<String, dynamic>.from(m) : {};
}

Color _square(int k) => k.isEven ? const Color(0xFFD9C49C) : const Color(0xFF3F6A70);

/// Draws a piece whose foot stands at [foot] on a square [s] wide.
void paintPiece(Canvas c, Art a, int p, Offset foot, double s, {double alpha = 1}) {
  // The sheet holds pawn, rook, bishop, queen, king and knight.
  final i = const [0, 0, 5, 2, 1, 3, 4][p.abs()], w = s * 1.42;
  c.drawImageRect(a.pieces, Rect.fromLTWH(i * 256.0, p > 0 ? 0 : 256, 256, 256),
      Rect.fromLTWH(foot.dx - w / 2, foot.dy - w * .945, w, w),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(0, 0, 0, alpha));
}

class ChessScreen extends StatefulWidget {
  /// A game to show, for the test pictures.
  final List<String>? moves;
  const ChessScreen({super.key, this.moves});
  @override
  State<ChessScreen> createState() => _ChessScreenState();
}

class _ChessScreenState extends State<ChessScreen> with SingleTickerProviderStateMixin {
  late Chess g = Chess.replay(widget.moves ?? [for (final m in (_saved('chess')['moves'] as List?) ?? const []) '$m']);
  late bool turn = _saved('chess')['turn'] == true;
  late final slide = AnimationController(vsync: this, duration: const Duration(milliseconds: 230), value: 1);
  int? held;

  @override
  void initState() {
    super.initState();
    if (widget.moves != null) held = 62;
  }

  @override
  void dispose() {
    slide.dispose();
    super.dispose();
  }

  void _save() {
    store.games['chess'] = {'moves': g.moves, 'turn': turn};
    unawaited(store.save());
  }

  /// The board is shown from black's side.
  bool get flipped => turn && !g.white;

  Future<void> _tap(int s) async {
    if (g.end.isNotEmpty) return;
    final f = held;
    if (f != null && g.legal().contains((f, s))) {
      var m = '${Chess.name(f)}${Chess.name(s)}';
      if (g.arrives(f, s)) {
        final side = g.white ? 1 : -1;
        final p = await showDialog<String>(
            context: context,
            builder: (c) => AlertDialog(
                backgroundColor: pal.raised,
                title: Text(tr('Your pawn becomes'), style: txt(19, w: 700)),
                content: Wrap(alignment: WrapAlignment.center, children: [
                  for (final (l, k, name) in const [('q', 5, 'Queen'), ('r', 4, 'Rook'), ('b', 3, 'Bishop'), ('n', 2, 'Knight')])
                    Semantics(
                        button: true,
                        label: tr(name),
                        child: InkWell(
                            onTap: () => Navigator.pop(c, l),
                            child: SizedBox(width: 72, height: 96, child: CustomPaint(painter: _One(Art.now!, k * side))))),
                ])));
        if (p == null || !mounted) return;
        m += p;
      }
      final had = g.taken.length;
      setState(() {
        g.play(m);
        held = null;
      });
      _save();
      // The piece is heard when it stands.
      unawaited(slide.forward(from: 0).orCancel.then((_) {
        Sound.play(g.taken.length > had ? 'take' : 'move', vary: .05);
        if (g.end == 'mate') Sound.play('finish', volume: .8);
      }, onError: (_) {}));
      return;
    }
    setState(() => held = held != s && g.b[s] * (g.white ? 1 : -1) > 0 ? s : null);
  }

  String get _status {
    final other = g.white ? tr('Black wins') : tr('White wins');
    return switch (g.end) {
      'mate' => tr('Checkmate. {0}!', [other]),
      'stale' => tr('Draw: no move is left, and the king is not in check.'),
      'repeat' => tr('Draw: the same position came three times.'),
      'fifty' => tr('Draw: fifty moves without a pawn or a capture.'),
      'bare' => tr('Draw: too few pieces are left to win.'),
      _ => '${g.white ? tr('White moves') : tr('Black moves')}${g.check ? '. ${tr('Check!')}' : ''}',
    };
  }

  Widget _taken(Art a, int side) {
    final l = [for (final p in g.taken) if (p * side > 0) p]..sort((x, y) => y.abs() - x.abs());
    return SizedBox(height: 38, width: double.infinity, child: CustomPaint(painter: _Taken(a, l)));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
      future: Art.load(),
      initialData: Art.now,
      builder: (context, s) {
        final a = s.data;
        if (a == null) return const Page2('Chess for two', []);
        final low = flipped ? -1 : 1;
        return Page2('Chess for two', [
          Text(_status, style: txt(20, w: 700, c: g.end.isNotEmpty || g.check ? pal.accent : pal.ink)),
          _taken(a, low),
          LayoutBuilder(builder: (context, b) {
            final w = math.min(b.maxWidth, 560.0), q = w / 8;
            return Center(
                child: SizedBox.square(
                    dimension: w,
                    child: GestureDetector(
                        onTapUp: (d) {
                          final x = (d.localPosition.dx / q).floor().clamp(0, 7), y = (d.localPosition.dy / q).floor().clamp(0, 7);
                          _tap(flipped ? 63 - (y * 8 + x) : y * 8 + x);
                        },
                        child: Semantics(
                            label: _status,
                            child: AnimatedBuilder(
                                animation: slide,
                                builder: (_, __) => CustomPaint(painter: _Board(a, g, held, flipped, Curves.easeInOut.transform(slide.value), g.moves.length)))))));
          }),
          const SizedBox(height: 6),
          _taken(a, -low),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
                child: BigButton('Undo', g.moves.isEmpty
                    ? null
                    : () {
                        setState(() {
                          g = Chess.replay(g.moves.sublist(0, g.moves.length - 1));
                          held = null;
                          slide.value = 1;
                        });
                        Sound.play('move', volume: .5, pitch: .9);
                        _save();
                      }, quiet: true, icon: Icons.undo_rounded)),
            const SizedBox(width: 10),
            Expanded(
                child: BigButton('New game', g.moves.isEmpty
                    ? null
                    : () async {
                        final yes = g.end.isNotEmpty ||
                            await showDialog<bool>(
                                    context: context,
                                    builder: (c) => AlertDialog(
                                            backgroundColor: pal.raised,
                                            title: Text(tr('Start a new game?'), style: txt(19, w: 700)),
                                            content: Text(tr('The game you are playing will be gone.'), style: txt(16)),
                                            actions: [
                                              TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Cancel'), style: txt(16, c: pal.accent))),
                                              TextButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('New game'), style: txt(16, w: 700, c: pal.accent))),
                                            ])) ==
                                true;
                        if (!yes || !mounted) return;
                        setState(() {
                          g = Chess();
                          held = null;
                        });
                        _save();
                      }, quiet: true)),
          ]),
          SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: turn,
              onChanged: (v) {
                setState(() => turn = v);
                _save();
              },
              title: Text(tr('Turn the board after each move'), style: txt(16, w: 700)),
              subtitle: Text(tr('So that each player sees it from their own side'), style: txt(14, c: pal.muted))),
        ], action: const SoundButton());
      });
}

class _One extends CustomPainter {
  final Art a;
  final int p;
  _One(this.a, this.p);
  @override
  void paint(Canvas c, Size z) => paintPiece(c, a, p, Offset(z.width / 2, z.height - 4), z.width * .8);
  @override
  bool shouldRepaint(_One o) => o.p != p;
}

class _Taken extends CustomPainter {
  final Art a;
  final List<int> l;
  _Taken(this.a, this.l);
  @override
  void paint(Canvas c, Size z) {
    final w = math.min(19.0, z.width / 16);
    for (final (i, p) in l.indexed) {
      paintPiece(c, a, p, Offset(10 + i * w, z.height - 3), 25);
    }
  }

  @override
  bool shouldRepaint(_Taken o) => o.l.length != l.length || o.l.toString() != l.toString();
}

class _Board extends CustomPainter {
  final Art a;
  final Chess g;
  final int? held;
  final bool flipped;
  final double t;
  final int stamp;
  _Board(this.a, this.g, this.held, this.flipped, this.t, this.stamp);

  @override
  void paint(Canvas c, Size z) {
    final q = z.width / 8;
    Offset at(int s) {
      final v = flipped ? 63 - s : s;
      return Offset(v % 8 * q, v ~/ 8 * q);
    }

    final last = g.moves.isEmpty ? null : g.moves.last;
    final from = last == null ? -1 : Chess.square(last), to = last == null ? -1 : Chess.square(last.substring(2));
    c.save();
    c.clipRRect(RRect.fromRectAndRadius(Offset.zero & z, const Radius.circular(10)));
    for (var s = 0; s < 64; s++) {
      final r = at(s) & Size(q, q);
      c.drawRect(r.inflate(.3), Paint()..color = _square(s % 8 + s ~/ 8));
      if (s == from || s == to) c.drawRect(r, Paint()..color = const Color(0x66F2C14E));
      if (s == held) c.drawRect(r, Paint()..color = const Color(0xB3F2C14E));
    }
    if (g.check) {
      final r = at(g.b.indexOf(g.white ? 6 : -6)) & Size(q, q);
      c.drawRect(r, Paint()..shader = ui.Gradient.radial(r.center, q * .75, const [Color(0xFFE0483E), Color(0x00E0483E)]));
    }
    c.restore();
    // From the far side to the near one, so that tall pieces stand in front.
    final order = [for (var i = 0; i < 64; i++) flipped ? 63 - i : i];
    for (final s in order) {
      if (g.b[s] == 0) continue;
      var p = at(s);
      if (s == to && t < 1) p = Offset.lerp(at(from), p, t)!;
      paintPiece(c, a, g.b[s], p + Offset(q / 2, q * .93), q);
    }
    if (held != null) {
      for (final (f, m) in g.legal()) {
        if (f != held) continue;
        final o = at(m) + Offset(q / 2, q / 2);
        if (g.b[m] == 0) {
          c.drawCircle(o, q * .15, Paint()..color = const Color(0xE6F2C14E));
          c.drawCircle(o, q * .15, Paint()..color = const Color(0x99000000)..style = PaintingStyle.stroke..strokeWidth = 1.2);
        } else {
          c.drawCircle(o, q * .43, Paint()..color = const Color(0xFFF2C14E)..style = PaintingStyle.stroke..strokeWidth = q * .08);
        }
      }
    }
  }

  @override
  bool shouldRepaint(_Board o) => true;
}
