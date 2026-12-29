// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../i18n.dart';
import '../quiet.dart';
import '../sound.dart';
import '../sudoku.dart';
import '../widgets.dart';
import 'table.dart';

class SudokuStart extends StatelessWidget {
  const SudokuStart({super.key});
  @override
  Widget build(BuildContext context) => GameStart('Sudoku', 'Numbers from 1 to 9, and only one way to place them all.',
          waiting: () => savedGame('sudoku')['now'] is List ? const SudokuScreen() : null,
          ways: [
            ('New game', [for (var i = 0; i < 3; i++) (levelNames[i], null, () => SudokuScreen(begin: i))]),
          ],
          rules: const [
            'Every row, every column and every box of nine holds each number from 1 to 9 once.',
            'Tap a free place, then a number. Tap the same number again to take it away.',
            'With the pencil you write small notes. They go away by themselves when the number is placed beside them.',
          ]);
}

class SudokuScreen extends StatefulWidget {
  final int? begin;
  final Sudoku? still;
  const SudokuScreen({super.key, this.begin, this.still});
  @override
  State<SudokuScreen> createState() => _SudokuScreenState();
}

class _SudokuScreenState extends State<SudokuScreen> with QuietGame, TableGame {
  Sudoku? s;
  List<int> now = List.filled(81, 0);

  /// Notes as bits, 1 for the number 1, 2 for the number 2, 4 for 3.
  List<int> notes = List.filled(81, 0);
  int? at;
  int level = 0;
  bool pencil = false, helped = false;
  final List<(List<int>, List<int>)> _back = [];

  @override
  void initState() {
    super.initState();
    HardwareKeyboard.instance.addHandler(_key);
    final m = savedGame('sudoku');
    if (widget.still case final x?) {
      _set(x);
      at = 40;
    } else if (widget.begin case final l?) {
      _new(l);
    } else {
      try {
        List<int> l(String k) => [for (final x in m[k] as List) (x as num).toInt()];
        level = (m['level'] as num).toInt();
        s = Sudoku(l('given'), l('answer'));
        now = l('now');
        notes = l('notes');
      } catch (_) {
        _new(0);
      }
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_key);
    super.dispose();
  }

  void _set(Sudoku x) {
    s = x;
    now = [...x.given];
    notes = List.filled(81, 0);
    at = null;
    helped = false;
    _back.clear();
  }

  Future<void> _new(int l) async {
    level = l;
    s = null;
    final x = await think(Sudoku.make, (l, math.Random().nextInt(1 << 30)));
    if (mounted) setState(() => _set(x));
    _save();
  }

  void _save() {
    if (widget.still != null) return;
    saveGame('sudoku', won || s == null ? {} : {'level': level, 'given': s!.given, 'answer': s!.answer, 'now': now, 'notes': notes});
  }

  bool get won => s != null && now.indexed.every((e) => e.$2 == s!.answer[e.$1]);

  /// Numbers that stand twice in a row, a column or a box.
  Set<int> get twice {
    final out = <int>{};
    for (var i = 0; i < 81; i++) {
      if (now[i] == 0) continue;
      final g = [...now]..[i] = 0;
      if (!Sudoku.fits(g, i, now[i])) out.add(i);
    }
    return out;
  }

  static bool sees(int a, int b) => a != b && (a % 9 == b % 9 || a ~/ 9 == b ~/ 9 || a % 9 ~/ 3 == b % 9 ~/ 3 && a ~/ 27 == b ~/ 27);

  void _put(int n) {
    final p = at;
    if (p == null || s == null || s!.given[p] != 0 || won) return;
    _back.add(([...now], [...notes]));
    setState(() {
      if (n == 0) {
        now[p] = 0;
        notes[p] = 0;
      } else if (pencil) {
        if (now[p] == 0) notes[p] ^= 1 << (n - 1);
      } else {
        now[p] = now[p] == n ? 0 : n;
        notes[p] = 0;
        if (now[p] != 0) {
          for (var i = 0; i < 81; i++) {
            if (sees(i, p)) notes[i] &= ~(1 << (n - 1));
          }
        }
      }
    });
    Sound.play(won ? 'finish' : 'tick', volume: won ? .8 : .5);
    _save();
  }

