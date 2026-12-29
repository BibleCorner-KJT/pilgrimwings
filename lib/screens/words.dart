// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app.dart';
import '../i18n.dart';
import '../metro.dart';
import '../pilgrim.dart';
import '../quiet.dart';
import '../sound.dart';
import '../widgets.dart';
import '../wordgrid.dart';
import '../world.dart';
import 'table.dart';

const wordThemes = ['Countries', 'Cities', 'Places of the Bible'];

/// The words of a theme in the language of the app.
Future<List<String>> wordsOf(int theme) async => switch (theme) {
      0 => [for (final c in {for (final a in offline.airports) if (a.size > 1) a.country}) world.country(c)],
      1 => [for (final e in await Metros.list()) tr(e.name)],
      _ => [for (final h in pilgrim.places) if (h.kind == 'bible') h.title],
    };

class WordsStart extends StatelessWidget {
  const WordsStart({super.key});
  @override
  Widget build(BuildContext context) => GameStart('Word search', 'Countries, cities and places of the Bible, hidden among the letters.',
          waiting: () => savedGame('words')['cells'] is List ? const WordsScreen() : null,
          ways: [
            for (var t = 0; t < 3; t++) (wordThemes[t], [for (var i = 0; i < 3; i++) (levelNames[i], null, () => WordsScreen(theme: t, level: i))]),
          ],
          rules: const [
            'Draw with your finger from the first letter of a word to the last.',
            'Easy words run across and down. The harder ones run slantwise and backwards too.',
          ]);
}

class WordsScreen extends StatefulWidget {
  final int? theme;
  final int level;

  /// For the test pictures.
  final WordGrid? still;
  const WordsScreen({super.key, this.theme, this.level = 0, this.still});
  @override
  State<WordsScreen> createState() => _WordsScreenState();
}

class _WordsScreenState extends State<WordsScreen> with QuietGame, TableGame {
  WordGrid? g;
  Set<int> done = {};
  late int theme = widget.theme ?? 0, level = widget.level;
  int? from, to, shown;

  @override
  void initState() {
    super.initState();
    final m = savedGame('words');
    if (widget.still case final x?) {
      g = x;
      done = {0, 2, 3};
    } else if (widget.theme != null) {
      _new();
    } else {
      try {
        theme = (m['theme'] as num).toInt();
        level = (m['level'] as num).toInt();
        g = WordGrid((m['n'] as num).toInt(), [for (final x in m['cells'] as List) '$x'], [for (final w in m['words'] as List) ('${w[0]}', (w[1] as num).toInt(), (w[2] as num).toInt())]);
        done = {for (final x in m['done'] as List) (x as num).toInt()};
      } catch (_) {
        _new();
      }
    }
  }

  Future<void> _new() async {
    final l = await wordsOf(theme);
    if (!mounted) return;
    setState(() {
      g = WordGrid.make(l, level, math.Random().nextInt(1 << 30));
      done = {};
      from = to = shown = null;
    });
    _save();
  }

  bool get won => g != null && done.length == g!.words.length;

  void _save() {
    if (widget.still != null) return;
    final x = g;
    saveGame('words', x == null || won ? {} : {'theme': theme, 'level': level, 'n': x.n, 'cells': x.cells, 'words': [for (final w in x.words) [w.$1, w.$2, w.$3]], 'done': done.toList()});
  }

  void _end() {
    final x = g;
    if (x == null || from == null || to == null) return;
    final l = x.line(from!, to!), k = x.found(l.first, l.last);
    setState(() {
      from = to = null;
      if (k >= 0 && done.add(k)) shown = null;
    });
    if (k >= 0) {
      Sound.play(won ? 'finish' : 'colour', volume: .8);
      _save();
    }
  }

  void _hint() {
    final x = g;
    if (x == null || won) return;
    final l = [for (var i = 0; i < x.words.length; i++) if (!done.contains(i)) i];
    setState(() => shown = x.words[l[math.Random().nextInt(l.length)]].$2);
  }

