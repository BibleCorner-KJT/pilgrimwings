// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../app.dart';
import '../i18n.dart';
import '../quiet.dart';
import '../sound.dart';
import '../traveller.dart';
import '../widgets.dart';

const _night = Color(0xFF0E1730), _card = Color(0xFF1B294F), _cream = Color(0xFFF4E8CC), _dim = Color(0xFFB9BDCB), _gold = Color(0xFFE2BD5C);
String _art(String n) => 'assets/play/traveller/$n.webp';

Map<String, dynamic> _saved() => store.games['traveller'] is Map ? Map<String, dynamic>.from(store.games['traveller'] as Map) : {};
void _save(Map<String, dynamic> d) {
  store.games['traveller'] = d;
  unawaited(store.save());
}

/// Where the things lie in each painted place.
Map<String, dynamic>? _spots;
Future<Map<String, dynamic>> _loadSpots() async => _spots ??= jsonDecode(await rootBundle.loadString('assets/play/traveller/spots.json')) as Map<String, dynamic>;

/// One of the small things, cut from their common sheet.
class Thing extends StatelessWidget {
  final String name;
  final double size;
  const Thing(this.name, {super.key, this.size = 56});
  @override
  Widget build(BuildContext context) {
    final i = ((_spots?['things'] ?? const []) as List).indexOf(name);
    if (i < 0) return SizedBox.square(dimension: size);
    return ClipRect(
        child: Align(
            alignment: Alignment(-1 + 2 * (i % 6) / 5, -1 + 2 * (i ~/ 6) / 3),
            widthFactor: 1 / 6,
            heightFactor: 1 / 4,
            child: Image.asset(_art('things'), width: size * 6, height: size * 4, fit: BoxFit.fill, excludeFromSemantics: true)));
  }
}

/// The first page of the game: the chapters, as far as one has come.
class TravellerScreen extends StatefulWidget {
  const TravellerScreen({super.key});
  @override
  State<TravellerScreen> createState() => _TravellerScreenState();
}

class _TravellerScreenState extends State<TravellerScreen> {
  Future<void> _open(int c, int r) async {
    await _loadSpots();
    await play(TravellerGame(c, r));
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final d = _saved(), far = (d['far'] as int?) ?? 0, c = (d['c'] as int?) ?? 0, r = (d['r'] as int?) ?? -1;
    final begun = d.isNotEmpty && d['end'] != true;
    return Page2('The Missing Traveller', [
      Text(tr('A suitcase arrives, and its owner does not. Follow him over half the world, from clue to clue. A quiet story in six chapters, for about an hour.'), style: txt(17)),
      const SizedBox(height: 16),
      BigButton(begun ? 'Go on with the story' : 'Begin the story', () => begun ? _open(c, r) : _open(0, -1), icon: Icons.luggage_rounded),
      const Heading('Chapters'),
      for (final (i, x) in story.indexed)
        Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Material(
                color: pal.raised,
                borderRadius: BorderRadius.circular(18),
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                    onTap: i > far ? null : () => _open(i, -1),
                    child: Row(children: [
                      SizedBox.square(
                          dimension: 92,
                          child: i > far
                              ? Icon(Icons.lock_outline_rounded, color: pal.muted, size: 30)
                              : Image.asset(_art(x.scene), fit: BoxFit.cover, cacheWidth: 280)),
                      const SizedBox(width: 14),
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(tr('Chapter {0}', [i + 1]), style: txt(14, c: pal.muted)),
                        Text(i > far ? tr('Not yet open') : tr(x.title), style: txt(18, w: 700, c: i > far ? pal.muted : pal.ink)),
                        if (i <= far) Text(x.place, style: txt(15, c: pal.muted)),
                      ])),
                      const SizedBox(width: 10),
                    ])))),
      Text(tr('The people are invented, the places are real. At the end the app tells you which is which.'), style: txt(14, c: pal.muted)),
    ]);
  }
}

class TravellerGame extends StatefulWidget {
  final int chapter, riddle;

  /// Everything solved at once, for the pictures of the tests.
  final bool solved;
  const TravellerGame(this.chapter, this.riddle, {super.key, this.solved = false});
  @override
  State<TravellerGame> createState() => _TravellerGameState();
}

class _TravellerGameState extends State<TravellerGame> with QuietGame {
  late int c = widget.chapter, r = widget.riddle;
  bool solved = false, end = false;

  /// How much help was asked for in this riddle.
  int hints = 0;

  /// What was said last: a clue, an answer, or that something is wrong.
  String said = '';
  String? shown;

  // The state of the riddle in hand.
  Set<int> done = {};
  Set<String> found = {};
  Pieces? pieces;
  int? held;
  List<int> turns = const [], order = const [];
  Offset? pin;
  bool wrong = false, placed = false;
  final frame = ValueNotifier(0);
  final zoom = TransformationController();

