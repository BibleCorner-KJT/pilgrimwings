// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../app.dart';
import '../chess.dart';
import '../chess_ai.dart';
import '../i18n.dart';
import '../play.dart';
import '../quiet.dart';
import '../sound.dart';
import '../widgets.dart';
import '../wordgrid.dart';
import 'morris.dart';
import 'solitaire.dart';
import 'sudoku.dart';
import 'table.dart';
import 'tower.dart';
import 'traveller.dart';
import 'voyage.dart';
import 'words.dart';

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
          _card('Chess', 'For two people on one phone, or against the app', a == null ? null : _Strip(a, 2), const ChessStart()),
          _card("Nine Men's Morris", 'Three stones in a line: an old game from Roman times', null, const MorrisStart(), picture: const Image(image: AssetImage('assets/play/morris.webp'), fit: BoxFit.cover, excludeFromSemantics: true)),
          _card('Solitaire', 'The classic card game for one', _CardsArt(), const SolitaireStart()),
          _card('Sudoku', 'Easy, medium or hard, with notes and hints', _SudokuArt(pal), const SudokuStart()),
          _card('Word search', 'Countries, cities and places of the Bible, hidden among the letters', _WordsArt(pal), const WordsStart()),
        ], action: const SoundButton());
      });
}

class _CardsArt extends CustomPainter {
  @override
  void paint(Canvas c, Size z) {
    c.drawRect(Offset.zero & z, Paint()..color = const Color(0xFF1D5B4A));
    final w = z.height * .62;
    for (final (i, k) in const [-1, 0, 25, 37, 9, 49].indexed) {
      c.save();
      c.translate(z.width / 2 + (i - 2.5) * w * .72, z.height * .62 + (i - 2.5) * (i - 2.5) * 4);
      c.rotate((i - 2.5) * .09);
      final r = Rect.fromCenter(center: Offset.zero, width: w, height: w * 1.42);
      k < 0 ? CardsPainter.back(c, r) : CardsPainter.face(c, k, r);
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_CardsArt o) => false;
}

class _SudokuArt extends CustomPainter {
  final Pal look;
  const _SudokuArt(this.look);
  @override
  void paint(Canvas c, Size z) {
    final g = [for (final x in '530070000600195000098000060800060003400803001700020006060000280000419005000080079'.split('')) int.parse(x)];
    c.save();
    c.translate(0, -z.width * .1);
    SudokuBoard(g, g, List.filled(81, 0), 22, const {}, look).paint(c, Size.square(z.width));
    c.restore();
  }

  @override
  bool shouldRepaint(_SudokuArt o) => o.look != look;
}

class _WordsArt extends CustomPainter {
  final Pal look;
  const _WordsArt(this.look);
  @override
  void paint(Canvas c, Size z) {
    const l = 'BEIRUTAKOTHENSLMAROMESPRALTPARISINECAIROQLUNTYREUSVODEPGRIAH';
    final g = WordGrid(12, [for (var i = 0; i < 144; i++) l[i * 7 % l.length]], const []);
    final cells = [...g.cells];
    for (final (w, at, step) in const [('BEIRUT', 14, 1), ('ATHENS', 31, 1), ('ROME', 20, 13), ('CAIRO', 24, 1)]) {
      for (var i = 0; i < w.length; i++) {
        if (at + i * step < 144) cells[at + i * step] = w[i];
      }
    }
    WordBoard(WordGrid(12, cells, const [('BEIRUT', 14, 19), ('ATHENS', 31, 36)]), const {0}, const [], null, look).paint(c, Size.square(z.width));
  }

  @override
  bool shouldRepaint(_WordsArt o) => o.look != look;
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

/// The page before the game.
class ChessStart extends StatelessWidget {
  const ChessStart({super.key});
  @override
  Widget build(BuildContext context) => GameStart('Chess', 'For two people on one phone, or against the app.',
          waiting: () => (savedGame('chess')['moves'] as List?)?.isNotEmpty ?? false ? const ChessScreen() : null,
          ways: [
            ('Two people', [('On one phone', Icons.people_rounded, () => const ChessScreen(begin: -1))]),
            ('Against the app, you play white', [for (var i = 0; i < 3; i++) (levelNames[i], null, () => ChessScreen(begin: i))]),
            ('Against the app, you play black', [for (var i = 0; i < 3; i++) (levelNames[i], null, () => ChessScreen(begin: i, black: true))]),
          ]);
}

class ChessScreen extends StatefulWidget {
  /// A new game: -1 for two people, 0 to 2 against the app; null goes on.
  final int? begin;
  final bool black;

  /// A game to show, for the test pictures.
  final List<String>? moves;
  const ChessScreen({super.key, this.begin, this.black = false, this.moves});
  @override
  State<ChessScreen> createState() => _ChessScreenState();
}

class _ChessScreenState extends State<ChessScreen> with SingleTickerProviderStateMixin, QuietGame, TableGame {
  late Chess g;
  late bool turn, black;