  @override
  Widget build(BuildContext context) => table(context,
      title: 'Word search',
      beside: true,
      status: g == null ? tr('Making a new one') : '${tr(wordThemes[theme])}, ${done.length} / ${g!.words.length}',
      buttons: [
        SquareButton(Icons.lightbulb_outline_rounded, tr('Hint'), _hint),
        SquareButton(Icons.refresh_rounded, tr('New game'), () async {
          if (won || await askNew(context)) await _new();
          if (mounted) hideMenu();
        }),
      ],
      body: (z) {
        final x = g;
        if (x == null) return const CircularProgressIndicator();
        final wide = z.width > z.height * 1.2;
        final side = wide ? math.min(z.height, z.width * .64) : math.min(z.width, z.height * .72);
        int spot(Offset p) => (p.dy / side * x.n).floor().clamp(0, x.n - 1) * x.n + (p.dx / side * x.n).floor().clamp(0, x.n - 1);
        final board = SizedBox.square(
            dimension: side,
            child: GestureDetector(
                onPanDown: (d) => setState(() => from = to = spot(d.localPosition)),
                onPanUpdate: (d) => setState(() => to = spot(d.localPosition)),
                onPanEnd: (_) => _end(),
                onPanCancel: () => setState(() => from = to = null),
                child: CustomPaint(painter: WordBoard(x, done, from == null || to == null ? const [] : x.line(from!, to!), shown, pal))));
        final list = Wrap(alignment: WrapAlignment.center, spacing: 8, runSpacing: 8, children: [
          for (final (i, w) in x.words.indexed)
            AnimatedContainer(
                duration: const Duration(milliseconds: 250),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(color: done.contains(i) ? WordBoard.colours[i % WordBoard.colours.length].withValues(alpha: .35) : pal.raised, borderRadius: BorderRadius.circular(14)),
                child: Text(w.$1, style: txt(16, w: 650, c: done.contains(i) ? pal.muted : pal.ink).copyWith(decoration: done.contains(i) ? TextDecoration.lineThrough : null))),
        ]);
        return Stack(alignment: Alignment.center, children: [
          Flex(direction: wide ? Axis.horizontal : Axis.vertical, mainAxisSize: MainAxisSize.min, children: [
            board,
            const SizedBox.square(dimension: 14),
            wide ? SizedBox(width: math.min(300, z.width - side - 16), child: SingleChildScrollView(child: list)) : Flexible(child: SizedBox(width: math.max(side, math.min(z.width, 560)), child: SingleChildScrollView(child: list))),
          ]),
          if (won) GameOver(tr('You found them all!'), _new),
        ]);
      });
}

class WordBoard extends CustomPainter {
  final WordGrid g;
  final Set<int> done;
  final List<int> line;
  final int? shown;
  final Pal look;
  const WordBoard(this.g, this.done, this.line, this.shown, this.look);

  static const colours = [Color(0xFF3FA7D6), Color(0xFFF2A93B), Color(0xFF59B36A), Color(0xFF8C7BD9), Color(0xFFE0623E), Color(0xFF2FB5A5), Color(0xFFC9A227), Color(0xFF5C7FE0)];

  @override
  void paint(Canvas c, Size z) {
    final q = z.width / g.n;
    c.drawRRect(RRect.fromRectAndRadius(Offset.zero & z, Radius.circular(q * .4)), Paint()..color = look.surface);
    Offset at(int i) => Offset((i % g.n + .5) * q, (i ~/ g.n + .5) * q);
    void pill(int a, int b, Color col) => c.drawLine(at(a), at(b) + (a == b ? const Offset(.01, 0) : Offset.zero), Paint()..strokeCap = StrokeCap.round..strokeWidth = q * .8..color = col);
    for (final i in done) {
      pill(g.words[i].$2, g.words[i].$3, colours[i % colours.length].withValues(alpha: .42));
    }
    if (line.isNotEmpty) pill(line.first, line.last, look.accent.withValues(alpha: .5));
    if (shown case final s?) c.drawCircle(at(s), q * .42, Paint()..style = PaintingStyle.stroke..strokeWidth = q * .08..color = look.accent);
    for (final (i, s) in g.cells.indexed) {
      final t = TextPainter(text: TextSpan(text: s, style: txt(q * .52, w: 700, h: 1.1, c: look.ink)), textDirection: TextDirection.ltr)..layout();
      t.paint(c, at(i) - Offset(t.width / 2, t.height / 2));
      t.dispose();
    }
  }

  @override
  bool shouldRepaint(WordBoard o) => true;
}