  bool _key(KeyEvent e) {
    if (e is KeyUpEvent || !(ModalRoute.of(context)?.isCurrent ?? false)) return false;
    final n = int.tryParse(e.character ?? '');
    if (n != null) {
      _put(n);
      return true;
    }
    final d = switch (e.logicalKey) { LogicalKeyboardKey.arrowLeft => -1, LogicalKeyboardKey.arrowRight => 1, LogicalKeyboardKey.arrowUp => -9, LogicalKeyboardKey.arrowDown => 9, _ => 0 };
    if (d != 0) {
      setState(() => at = ((at ?? 40) + d + 81) % 81);
      return true;
    }
    if (e.logicalKey == LogicalKeyboardKey.backspace || e.logicalKey == LogicalKeyboardKey.delete) {
      _put(0);
      return true;
    }
    return false;
  }

  void _undo() {
    if (_back.isEmpty) return;
    setState(() {
      final (a, b) = _back.removeLast();
      now = a;
      notes = b;
    });
    _save();
  }

  /// Fills the chosen place, or the first free one, with the right number.
  void _hint() {
    if (s == null || won) return;
    final wrong = [for (var i = 0; i < 81; i++) if (now[i] != s!.answer[i]) i];
    final p = at != null && wrong.contains(at) ? at! : wrong[math.Random().nextInt(wrong.length)];
    setState(() {
      at = p;
      now[p] = 0;
      pencil = false;
      helped = true;
    });
    _put(s!.answer[p]);
  }

  Widget _pad(double w, double h, int across) {
    final down = (11 / across).ceil(), q = math.min(w / across, h / down);
    Widget cell(Widget child, VoidCallback? tap, String label, {bool on = false}) => SizedBox(
        width: q,
        height: q,
        child: Padding(
            padding: EdgeInsets.all(q * .05),
            child: Semantics(
                button: true,
                label: label,
                excludeSemantics: true,
                child: Material(
                    color: on ? pal.accent : pal.raised,
                    borderRadius: BorderRadius.circular(q * .22),
                    child: InkWell(borderRadius: BorderRadius.circular(q * .22), onTap: tap, child: Center(child: child))))));
    final left = [for (var n = 1; n < 10; n++) 9 - now.where((x) => x == n).length];
    return Wrap(alignment: WrapAlignment.center, runAlignment: WrapAlignment.center, children: [
      for (var n = 1; n < 10; n++)
        cell(
            Column(mainAxisSize: MainAxisSize.min, children: [
              Text('$n', style: figure(q * .46, c: left[n - 1] <= 0 ? pal.line : pal.ink)),
              if (q > 44 && left[n - 1] > 0) Text('${left[n - 1]}', style: txt(q * .17, c: pal.muted, h: 1)),
            ]),
            () => _put(n),
            '$n'),
      cell(Icon(Icons.edit_rounded, size: q * .42, color: pencil ? pal.onAccent : pal.ink), () => setState(() => pencil = !pencil), tr('Pencil for notes'), on: pencil),
      cell(Icon(Icons.backspace_outlined, size: q * .4, color: pal.ink), () => _put(0), tr('Take away')),
    ]);
  }