  Chapter get ch => story[c];
  Riddle? get now => r < 0 || r >= ch.riddles.length ? null : ch.riddles[r];

  @override
  void initState() {
    super.initState();
    _spots == null ? _loadSpots().then((_) => mounted ? setState(_begin) : null) : _begin();
    if (widget.solved) solved = true;
  }

  @override
  void dispose() {
    zoom.dispose();
    frame.dispose();
    super.dispose();
  }

  void _begin() {
    solved = false;
    hints = 0;
    said = '';
    shown = null;
    done = {};
    found = {};
    held = null;
    pin = null;
    wrong = placed = false;
    zoom.value = Matrix4.identity();
    final seed = c * 10 + r + 3, rnd = math.Random(seed);
    switch (now) {
      case Torn t:
        pieces = Pieces(t.across * t.down, seed);
      case Rings t:
        turns = [for (var i = 0; i < t.n; i++) 1 + rnd.nextInt(7)];
      case Order t:
        order = [for (var i = 0; i < t.cards.length; i++) i];
        while (order.first == 0 || order.last == t.cards.length - 1) {
          order.shuffle(rnd);
        }
      case Pick _ || Proof _:
        order = [for (var i = 0; i < (now is Pick ? 4 : 6); i++) i]..shuffle(rnd);
      case Look _:
        final d = _saved();
        if (d['c'] == c && d['r'] == r && d['found'] is List) found = {for (final x in d['found'] as List) '$x'};
      default:
    }
    _check();
  }

  void _note() {
    final d = _saved();
    _save({...d, 'c': c, 'r': r, 'far': math.max((d['far'] as int?) ?? 0, c), 'found': found.toList(), 'end': end || (d['end'] == true && c == 0 && r < 0)});
  }

  void _next() {
    setState(() {
      if (r + 1 < ch.riddles.length) {
        r++;
      } else if (c + 1 < story.length) {
        c++;
        r = -1;
      } else {
        end = true;
      }
      if (!end) _begin();
    });
    _note();
    Sound.play('take', volume: .5);
  }

  void _solve([String? sound]) {
    solved = true;
    wrong = false;
    said = '';
    held = null;
    Sound.play(sound ?? 'finish', volume: .5);
  }

  void _check() {
    if (solved) return;
    final ok = switch (now) {
      Look t => found.length == t.things.length,
      Torn _ => pieces!.whole,
      Rings _ => turns.every((x) => x % 8 == 0),
      Order _ => [for (var i = 0; i < order.length; i++) if (order[i] != i) i].isEmpty,
      Talk t => done.length == t.says.length,
      _ => false,
    };
    if (ok) _solve();
  }

  void _no(String why) {
    wrong = true;
    said = why;
    Sound.play('stone', volume: .4, pitch: .7);
  }

  // ----------------------------------------------------------------- help

  void _hint() {
    hideMenu();
    if (now == null || solved) return setState(() {});
    setState(() {
      hints++;
      wrong = false;
      switch (now!) {
        case Look t:
          final left = [for (final k in t.things.keys) if (!found.contains(k)) k];
          if (hints == 1) {
            said = tr('Pull the picture larger, and look at the edges too.');
          } else if (hints == 2) {
            said = tr('{0} are still hidden. One of them begins to shine.', [left.length]);
            shown = left.first;
          } else {
            _find(t, left.first);
          }
        case Torn _:
          said = hints == 1 ? tr('Begin with the corners and the edges.') : hints == 2 ? tr('You see the whole picture faintly behind the pieces.') : tr('One piece has gone to its place.');
          if (hints > 2) pieces!.help();
        case Rings _:
          said = hints == 1 ? tr('Begin with the outer ring: the sea belongs below.') : hints == 2 ? tr('The ring in the middle shows the ship. Its mast stands upright.') : tr('One ring has turned to its place.');
          if (hints > 2) turns = [...turns]..[turns.indexWhere((x) => x % 8 != 0)] = 0;
        case Order t:
          said = hints == 1 ? tr(t.hint) : hints == 2 ? tr('The first one: {0}', [t.cards.first]) : tr('One card has gone to its place.');
          if (hints > 2) {
            final i = [for (var i = 0; i < order.length; i++) if (order[i] != i) i].first;
            order = [...order]..remove(i)..insert(i, i);
          }
        case Pick t:
          said = hints == 1 ? tr(t.hint) : tr('This one is certainly wrong.');
          if (hints > 1) {
            final bad = [for (final i in order) if (i != t.right && !done.contains(i)) i];
            bad.isEmpty ? _solve() : done.add(bad.first);
          }
        case Place2 t:
          said = tr(hints > 1 ? 'It lies inside the ring.' : t.hint);
        case Proof t:
          said = hints == 1 ? tr(t.hint) : tr('This one belongs to it.');
          if (hints > 1) {
            done.removeWhere((i) => i > 2);
            done.add([for (var i = 0; i < 3; i++) if (!done.contains(i)) i].firstOrNull ?? 0);
            _prove();
          }
        case Talk _:
          said = tr('Tap the questions.');
      }
      _check();
    });
  }

