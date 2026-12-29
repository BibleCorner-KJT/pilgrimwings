// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/material.dart';

import '../app.dart';
import '../i18n.dart';
import '../quiet.dart';
import '../sound.dart';
import '../widgets.dart';

/// What was kept of a game.
Map<String, dynamic> savedGame(String game) {
  final m = store.games[game];
  return m is Map ? Map<String, dynamic>.from(m) : {};
}

void saveGame(String game, Map<String, dynamic> m) {
  store.games[game] = m;
  unawaited(store.save());
}

/// Long thinking happens beside the screen, so that nothing stands still.
Future<R> think<Q, R>(R Function(Q) f, Q q) => live.paused ? Future.value(f(q)) : compute(f, q);

const levelNames = ['Easy', 'Medium', 'Hard'];

/// A game on a table: it fills the screen, always fits on it, and nothing
/// lies in the way. On a wide screen the words stand beside the board.
mixin TableGame<T extends StatefulWidget> on State<T>, QuietGame<T> {
  Widget table(BuildContext context, {required String title, required String status, required List<Widget> buttons, required Widget Function(Size) body, bool important = false, bool beside = false}) => Scaffold(
      backgroundColor: pal.sea,
      body: LayoutBuilder(builder: (context, b) {
        final pad = MediaQuery.paddingOf(context), wide = b.maxWidth > b.maxHeight * 1.35;
        return Stack(fit: StackFit.expand, children: [
          Padding(
              padding: EdgeInsets.fromLTRB((wide && beside ? 132 : 8) + pad.left, pad.top + (wide ? 8 : 66), (wide && beside ? 64 : 8) + pad.right, pad.bottom + 8),
              child: LayoutBuilder(builder: (_, z) => Center(child: body(z.biggest)))),
          quietTop(context,
              frame: kAlwaysDismissedAnimation,
              title: tr(title),
              start: () => false,
              score: () => ConstrainedBox(
                  constraints: BoxConstraints(maxWidth: wide && beside ? 100 : wide ? math.max(90, (b.maxWidth - b.maxHeight) / 2 - 90) : b.maxWidth - 110),
                  child: Semantics(liveRegion: true, child: Text(status, maxLines: wide ? 5 : 2, overflow: TextOverflow.ellipsis, style: txt(16, w: 700, h: 1.2, c: important ? pal.accent : pal.ink)))),
              buttons: [SquareButton(Icons.arrow_back_rounded, tr('Back'), () => Navigator.of(context).pop()), ...buttons, const SoundButton()]),
        ]);
      }));
}

/// The first page of a game: go on, or choose how to play.
class GameStart extends StatefulWidget {
  final String title, note;

  /// The game that waits, or null.
  final Widget? Function() waiting;

  /// Groups of ways to begin, each with a heading, buttons and what they open.
  final List<(String, List<(String, IconData?, Widget Function())>)> ways;
  final List<String> rules;
  const GameStart(this.title, this.note, {super.key, required this.waiting, required this.ways, this.rules = const []});
  @override
  State<GameStart> createState() => _GameStartState();
}

class _GameStartState extends State<GameStart> {
  Future<void> _open(Widget w) async {
    await play(w);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final old = widget.waiting();
    return Page2(widget.title, [
      Text(tr(widget.note), style: txt(16, c: pal.muted)),
      if (old != null) ...[
        const SizedBox(height: 16),
        BigButton('Go on with your game', () => _open(old), icon: Icons.play_arrow_rounded),
      ],
      for (final (name, l) in widget.ways) ...[
        Heading(name),
        Wrap(spacing: 10, runSpacing: 10, children: [
          for (final (s, icon, page) in l) BigButton(s, () => _open(page()), quiet: true, icon: icon),
        ]),
      ],
      if (widget.rules.isNotEmpty) ...[
        const Heading('How to play'),
        for (final (i, r) in widget.rules.indexed)
          Padding(
              padding: const EdgeInsets.only(bottom: 9),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                SizedBox(width: 26, child: Text('${i + 1}', style: txt(16, w: 750, c: pal.accent))),
                Expanded(child: Text(tr(r), style: txt(16, h: 1.35))),
              ])),
      ],
    ], action: const SoundButton());
  }
}

/// "Start a new game?"
Future<bool> askNew(BuildContext context) async =>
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

/// A small card that says a game is over, with a button for the next.
class GameOver extends StatelessWidget {
  final String text;
  final VoidCallback again;
  const GameOver(this.text, this.again, {super.key});
  @override
  Widget build(BuildContext context) => Center(
      child: Container(
          margin: const EdgeInsets.all(24),
          padding: const EdgeInsets.fromLTRB(24, 22, 24, 20),
          constraints: const BoxConstraints(maxWidth: 340),
          decoration: BoxDecoration(color: pal.surface.withValues(alpha: .97), borderRadius: BorderRadius.circular(26), border: Border.all(color: pal.line), boxShadow: const [BoxShadow(color: Color(0x59000000), blurRadius: 26, offset: Offset(0, 8))]),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(Icons.emoji_events_rounded, size: 46, color: pal.accent),
            const SizedBox(height: 10),
            Text(text, textAlign: TextAlign.center, style: txt(20, w: 750, h: 1.25)),
            const SizedBox(height: 18),
            SizedBox(width: double.infinity, child: BigButton('New game', again)),
          ])));
}