  @override
  Widget build(BuildContext context) => table(context,
      title: 'Sudoku',
      beside: true,
      status: s == null ? tr('Making a new one') : won ? tr('Solved!') : [tr(levelNames[level]), tr('{0} left', [now.where((x) => x == 0).length])].join(', '),
      important: won,
      buttons: [
        SquareButton(Icons.undo_rounded, tr('Undo'), _undo),
        SquareButton(Icons.lightbulb_outline_rounded, tr('Hint'), _hint),
        SquareButton(Icons.refresh_rounded, tr('New game'), () async {
          if (won || await askNew(context)) await _new(level);
          if (mounted) hideMenu();
        }),
      ],
      body: (z) {
        final wide = z.width > z.height * 1.2;
        // The board, and the numbers beside it or below it.
        final side = wide ? math.min(z.height, z.width * .62) : math.min(z.width, math.max(z.height * .5, z.height - math.min(z.width / 6, 78) * 2 - 14));
        final room = wide ? z.width - side - 16 : z.height - side - 14;
        final board = SizedBox.square(
            dimension: side,
            child: GestureDetector(
                onTapUp: (d) {
                  final x = (d.localPosition.dx / side * 9).floor().clamp(0, 8), y = (d.localPosition.dy / side * 9).floor().clamp(0, 8);
                  setState(() => at = at == y * 9 + x ? null : y * 9 + x);
                },
                child: s == null ? const Center(child: CircularProgressIndicator()) : CustomPaint(painter: SudokuBoard(s!.given, now, notes, at, twice, pal))));
        final pad = wide ? SizedBox(width: math.min(room, 330), height: math.min(side, 440), child: _pad(math.min(room, 330), math.min(side, 440), 3)) : SizedBox(width: side, height: room, child: _pad(math.min(side, 560), room, room / side > .62 ? 4 : 6));
        return Stack(alignment: Alignment.center, children: [
          Flex(direction: wide ? Axis.horizontal : Axis.vertical, mainAxisSize: MainAxisSize.min, children: [board, SizedBox.square(dimension: wide ? 16 : 14), pad]),
          if (won) GameOver(helped ? tr('Solved, with a little help!') : tr('Solved!'), () => _new(level)),
        ]);
      });
}

class SudokuBoard extends CustomPainter {
  final List<int> given, now, notes;
  final int? at;
  final Set<int> twice;
  final Pal look;
  const SudokuBoard(this.given, this.now, this.notes, this.at, this.twice, this.look);

  @override
  void paint(Canvas c, Size z) {
    final q = z.width / 9, all = RRect.fromRectAndRadius(Offset.zero & z, Radius.circular(q * .28));
    c.drawRRect(all, Paint()..color = look.surface);
    c.save();
    c.clipRRect(all);
    final same = at == null ? 0 : now[at!];
    for (var i = 0; i < 81; i++) {
      final r = Offset(i % 9 * q, i ~/ 9 * q) & Size(q, q);
      final col = i == at
          ? look.accent.withValues(alpha: .42)
          : same != 0 && now[i] == same
              ? look.accent.withValues(alpha: .24)
              : at != null && _SudokuScreenState.sees(i, at!)
                  ? look.raised
                  : null;
      if (col != null) c.drawRect(r, Paint()..color = col);
    }
    for (var k = 1; k < 9; k++) {
      final p = Paint()..color = k % 3 == 0 ? look.ink : look.line..strokeWidth = k % 3 == 0 ? math.max(2, q * .045) : 1;
      c.drawLine(Offset(k * q, 0), Offset(k * q, z.height), p);
      c.drawLine(Offset(0, k * q), Offset(z.width, k * q), p);
    }
    c.restore();
    c.drawRRect(all, Paint()..style = PaintingStyle.stroke..strokeWidth = math.max(2, q * .05)..color = look.ink);
    void word(String s, TextStyle t, Offset mid) {
      final p = TextPainter(text: TextSpan(text: s, style: t), textDirection: TextDirection.ltr)..layout();
      p.paint(c, mid - Offset(p.width / 2, p.height / 2));
      p.dispose();
    }

    for (var i = 0; i < 81; i++) {
      final m = Offset((i % 9 + .5) * q, (i ~/ 9 + .5) * q);
      if (now[i] != 0) {
        final bad = twice.contains(i);
        word('${now[i]}', figure(q * .56, c: bad ? const Color(0xFFE0483E) : given[i] != 0 ? look.ink : look.accent, bold: given[i] != 0), m);
        // Not only red: a line below as well.
        if (bad) c.drawLine(m + Offset(-q * .22, q * .33), m + Offset(q * .22, q * .33), Paint()..strokeWidth = 2.4..color = const Color(0xFFE0483E));
      } else {
        for (var n = 0; n < 9; n++) {
          if (notes[i] >> n & 1 == 1) word('${n + 1}', txt(q * .22, w: 650, c: look.muted, h: 1), m + Offset((n % 3 - 1) * q * .29, (n ~/ 3 - 1) * q * .29));
        }
      }
    }
  }

  @override
  bool shouldRepaint(SudokuBoard o) => true;
}