  // -------------------------------------------------------------- riddles

  void _find(Look t, String k) {
    if (!found.add(k)) {
      said = tr(t.things[k]!);
      shown = k;
      return;
    }
    shown = k;
    said = tr(t.things[k]!);
    wrong = false;
    Sound.play('bell', volume: .35, pitch: 1.2);
    // The last thing is read before the riddle is done.
    if (found.length == t.things.length) {
      solved = true;
      Sound.play('finish', volume: .5);
    }
    _note();
  }

  Widget _look(Look t) {
    final s = (_spots?[t.scene] ?? const <String, dynamic>{}) as Map;
    return _Square(
        child: InteractiveViewer(
            transformationController: zoom,
            maxScale: 5,
            child: LayoutBuilder(builder: (_, b) {
              final z = b.maxWidth;
              return GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTapUp: (d) {
                    final p = d.localPosition / z;
                    String? best;
                    var far = double.infinity;
                    for (final MapEntry(:key, :value) in s.entries) {
                      final v = value as List;
                      final x = (p - Offset((v[0] as num).toDouble(), (v[1] as num).toDouble())).distance;
                      // Never smaller than a finger.
                      if (x < math.max((v[2] as num) * 1.05, 24 / z / zoom.value.getMaxScaleOnAxis()) && x < far) (best, far) = ('$key', x);
                    }
                    setState(() {
                      if (best != null) {
                        _find(t, best);
                      } else {
                        said = '';
                        shown = null;
                      }
                    });
                  },
                  child: Stack(fit: StackFit.expand, children: [
                    Image.asset(_art(t.scene), fit: BoxFit.cover),
                    for (final MapEntry(:key, :value) in s.entries)
                      if (found.contains(key) || (key == shown && hints > 1))
                        Positioned(
                            left: ((value as List)[0] as num) * z - (value[2] as num) * z * 1.1,
                            top: (value[1] as num) * z - (value[2] as num) * z * 1.1,
                            child: IgnorePointer(
                                child: Container(
                                    width: (value[2] as num) * z * 2.2,
                                    height: (value[2] as num) * z * 2.2,
                                    decoration: BoxDecoration(
                                        shape: BoxShape.circle, border: Border.all(color: _gold.withValues(alpha: key == shown ? 1 : .45), width: key == shown ? 3 : 1.5)))))
                  ]));
            })));
  }

  Widget _torn(Torn t) => Center(
      child: AspectRatio(
          aspectRatio: t.shape,
          child: LayoutBuilder(builder: (_, b) {
            final w = b.maxWidth / t.across, h = b.maxHeight / t.down, all = Size(b.maxWidth, b.maxHeight);
            Widget piece(int i, {double grow = 1}) {
              final k = pieces!.at[i];
              return Transform.rotate(
                  angle: pieces!.turned[i] ? math.pi : 0,
                  child: SizedBox(
                      width: w * grow,
                      height: h * grow,
                      child: ClipPath(
                          clipper: solved ? null : _Rough(k),
                          child: OverflowBox(
                              maxWidth: all.width * grow,
                              maxHeight: all.height * grow,
                              minWidth: all.width * grow,
                              minHeight: all.height * grow,
                              alignment: Alignment(t.across == 1 ? 0 : -1 + 2 * (k % t.across) / (t.across - 1), t.down == 1 ? 0 : -1 + 2 * (k ~/ t.across) / (t.down - 1)),
                              child: Image.asset(_art(t.picture), fit: BoxFit.fill)))));
            }

            return Stack(children: [
              Positioned.fill(child: DecoratedBox(decoration: BoxDecoration(border: Border.all(color: _gold.withValues(alpha: .4)), borderRadius: BorderRadius.circular(6)))),
              if (hints > 1) Positioned.fill(child: Opacity(opacity: .28, child: Image.asset(_art(t.picture), fit: BoxFit.fill))),
              for (var i = 0; i < pieces!.n; i++)
                Positioned(
                    left: (i % t.across) * w,
                    top: (i ~/ t.across) * h,
                    child: solved
                        ? piece(i)
                        : DragTarget<int>(
                            onAcceptWithDetails: (d) => setState(() {
                                  pieces!.swap(d.data, i);
                                  wrong = false;
                                  said = '';
                                  Sound.play('move', volume: .5);
                                  _check();
                                }),
                            builder: (_, over, __) => Draggable<int>(
                                data: i,
                                maxSimultaneousDrags: 1,
                                feedback: piece(i, grow: 1.06),
                                childWhenDragging: SizedBox(width: w, height: h),
                                child: GestureDetector(
                                    onTap: () => setState(() {
                                          pieces!.turned[i] = !pieces!.turned[i];
                                          Sound.play('tick', volume: .5);
                                          _check();
                                        }),
                                    child: Opacity(opacity: over.isEmpty ? 1 : .6, child: piece(i)))))),
            ]);
          })));

  Widget _rings(Rings t) => _Square(
          child: LayoutBuilder(builder: (_, b) {
        final z = b.maxWidth;
        return GestureDetector(
            onTapUp: solved
                ? null
                : (d) {
                    final f = (d.localPosition - Offset(z / 2, z / 2)).distance / (z / 2);
                    if (f > 1) return;
                    final i = math.min(t.n - 1, (f * t.n).floor());
                    setState(() {
                      turns = [...turns]..[i] = (turns[i] + 1) % 8;
                      Sound.play('stone', volume: .5);
                      _check();
                    });
                  },
            child: Stack(children: [
              for (var i = t.n - 1; i >= 0; i--)
                Positioned.fill(
                    child: Semantics(
                        label: tr('Ring {0}', [i + 1]),
                        child: ClipOval(
                            clipper: _RingClip((i + 1) / t.n),
                            child: AnimatedRotation(
                                turns: turns[i] / 8, duration: Duration(milliseconds: turns[i] == 0 ? 0 : 260), child: Image.asset(_art('disc'), fit: BoxFit.fill))))),
              if (!solved)
                Positioned.fill(
                    child: IgnorePointer(
                        child: CustomPaint(painter: _RingLines(t.n)))),
            ]));
      }));

  void _choose(Pick t, int i) => setState(() {
        if (i == t.right) {
          _solve();
        } else {
          done.add(i);
          _no(tr('No, that does not fit. Look at the clue again.'));
        }
      });

  Widget _pick(Pick t) {
    if (t.picture.isNotEmpty) {
      return _Square(
          child: GridView.count(physics: const NeverScrollableScrollPhysics(), padding: EdgeInsets.zero, crossAxisCount: 2, mainAxisSpacing: 10, crossAxisSpacing: 10, children: [
        for (final (n, i) in order.indexed)
          Semantics(
              button: true,
              label: tr('Picture {0}', [n + 1]),
              child: GestureDetector(
                  onTap: solved || done.contains(i) ? null : () => _choose(t, i),
                  child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 200),
                      opacity: done.contains(i) || (solved && i != t.right) ? .25 : 1,
                      child: Container(
                          decoration: BoxDecoration(border: Border.all(color: solved && i == t.right ? _gold : Colors.transparent, width: 4), borderRadius: BorderRadius.circular(8)),
                          child: Image.asset(_art('${t.picture}$i'), fit: BoxFit.cover)))))
      ]));
    }
    return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
      if (t.watch)
        const Flexible(
            child: Padding(
                padding: EdgeInsets.only(bottom: 14),
                child: Row(children: [Expanded(child: _Dial(3, 10, 'The watch')), SizedBox(width: 14), Expanded(child: _Dial(11, 10, 'Doha'))]))),
      if (t.compass) const Flexible(child: Padding(padding: EdgeInsets.only(bottom: 14), child: AspectRatio(aspectRatio: 1, child: CustomPaint(painter: _Rose())))),
      if (!t.watch && !t.compass) const Flexible(child: Padding(padding: EdgeInsets.only(bottom: 14), child: FittedBox(child: Thing('letter', size: 220)))),
      for (final i in order)
        Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: _Answer(tr(t.answers[i]), on: solved && i == t.right, off: done.contains(i) || (solved && i != t.right), tap: solved || done.contains(i) ? null : () => _choose(t, i))),
    ]);
  }

  Widget _place(Place2 t) {
    final shape = t.ecuador ? 1.0 : 2160 / 828;
    // The sheet and the world: degrees from its left upper corner.
    Offset at(double lat, double lon) =>
        t.ecuador ? Offset((lon + 81.4) * 150 / 1000, (1.6 - lat) * 150 / 1000) : Offset((lon + 180) / 360, (78 - lat) / 138);
    return LayoutBuilder(builder: (_, b) {
      final h = t.ecuador ? math.min(b.maxHeight, b.maxWidth) : math.max(math.min(b.maxHeight, 520.0), b.maxWidth / shape), w = h * shape;
      final goal = at(t.lat, t.lon);
      // It opens over the Atlantic, between the two halves of the story.
      if (!placed) {
        placed = true;
        final x = math.min(0.0, math.max(b.maxWidth - w, b.maxWidth / 2 - w * .5));
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted && !t.ecuador) zoom.value = Matrix4.translationValues(x, 0, 0);
        });
      }
      return Center(
          child: ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: SizedBox(
                  width: math.min(b.maxWidth, w),
                  height: h,
                  child: InteractiveViewer(
                      transformationController: zoom,
                      constrained: false,
                      minScale: math.min(1, b.maxWidth / w),
                      maxScale: 9,
                      child: GestureDetector(
                          onTapUp: solved
                              ? null
                              : (d) => setState(() {
                                    pin = Offset(d.localPosition.dx / w, d.localPosition.dy / h);
                                    final lon = t.ecuador ? pin!.dx * 1000 / 150 - 81.4 : pin!.dx * 360 - 180, lat = t.ecuador ? 1.6 - pin!.dy * 1000 / 150 : 78 - pin!.dy * 138;
                                    final x = math.sqrt(math.pow(lat - t.lat, 2) + math.pow((lon - t.lon) * math.cos(t.lat * math.pi / 180), 2));
                                    // A finger on the whole world covers more than a finger on a large map.
                                    final finger = 13 / zoom.value.getMaxScaleOnAxis() * (t.ecuador ? 1000 / 150 : 360) / w;
                                    if (x < math.max(t.near, t.ecuador ? 0 : math.min(finger, t.near * 2))) {
                                      pin = goal;
                                      _solve();
                                    } else {
                                      _no(x < t.near * 4 ? tr('Very near, but not yet there.') : tr('No, not here.'));
                                    }
                                  }),
                          child: SizedBox(
                              width: w,
                              height: h,
                              child: ValueListenableBuilder(
                                  valueListenable: zoom,
                                  builder: (_, m, child) => CustomPaint(foregroundPainter: _Pin(pin, solved, hints > 1 ? goal : null, 1 / m.getMaxScaleOnAxis(), t.ecuador ? .12 : .045), child: child),
                                  child: Image.asset(_art(t.ecuador ? 'ecuador' : 'world'), fit: BoxFit.fill))))))));
    });
  }

  Widget _order(Order t) => Center(
      child: ReorderableListView(
          shrinkWrap: true,
          buildDefaultDragHandles: false,
          proxyDecorator: (w, _, __) => Material(color: Colors.transparent, child: w),
          onReorderItem: (a, b) => setState(() {
                if (solved) return;
                final l = [...order];
                l.insert(b, l.removeAt(a));
                order = l;
                Sound.play('move', volume: .5);
                _check();
              }),
          children: [
        for (final (n, i) in order.indexed)
          ReorderableDragStartListener(
              key: ValueKey(i),
              index: n,
              enabled: !solved,
              child: Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Container(
                      constraints: const BoxConstraints(minHeight: 58),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                      decoration: BoxDecoration(color: const Color(0xFFEFE0BC), borderRadius: BorderRadius.circular(8), border: Border.all(color: solved ? _gold : const Color(0xFF7A6236), width: solved ? 3 : 1)),
                      child: Row(children: [
                        Expanded(child: Text(t.cards[i], textDirection: TextDirection.ltr, style: figure(15, c: const Color(0xFF33201A)))),
                        // One step up or down without dragging.
                        if (!solved)
                          for (final (icon, d) in const [(Icons.keyboard_arrow_up_rounded, -1), (Icons.keyboard_arrow_down_rounded, 1)])
                            IconButton(
                                visualDensity: VisualDensity.compact,
                                tooltip: d < 0 ? tr('Move up') : tr('Move down'),
                                onPressed: n + d < 0 || n + d >= order.length
                                    ? null
                                    : () => setState(() {
                                          final l = [...order];
                                          l.insert(n + d, l.removeAt(n));
                                          order = l;
                                          Sound.play('move', volume: .5);
                                          _check();
                                        }),
                                icon: Icon(icon, color: const Color(0xFF6A4A2A))),
                      ])))),
      ]));

  Widget _talk(Talk t) => Column(children: [
        Expanded(child: _Square(child: ClipRRect(borderRadius: BorderRadius.circular(16), child: Image.asset(_art(t.scene), fit: BoxFit.cover)))),
        const SizedBox(height: 10),
        for (final (i, (q, a)) in t.says.indexed)
          Padding(
              padding: const EdgeInsets.only(bottom: 7),
              child: _Answer(tr(q), on: shown == '$i', off: false, seen: done.contains(i), tap: () => setState(() {
                    done.add(i);
                    shown = '$i';
                    said = tr('{0}: "{1}"', [tr(t.who), tr(a)]);
                    Sound.play('take', volume: .35);
                    // Two answers open the way; the others stay for the curious.
                    if (done.length > 1) solved = true;
                  }))),
      ]);

  void _prove() {
    if (done.length < 3) return;
    if (done.every((i) => i < 3)) return _solve();
    _no(tr('Not all three prove it. Put one of them back.'));
  }

  Widget _proof(Proof t) => LayoutBuilder(builder: (_, b) {
        final n = b.maxWidth > 520 ? 3 : 2, rows = 6 ~/ n;
        return GridView.count(
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            crossAxisCount: n,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: ((b.maxWidth - 8 * (n - 1)) / n) / math.max(80, (b.maxHeight - 8 * (rows - 1)) / rows),
            children: [
              for (final i in order)
                Semantics(
                    button: true,
                    selected: done.contains(i),
                    child: GestureDetector(
                        onTap: solved
                            ? null
                            : () => setState(() {
                                  wrong = false;
                                  said = '';
                                  if (!done.remove(i)) {
                                    if (done.length == 3) return;
                                    done.add(i);
                                  }
                                  Sound.play('take', volume: .4);
                                  _prove();
                                }),
                        child: AnimatedContainer(
                            duration: const Duration(milliseconds: 180),
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                                color: done.contains(i) ? const Color(0xFF2F4480) : _card,
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(color: done.contains(i) ? _gold : Colors.white24, width: done.contains(i) ? 3 : 1)),
                            child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                              Flexible(child: FittedBox(child: Thing(t.things[i].$1, size: 80))),
                              const SizedBox(height: 4),
                              Text(tr(t.things[i].$2), textAlign: TextAlign.center, maxLines: 4, overflow: TextOverflow.ellipsis, style: txt(14, w: 600, c: _cream)),
                            ])))),
            ]);
      });

  // -------------------------------------------------------------- the page

  @override
  Widget build(BuildContext context) {
    final q = now, size = MediaQuery.sizeOf(context), wide = size.width > size.height * 1.1;
    final pad = MediaQuery.paddingOf(context);
    Widget cover(String scene, List<Widget> below) => Stack(fit: StackFit.expand, children: [
          Image.asset(_art(scene), fit: BoxFit.cover),
          const DecoratedBox(
              decoration: BoxDecoration(
                  gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Color(0x880E1730), Color(0xF20E1730), _night], stops: [.25, .5, .72, 1]))),
          Align(
              alignment: Alignment.bottomCenter,
              child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 620),
                  child: SingleChildScrollView(
                      padding: EdgeInsets.fromLTRB(22, 80, 22, 26 + pad.bottom), child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: below)))),
        ]);

    Widget body;
    if (end) {
      body = cover('sigsig', [
        Text(tr('The end'), style: txt(32, w: 750, c: _gold)),
        const SizedBox(height: 8),
        Text(tr('Two brothers, forty years and one step through a door. If you like, read the story of the lost son in the Gospel of Luke, chapter 15.'), style: txt(17, c: _cream)),
        for (final (h, t) in truths) ...[
          const SizedBox(height: 14),
          Text(tr(h), style: txt(16, w: 750, c: _gold)),
          Text(tr(t), style: txt(15, c: _cream)),
        ],
        const SizedBox(height: 18),
        BigButton('Close', () => Navigator.of(context).pop()),
      ]);
    } else if (q == null) {
      body = cover(ch.scene, [
        Text('${tr('Chapter {0}', [c + 1])}  ·  ${ch.place}', style: txt(16, w: 700, c: _gold)),
        Text(tr(ch.title), style: txt(31, w: 750, c: _cream)),
        const SizedBox(height: 8),
        Text(tr(ch.intro), style: txt(17, c: _cream)),
        if (c == 0) ...[
          const SizedBox(height: 8),
          Text(tr('If you are stuck: the button … in the corner gives you a hint.'), style: txt(15, c: _dim)),
        ],
        const SizedBox(height: 18),
        BigButton('Go on', _next),
      ]);
    } else {
      final art = switch (q) {
        Look t => _look(t),
        Torn t => _torn(t),
        Rings t => _rings(t),
        Pick t => _pick(t),
        Place2 t => _place(t),
        Order t => _order(t),
        Talk t => _talk(t),
        Proof t => _proof(t),
      };
      final ready = solved && !(q is Look && q.done.isEmpty && found.length < q.things.length);
      final words = Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(tr(q.task), style: txt(17, w: 650, c: ready && q.done.isNotEmpty ? _dim : _cream)),
        if (q case Look t) Text(tr('{0} of {1} found', [found.length, t.things.length]), style: txt(14, c: _dim)),
        if (said.isNotEmpty)
          Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (q is Look && shown != null && found.contains(shown)) Padding(padding: const EdgeInsetsDirectional.only(end: 12), child: Thing(shown!, size: 62)),
                Expanded(child: Text(said, style: txt(16, c: wrong ? const Color(0xFFFFB59A) : const Color(0xFFFFE6AE)))),
              ])),
        if (ready) ...[
          if (q.done.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(tr(q.done), style: txt(17, w: 600, c: const Color(0xFFFFE6AE)))),
          const SizedBox(height: 14),
          BigButton('Go on', _next),
        ],
      ]);
      final top = pad.top + 62;
      body = DecoratedBox(
          decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Color(0xFF17244A), _night])),
          child: wide
              ? Padding(
                  padding: EdgeInsets.fromLTRB(18 + pad.left, 14 + pad.top, 18 + pad.right, 14 + pad.bottom),
                  child: Row(children: [
                    Expanded(flex: 3, child: Padding(padding: const EdgeInsets.only(top: 40), child: art)),
                    const SizedBox(width: 22),
                    Expanded(flex: 2, child: Center(child: SingleChildScrollView(padding: const EdgeInsets.only(top: 56), child: words))),
                  ]))
              : Padding(
                  padding: EdgeInsets.fromLTRB(12, top, 12, 14 + pad.bottom),
                  child: Column(children: [
                    Expanded(child: art),
                    const SizedBox(height: 12),
                    // The words take what they need, up to a little under half.
                    ConstrainedBox(constraints: BoxConstraints(maxHeight: size.height * .42), child: SingleChildScrollView(child: Padding(padding: const EdgeInsets.symmetric(horizontal: 6), child: words))),
                  ])));
    }
    return Scaffold(
        backgroundColor: _night,
        body: Stack(children: [
          Positioned.fill(child: body),
          quietTop(context,
              frame: frame,
              title: end ? '' : tr(ch.title),
              start: () => q != null,
              score: () => Text(end ? '6 / 6' : '${c + 1} / ${story.length}', textDirection: TextDirection.ltr, style: figure(14)),
              buttons: [
                SquareButton(Icons.arrow_back_rounded, tr('Back'), () => Navigator.of(context).pop()),
                if (q != null && !solved) SquareButton(Icons.lightbulb_outline_rounded, tr('Hint'), _hint),
                if (q != null) SquareButton(Icons.restart_alt_rounded, tr('Begin this page again'), () => setState(() {
                      hideMenu();
                      found = {};
                      _save({..._saved(), 'found': const <String>[]});
                      _begin();
                    })),
                const SoundButton(),
              ]),
        ]));
  }
}