  /// How well the app plays, or -1 for two people.
  late int level;
  bool thinking = false;

  /// Whether the places a piece can go to are shown, and the move of a hint.
  late bool dots;
  (int, int)? hint;
  late final slide = AnimationController(vsync: this, duration: const Duration(milliseconds: 300), value: 1);
  int? held;

  @override
  void initState() {
    super.initState();
    final s = savedGame('chess');
    turn = s['turn'] == true;
    dots = s['dots'] != false;
    level = widget.begin ?? (s['level'] as num?)?.toInt() ?? -1;
    black = widget.begin != null ? widget.black : s['black'] == true;
    g = Chess.replay(widget.moves ?? (widget.begin != null ? const [] : [for (final m in (s['moves'] as List?) ?? const []) '$m']));
    if (widget.moves != null) held = 62;
    _answer();
  }

  @override
  void dispose() {
    slide.dispose();
    super.dispose();
  }

  void _save() {
    if (widget.moves == null) saveGame('chess', {'moves': g.end.isEmpty ? g.moves : const <String>[], 'turn': turn, 'level': level, 'black': black, 'dots': dots});
  }

  bool get mine => level < 0 || g.white != black;

  /// The board is shown from black's side.
  bool get flipped => level >= 0 ? black : turn && !g.white;

  void _play(String m) {
    final had = g.taken.length;
    setState(() {
      g.play(m);
      held = hint = null;
    });
    _save();
    // The piece is heard when it stands.
    unawaited(slide.forward(from: 0).orCancel.then((_) {
      Sound.play(g.taken.length > had ? 'take' : 'move', vary: .05);
      if (g.end == 'mate') Sound.play('finish', volume: .8);
    }, onError: (_) {}));
    _answer();
  }

  Future<void> _answer() async {
    if (mine || g.end.isNotEmpty || thinking) return;
    thinking = true;
    final now = g, at = g.moves.length, watch = Stopwatch()..start();
    final (f, t) = await think(ChessMind.choose, ChessMind.task(g, level, math.Random().nextInt(1 << 30)));
    // Never faster than a hand could move.
    await Future<void>.delayed(Duration(milliseconds: math.max(0, 550 - watch.elapsedMilliseconds)));
    thinking = false;
    if (!mounted || g != now || g.moves.length != at) return;
    _play('${Chess.name(f)}${Chess.name(t)}${g.arrives(f, t) ? 'q' : ''}');
  }

  void _undo() {
    if (g.moves.isEmpty || thinking) return;
    final l = [...g.moves]..removeLast();
    if (level >= 0 && l.isNotEmpty && l.length.isOdd != black) l.removeLast();
    setState(() {
      g = Chess.replay(l);
      held = hint = null;
      slide.value = 1;
    });
    Sound.play('move', volume: .5, pitch: .9);
    _save();
    _answer();
  }

  void _new() {
    setState(() {
      g = Chess();
      held = hint = null;
      slide.value = 1;
    });
    _save();
    _answer();
  }

  /// A good move, shown but not made.
  Future<void> _hint() async {
    if (g.end.isNotEmpty || thinking || !mine) return;
    hideMenu();
    setState(() => thinking = true);
    final now = g, at = g.moves.length;
    final m = await think(ChessMind.choose, ChessMind.task(g, 2, math.Random().nextInt(1 << 30)));
    thinking = false;
    if (!mounted) return;
    setState(() {
      if (g != now || g.moves.length != at) return;
      held = null;
      hint = m;
    });
    Sound.play('tick', volume: .5);
  }

  Future<void> _tap(int s) async {
    if (g.end.isNotEmpty || thinking || !mine) return;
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
      _play(m);
      return;
    }
    setState(() => held = held != s && g.b[s] * (g.white ? 1 : -1) > 0 ? s : null);
  }

