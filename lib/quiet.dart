// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'i18n.dart';
import 'widgets.dart';

/// Opens a game over the whole screen, without the bar of the app.
Future<void> play(Widget game) => Navigator.of(nav.currentContext!, rootNavigator: true)
    .push(MaterialPageRoute<void>(builder: (_) => game));

/// A game in which nothing lies in the way. The buttons are away while it is
/// played; one small button in the corner brings them back for a moment.
mixin QuietGame<T extends StatefulWidget> on State<T> {
  static int _open = 0;
  bool menu = false;
  Timer? _away;

  @override
  void initState() {
    super.initState();
    if (_open++ == 0) unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky));
  }

  @override
  void dispose() {
    _away?.cancel();
    // The next level opens before this one is gone.
    if (--_open == 0) unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    super.dispose();
  }

  void _stay() {
    _away?.cancel();
    _away = Timer(const Duration(seconds: 5), () {
      if (mounted) setState(() => menu = false);
    });
  }

  void hideMenu() {
    _away?.cancel();
    menu = false;
  }

  void _toggle() => setState(() {
        menu = !menu;
        menu ? _stay() : _away?.cancel();
      });

  /// What the game shows at the top: the [score], small and never in the way
  /// of a finger, the [title] at the beginning, and the corner button.
  Widget quietTop(BuildContext context, {required Widget Function() score, required String title, required bool Function() start, required Listenable frame, required List<Widget> buttons}) {
    final top = MediaQuery.paddingOf(context).top + 10;
    Widget chip(Widget child) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: pal.surface.withValues(alpha: .7), borderRadius: BorderRadius.circular(14)),
        child: child);
    return Positioned.fill(
        child: Stack(children: [
      PositionedDirectional(
          start: 10,
          end: 70,
          top: top,
          child: IgnorePointer(
              child: ListenableBuilder(
                  listenable: frame,
                  builder: (_, __) => Row(children: [
                        chip(score()),
                        const SizedBox(width: 8),
                        if (menu || start()) Flexible(child: chip(Text(title, maxLines: 1, overflow: TextOverflow.ellipsis, style: txt(16, w: 700)))),
                      ])))),
      PositionedDirectional(
          end: 10,
          top: top,
          child: Listener(
              onPointerDown: (_) => menu ? _stay() : null,
              child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
                Semantics(
                    button: true,
                    label: menu ? tr('Hide the buttons') : tr('Show the buttons'),
                    child: Material(
                        color: pal.surface.withValues(alpha: menu ? .95 : .5),
                        shape: const CircleBorder(),
                        child: InkWell(
                            customBorder: const CircleBorder(),
                            onTap: _toggle,
                            child: SizedBox.square(dimension: 46, child: Icon(menu ? Icons.close_rounded : Icons.more_horiz_rounded, color: pal.ink))))),
                if (menu)
                  for (final b in buttons) Padding(padding: const EdgeInsets.only(top: 8), child: b),
              ]))),
    ]));
  }
}