/// As large as there is room, and square.
class _Square extends StatelessWidget {
  final Widget child;
  const _Square({required this.child});
  @override
  Widget build(BuildContext context) => Center(child: AspectRatio(aspectRatio: 1, child: ClipRRect(borderRadius: BorderRadius.circular(14), child: child)));
}

class _Answer extends StatelessWidget {
  final String text;
  final bool on, off, seen;
  final VoidCallback? tap;
  const _Answer(this.text, {required this.on, required this.off, this.seen = false, required this.tap});
  @override
  Widget build(BuildContext context) => Opacity(
      opacity: off ? .35 : 1,
      child: Material(
          color: on ? const Color(0xFF2F4480) : _card,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13), side: BorderSide(color: on ? _gold : Colors.white24, width: on ? 2.5 : 1)),
          child: InkWell(
              customBorder: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
              onTap: tap,
              child: Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(minHeight: 48),
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
                  alignment: AlignmentDirectional.centerStart,
                  child: Row(children: [
                    Expanded(child: Text(text, style: txt(16, w: 600, c: _cream))),
                    if (seen) const Icon(Icons.check_rounded, color: _gold, size: 20),
                  ])))));
}

/// A torn edge, a little different for every piece.
class _Rough extends CustomClipper<Path> {
  final int seed;
  const _Rough(this.seed);
  @override
  Path getClip(Size z) {
    final r = math.Random(seed * 7 + 1), p = <Offset>[];
    const n = 7;
    double j() => r.nextDouble() * 3.4;
    for (var i = 0; i < n; i++) p.add(Offset(z.width * i / n, j()));
    for (var i = 0; i < n; i++) p.add(Offset(z.width - j(), z.height * i / n));
    for (var i = n; i > 0; i--) p.add(Offset(z.width * i / n, z.height - j()));
    for (var i = n; i > 0; i--) p.add(Offset(j(), z.height * i / n));
    return Path()..addPolygon(p, true);
  }