  String get _status {
    if (g.end.isEmpty && (thinking || level >= 0 && !mine)) return tr('The app is thinking');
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

  @override
  Widget build(BuildContext context) => FutureBuilder(
      future: Art.load(),
      initialData: Art.now,
      builder: (context, s) {
        final a = s.data;
        return table(context,
            title: 'Chess',
            status: _status,
            important: g.end.isNotEmpty || g.check,
            buttons: [
              SquareButton(Icons.undo_rounded, tr('Undo'), _undo),
              SquareButton(Icons.lightbulb_outline_rounded, tr('Hint'), _hint),
              SquareButton(Icons.grain_rounded, tr('Show where a piece can go'), () {
                setState(() => dots = !dots);
                _save();
              }, on: dots),
              if (level < 0)
                SquareButton(Icons.screen_rotation_alt_rounded, tr('Turn the board after each move'), () {
                  setState(() => turn = !turn);
                  _save();
                }, on: turn),
              SquareButton(Icons.refresh_rounded, tr('New game'), () async {
                if (g.moves.isEmpty || g.end.isNotEmpty || await askNew(context)) _new();
                if (mounted) hideMenu();
              }),
            ],
            body: (z) => a == null ? const SizedBox.shrink() : _board(a, z));
      });

  /// The board is as large as the screen allows, with the taken pieces above
  /// and below it, or beside it on a wide screen.
  Widget _board(Art a, Size z) {
    final row = (z.shortestSide * .07).clamp(22.0, 40.0), low = flipped ? -1 : 1;
    // Tall pieces of the far row reach over the edge of the board. The taken
    // ones stand where they leave the board more room.
    final beside = math.min(z.width - row * 2 - 24, z.height / 1.075), stacked = math.min(z.width, (z.height - row * 2 - 12) / 1.05);
    final wide = beside > stacked, w = math.max(beside, stacked), q = w / 8;
    Widget taken(int side) {
      final l = [for (final p in g.taken) if (p * side > 0) p]..sort((x, y) => y.abs() - x.abs());
      return SizedBox(width: wide ? row : w, height: wide ? w : row, child: CustomPaint(painter: _Taken(a, l, wide)));
    }

    return Stack(alignment: Alignment.center, children: [
      Flex(direction: wide ? Axis.horizontal : Axis.vertical, mainAxisSize: MainAxisSize.min, children: [
        taken(low),
        SizedBox.square(dimension: wide ? 12 : 6 + w * .04),
        SizedBox.square(
            dimension: w,
            child: GestureDetector(
                onTapUp: (d) {
                  final x = (d.localPosition.dx / q).floor().clamp(0, 7), y = (d.localPosition.dy / q).floor().clamp(0, 7);
                  _tap(flipped ? 63 - (y * 8 + x) : y * 8 + x);
                },
                child: Semantics(
                    label: _status, child: AnimatedBuilder(animation: slide, builder: (_, __) => CustomPaint(painter: _Board(a, g, held, dots, hint, flipped, Curves.easeInOut.transform(slide.value), g.moves.length)))))),
        SizedBox.square(dimension: wide ? 12 : 6),
        taken(-low),
      ]),
      if (g.end.isNotEmpty && widget.moves == null) GameOver(_status, _new),
    ]);
  }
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
  final bool wide;
  _Taken(this.a, this.l, this.wide);
  @override
  void paint(Canvas c, Size z) {
    final s = z.shortestSide * .8, long = wide ? z.height : z.width, step = math.min(s * .72, (long - s) / 15);
    for (final (i, p) in l.indexed) {
      paintPiece(c, a, p, wide ? Offset(z.width / 2, s + i * step) : Offset(s * .5 + i * step, z.height - 2), s);
    }
  }

  @override
  bool shouldRepaint(_Taken o) => o.wide != wide || o.l.toString() != l.toString();
}

class _Board extends CustomPainter {
  final Art a;
  final Chess g;
  final int? held;
  final bool flipped;
  final double t;
  final int stamp;
  final bool dots;
  final (int, int)? hint;
  _Board(this.a, this.g, this.held, this.dots, this.hint, this.flipped, this.t, this.stamp);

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
      if (s == hint?.$1 || s == hint?.$2) {
        c.drawRect(r, Paint()..color = const Color(0x7355C2F0));
        c.drawRect(r.deflate(q * .03), Paint()..color = const Color(0xFF55C2F0)..style = PaintingStyle.stroke..strokeWidth = q * .06);
      }
      if (s == held) c.drawRect(r, Paint()..color = const Color(0xB3F2C14E));
    }
    if (g.check) {
      final r = at(g.b.indexOf(g.white ? 6 : -6)) & Size(q, q);
      c.drawRect(r, Paint()..shader = ui.Gradient.radial(r.center, q * .75, const [Color(0xFFE0483E), Color(0x00E0483E)]));
    }
    c.restore();
    // When the king castles, his rook slides at the same time.
    final king = to >= 0 && g.b[to].abs() == 6 && (to - from).abs() == 2, rook = !king ? -1 : (to + from) ~/ 2, rookFrom = !king ? -1 : to > from ? to + 1 : to - 2;
    // From the far side to the near one, so that tall pieces stand in front.
    final order = [for (var i = 0; i < 64; i++) flipped ? 63 - i : i];
    for (final s in order) {
      if (g.b[s] == 0) continue;
      var p = at(s);
      if (s == to && t < 1) p = Offset.lerp(at(from), p, t)!;
      if (s == rook && t < 1) p = Offset.lerp(at(rookFrom), p, t)!;
      paintPiece(c, a, g.b[s], p + Offset(q / 2, q * .93), q);
    }
    if (held != null && dots) {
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