  @override
  bool shouldReclip(_Rough o) => o.seed != seed;
}

class _RingClip extends CustomClipper<Rect> {
  final double part;
  const _RingClip(this.part);
  @override
  Rect getClip(Size z) => Rect.fromCircle(center: z.center(Offset.zero), radius: z.width / 2 * part);
  @override
  bool shouldReclip(_RingClip o) => o.part != part;
}

class _RingLines extends CustomPainter {
  final int n;
  const _RingLines(this.n);
  @override
  void paint(Canvas c, Size z) {
    for (var i = 1; i < n; i++) {
      c.drawCircle(z.center(Offset.zero), z.width / 2 * i / n, Paint()..style = PaintingStyle.stroke..strokeWidth = 5..color = const Color(0xFF6A4A1C));
      c.drawCircle(z.center(Offset.zero), z.width / 2 * i / n, Paint()..style = PaintingStyle.stroke..strokeWidth = 2..color = _gold);
    }
  }

  @override
  bool shouldRepaint(_RingLines o) => false;
}

class _Dial extends StatelessWidget {
  final int hour, minute;
  final String name;
  const _Dial(this.hour, this.minute, this.name);
  @override
  Widget build(BuildContext context) => Column(children: [
        Expanded(child: Center(child: AspectRatio(aspectRatio: 1, child: CustomPaint(painter: _DialPaint(hour, minute))))),
        const SizedBox(height: 4),
        Text(tr(name), style: txt(16, w: 700, c: _cream)),
      ]);
}

class _DialPaint extends CustomPainter {
  final int hour, minute;
  const _DialPaint(this.hour, this.minute);
  @override
  void paint(Canvas c, Size z) {
    final o = z.center(Offset.zero), r = z.width / 2 - 2;
    const ink = Color(0xFF33271A);
    c.drawCircle(o, r, Paint()..shader = const LinearGradient(colors: [Color(0xFFF0D48A), Color(0xFF8C6A22), Color(0xFFE4C06A)]).createShader(Rect.fromCircle(center: o, radius: r)));
    c.drawCircle(o, r * .84, Paint()..color = const Color(0xFFF7F1E0));
    void hand(double turn, double from, double to, double w) => c.drawLine(o + Offset.fromDirection(turn * math.pi * 2 - math.pi / 2, r * from), o + Offset.fromDirection(turn * math.pi * 2 - math.pi / 2, r * to),
        Paint()..color = ink..strokeWidth = r * w..strokeCap = StrokeCap.round);
    for (var i = 0; i < 60; i++) {
      hand(i / 60, i % 5 == 0 ? .68 : .75, .79, i % 5 == 0 ? .035 : .012);
    }
    hand((hour + minute / 60) / 12, 0, .42, .07);
    hand(minute / 60, 0, .64, .045);
    c.drawCircle(o, r * .06, Paint()..color = ink);
  }

  @override
  bool shouldRepaint(_DialPaint o) => o.hour != hour || o.minute != minute;
}

/// A compass, with the evening sun in the west.
class _Rose extends CustomPainter {
  const _Rose();
  @override
  void paint(Canvas c, Size z) {
    final o = z.center(Offset.zero), r = z.width / 2 - 2;
    c.drawCircle(o, r, Paint()..color = _card);
    c.drawCircle(o, r, Paint()..style = PaintingStyle.stroke..strokeWidth = 3..color = _gold);
    for (var i = 0; i < 8; i++) {
      final a = i * math.pi / 4, l = i.isEven ? r * .66 : r * .4;
      for (final s in const [-1, 1]) {
        c.drawPath(Path()..addPolygon([o, o + Offset.fromDirection(a + s * .32, r * .17), o + Offset.fromDirection(a, l)], true), Paint()..color = s < 0 ? _gold : const Color(0xFF8C6A22));
      }
    }
    for (final (i, s) in ['N', 'E', 'S', 'W'].indexed) {
      final t = TextPainter(text: TextSpan(text: s, style: txt(r * .2, w: 750, c: _cream)), textDirection: TextDirection.ltr)..layout();
      t.paint(c, o + Offset.fromDirection(i * math.pi / 2 - math.pi / 2, r * .82) - Offset(t.width / 2, t.height / 2));
    }
  }

  @override
  bool shouldRepaint(_Rose o) => false;
}

class _Pin extends CustomPainter {
  final Offset? at, ring;
  final bool right;
  final double k, wide;
  const _Pin(this.at, this.right, this.ring, this.k, this.wide);
  @override
  void paint(Canvas c, Size z) {
    if (ring case final g? when !right) {
      // Not quite in the middle, so that something is left to find.
      c.drawCircle(Offset(g.dx * z.width, g.dy * z.height) + Offset(z.width * wide * .3, z.width * wide * .2), z.width * wide,
          Paint()..style = PaintingStyle.stroke..strokeWidth = 4 * k..color = const Color(0xFFC2262E));
    }
    if (at case final p?) {
      final q = Offset(p.dx * z.width, p.dy * z.height), col = right ? const Color(0xFF1F8A4A) : const Color(0xFFC2262E);
      c.drawPath(
          Path()
            ..moveTo(q.dx, q.dy)
            ..quadraticBezierTo(q.dx - 13 * k, q.dy - 17 * k, q.dx - 11 * k, q.dy - 27 * k)
            ..arcToPoint(Offset(q.dx + 11 * k, q.dy - 27 * k), radius: Radius.circular(11 * k))
            ..quadraticBezierTo(q.dx + 13 * k, q.dy - 17 * k, q.dx, q.dy),
          Paint()..color = col);
      c.drawCircle(q - Offset(0, 28 * k), 4.6 * k, Paint()..color = Colors.white);
    }
  }

  @override
  bool shouldRepaint(_Pin o) => o.at != at || o.ring != ring || o.k != k || o.right != right;
}

/// The picture on the card in the list of games.
class TravellerArt extends StatelessWidget {
  const TravellerArt({super.key});
  @override
  Widget build(BuildContext context) => Image.asset(_art('suitcase'), fit: BoxFit.cover, alignment: const Alignment(0, .1), cacheWidth: 900);
}
