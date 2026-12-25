// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../app.dart';
import '../chess.dart';
import '../i18n.dart';
import '../play.dart';
import '../sound.dart';
import '../widgets.dart';
import 'voyage.dart';

const _gold = Color(0xFFE0B04A), _grout = Color(0xFFCCBFA8);

/// Games that need no internet and can stop at any moment.
class GamesScreen extends StatelessWidget {
  const GamesScreen({super.key});

  Widget _card(String name, String note, CustomPainter? art, Widget page) => Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Material(
          color: pal.raised,
          borderRadius: BorderRadius.circular(24),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
              onTap: () => go(page),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                SizedBox(height: 150, child: ClipRect(child: art == null ? null : CustomPaint(painter: art))),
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
          _card('In the Footsteps of Saint Paul', 'Sail the great sea from harbour to harbour, through wind and storm', a == null ? null : _Strip(a, 3), const PaulScreen()),
          _card('Mosaic', 'Lay gold and coloured stones until the picture appears', a == null ? null : _Strip(a, 0), const MosaicList()),
          _card('Window Bingo', 'Who sees it first? For 1 to 4 players, in a plane, car or train', a == null ? null : _Strip(a, 1), const BingoScreen()),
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
      case 0:
        final k = z.width / Mosaic.wide;
        c.scale(k);
        c.translate(0, -(a.mosaics[2].name.startsWith('Ship') ? 175 : 100).toDouble());
        c.drawRect(const Rect.fromLTWH(0, 0, Mosaic.wide, Mosaic.high), Paint()..color = _grout);
        paintStones(c, a.mosaics[2]);
      case 1:
        final s = z.height / 2, n = (z.width / s).ceil();
        for (final (i, k) in const [3, 11, 5, 18, 29, 15, 2, 26, 12, 13, 0, 9, 7, 19, 6, 8, 1, 16].indexed) {
          final x = i % 9, y = i ~/ 9;
          if (x < n) paintSight(c, a, k, Rect.fromLTWH(x * s + 2, y * s + 2, s - 4, s - 4));
        }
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

// ---------------------------------------------------------------- Mosaic

void paintStones(Canvas c, Mosaic m, [List<bool>? laid]) {
  if (laid == null) {
    c.drawVertices(ui.Vertices.raw(VertexMode.triangles, m.corners, colors: m.shades), BlendMode.dst, Paint());
    return;
  }
  final n = laid.where((x) => x).length;
  if (n == 0) return;
  final p = Float32List(n * 12), s = Int32List(n * 6);
  var k = 0;
  for (var i = 0; i < m.n; i++) {
    if (!laid[i]) continue;
    p.setRange(k * 12, k * 12 + 12, m.corners, i * 12);
    s.setRange(k * 6, k * 6 + 6, m.shades, i * 6);
    k++;
  }
  c.drawVertices(ui.Vertices.raw(VertexMode.triangles, p, colors: s), BlendMode.dst, Paint());
}

Map<String, dynamic> _saved(String game) {
  final m = store.games[game];
  return m is Map ? Map<String, dynamic>.from(m) : {};
}

List<bool> _laid(Mosaic m) => Mosaic.unpack(_saved('mosaic')[m.name], m.n);

class MosaicList extends StatefulWidget {
  const MosaicList({super.key});
  @override
  State<MosaicList> createState() => _MosaicListState();
}

class _MosaicListState extends State<MosaicList> {
  @override
  Widget build(BuildContext context) => FutureBuilder(
      future: Art.load(),
      initialData: Art.now,
      builder: (context, s) => Page2('Mosaic', [
            Text(tr('Choose a picture'), style: txt(16, c: pal.muted)),
            const SizedBox(height: 14),
            LayoutBuilder(builder: (context, b) {
              final n = b.maxWidth > 560 ? 3 : 2, w = (b.maxWidth - 14 * (n - 1)) / n;
              return Wrap(spacing: 14, runSpacing: 18, children: [
                for (final m in s.data?.mosaics ?? const <Mosaic>[])
                  () {
                    final l = _laid(m), k = l.where((x) => x).length;
                    return SizedBox(
                        width: w,
                        child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () async {
                              await nav.currentState!.push(MaterialPageRoute<void>(builder: (_) => MosaicScreen(m)));
                              if (mounted) setState(() {});
                            },
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              ClipRRect(
                                  borderRadius: BorderRadius.circular(14),
                                  child: AspectRatio(
                                      aspectRatio: Mosaic.wide / Mosaic.high,
                                      child: CustomPaint(painter: _MosaicPainter(m, l, -2)))),
                              const SizedBox(height: 8),
                              Text(tr(m.name), style: txt(16, w: 700)),
                              Text(k == 0 ? tr('{0} stones', [m.n]) : k == m.n ? tr('Finished') : '${k * 100 ~/ m.n}%',
                                  style: txt(14, c: k == m.n ? pal.accent : pal.muted)),
                            ])));
                  }()
              ]);
            }),
          ], action: const SoundButton()));
}

class _MosaicPainter extends CustomPainter {
  final Mosaic m;
  final List<bool> laid;

  /// The colour in the hand, whose places are shown; -1 for none, -2 for a
  /// pale look at the whole picture.
  final int hand;
  final double zoom, shine;
  final Offset move;
  final Map<int, double> fresh;
  final Object? stamp;
  _MosaicPainter(this.m, this.laid, this.hand, {this.zoom = 1, this.move = Offset.zero, this.fresh = const {}, this.shine = -1, this.stamp});

  @override
  void paint(Canvas c, Size z) {
    final k = z.width / Mosaic.wide;
    c.clipRect(Offset.zero & z);
    c.translate(move.dx, move.dy);
    c.scale(k * zoom);
    const all = Rect.fromLTWH(0, 0, Mosaic.wide, Mosaic.high);
    c.drawRect(all, Paint()..color = _grout);
    // Empty places: a pressed hollow, and those for the stone in the hand
    // show its colour.
    final p = Float32List(m.n * 12), s = Int32List(m.n * 6);
    var n = 0;
    for (var i = 0; i < m.n; i++) {
      if (laid[i]) continue;
      p.setRange(n * 12, n * 12 + 12, m.corners, i * 12);
      final it = m.colour[i] == hand;
      if (hand == -2) {
        final v = Color.lerp(m.colours[m.colour[i]], _grout, .42)!.toARGB32();
        s.fillRange(n * 6, n * 6 + 6, v);
        n++;
        continue;
      }
      final q = it ? Color.lerp(m.colours[hand], Colors.white, .45)!.toARGB32() : 0xFFB9AA90;
      final u = it ? Color.lerp(m.colours[hand], Colors.white, .62)!.toARGB32() : 0xFFC3B59C;
      for (var e = 0; e < 6; e++) {
        s[n * 6 + e] = e == 0 || e == 3 ? q : u;
      }
      n++;
    }
    if (n > 0) {
      c.drawVertices(
          ui.Vertices.raw(VertexMode.triangles, Float32List.sublistView(p, 0, n * 12), colors: Int32List.sublistView(s, 0, n * 6)),
          BlendMode.dst, Paint());
    }
    paintStones(c, m, laid);
    // A stone that was just laid lights up for a moment.
    for (final MapEntry(key: i, value: v) in fresh.entries) {
      final o = i * 12, l = m.corners;
      c.drawPath(
          Path()
            ..moveTo(l[o], l[o + 1])
            ..lineTo(l[o + 2], l[o + 3])
            ..lineTo(l[o + 4], l[o + 5])
            ..lineTo(l[o + 10], l[o + 11])
            ..close(),
          Paint()..color = Colors.white.withValues(alpha: .85 * (1 - v)));
    }
    if (shine >= 0 && shine < 1) {
      final x = -500 + 1900 * shine;
      c.drawRect(all, Paint()
        ..blendMode = BlendMode.plus
        ..shader = ui.Gradient.linear(Offset(x, 0), Offset(x + 260, 190),
            const [Color(0x00FFE9B0), Color(0x88FFE9B0), Color(0x00FFE9B0)], const [0, .5, 1]));
    }
  }

  @override
  bool shouldRepaint(_MosaicPainter o) =>
      o.stamp != stamp || o.hand != hand || o.zoom != zoom || o.move != move || fresh.isNotEmpty || o.fresh.isNotEmpty || o.shine != shine || o.laid != laid;
}

class MosaicScreen extends StatefulWidget {
  final Mosaic m;

  /// How much is laid already, for the test pictures.
  final double done;
  const MosaicScreen(this.m, {super.key, this.done = 0});
  @override
  State<MosaicScreen> createState() => _MosaicScreenState();
}

class _MosaicScreenState extends State<MosaicScreen> with TickerProviderStateMixin, WidgetsBindingObserver {
  late final Mosaic m = widget.m;
  late List<bool> laid = _laid(m);
  late final left = List.filled(m.colours.length, 0);
  late final glow = AnimationController(vsync: this, duration: const Duration(seconds: 1))..addListener(_tick);
  late final shine = AnimationController(vsync: this, duration: const Duration(milliseconds: 2600));
  final fresh = <int, DateTime>{};
  var hand = 0, stamp = 0, zoom = 1.0, _zoom0 = 1.0, _two = false;
  var move = Offset.zero, _from = Offset.zero;
  Offset? _last;
  Size box = Size.zero;
  bool changed = false;

  bool get finished => left.every((x) => x == 0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    for (var i = 0; i < m.n * widget.done; i++) {
      laid[(i * 7) % m.n] = true;
    }
    _count();
    hand = left.indexWhere((x) => x > 0).clamp(0, m.colours.length - 1);
  }

  void _count() {
    left.fillRange(0, left.length, 0);
    for (var i = 0; i < m.n; i++) {
      if (!laid[i]) left[m.colour[i]]++;
    }
  }

  void _tick() {
    final now = DateTime.now();
    fresh.removeWhere((_, t) => now.difference(t).inMilliseconds > 420);
    if (fresh.isEmpty) glow.stop();
    setState(() {});
  }

  void _save() {
    if (!changed) return;
    changed = false;
    store.games['mosaic'] = _saved('mosaic')..[m.name] = Mosaic.pack(laid);
    unawaited(store.save());
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.paused || s == AppLifecycleState.hidden) _save();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _save();
    glow.dispose();
    shine.dispose();
    super.dispose();
  }

  Offset _onMap(Offset p) => (p - move) / (zoom * box.width / Mosaic.wide);

  /// Lays the stones of this colour under the finger. A tap where another
  /// colour belongs takes that colour in the hand.
  void _touch(Offset p, {bool tap = false}) {
    if (finished) return;
    final o = _onMap(p), r = 17 / (zoom * box.width / Mosaic.wide);
    var hit = false, near = -1, best = r * r * 2.5;
    for (var i = 0; i < m.n; i++) {
      if (laid[i]) continue;
      final dx = m.x[i] - o.dx, dy = m.y[i] - o.dy, d = dx * dx + dy * dy;
      if (m.colour[i] == hand) {
        if (d < r * r) {
          laid[i] = true;
          left[hand]--;
          fresh[i] = DateTime.now();
          hit = true;
        }
      } else if (d < best) {
        best = d;
        near = m.colour[i];
      }
    }
    if (hit) {
      changed = true;
      stamp++;
      if (!glow.isAnimating) glow.repeat();
      Sound.play('stone', volume: .7, vary: .16);
      if (left[hand] == 0) {
        _save();
        Sound.play(finished ? 'finish' : 'colour');
        if (finished) {
          shine.forward(from: 0);
        } else {
          hand = [for (var k = 1; k < left.length; k++) (hand + k) % left.length].firstWhere((k) => left[k] > 0);
        }
      }
      setState(() {});
    } else if (tap && near >= 0) {
      setState(() => hand = near);
    }
  }

  void _line(Offset a, Offset b) {
    final n = ((b - a).distance / 10).ceil().clamp(1, 60);
    for (var i = 1; i <= n; i++) {
      final h = hand;
      _touch(Offset.lerp(a, b, i / n)!);
      // One stroke lays one colour.
      if (hand != h) {
        _last = null;
        return;
      }
    }
  }

  void _set(double z, Offset at, Offset to) {
    final k = z.clamp(1.0, 5.0);
    final o = (at - move) / zoom;
    zoom = k;
    move = to - o * k;
    move = Offset(move.dx.clamp(box.width * (1 - k), 0), move.dy.clamp(box.height * (1 - k), 0));
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now(), k = m.n - left.fold(0, (a, b) => a + b);
    return Scaffold(
        backgroundColor: pal.surface,
        body: SafeArea(
            child: Column(children: [
          Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Row(children: [
                SquareButton(Icons.arrow_back_rounded, tr('Back'), () => Navigator.of(context).pop()),
                const SizedBox(width: 12),
                Expanded(child: Text(tr(m.name), maxLines: 2, style: txt(20, w: 700, h: 1.15))),
                Text('${k * 100 ~/ m.n}%', style: figure(18, c: pal.accent)),
                const SizedBox(width: 12),
                const SoundButton(),
              ])),
          Expanded(
              child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Center(
                      child: AspectRatio(
                          aspectRatio: Mosaic.wide / Mosaic.high,
                          child: LayoutBuilder(builder: (context, b) {
                            box = b.biggest;
                            return Semantics(
                                label: tr(m.name),
                                child: Listener(
                                    onPointerSignal: (e) {
                                      if (e is PointerScrollEvent) {
                                        setState(() => _set(zoom * (e.scrollDelta.dy < 0 ? 1.2 : 1 / 1.2), e.localPosition, e.localPosition));
                                      }
                                    },
                                    child: GestureDetector(
                                        onTapUp: (d) => _touch(d.localPosition, tap: true),
                                        onScaleStart: (d) {
                                          _two = d.pointerCount > 1;
                                          _zoom0 = zoom;
                                          _from = d.localFocalPoint;
                                          _last = _two ? null : d.localFocalPoint;
                                          if (!_two) _touch(d.localFocalPoint);
                                        },
                                        onScaleUpdate: (d) {
                                          if (d.pointerCount > 1) {
                                            if (!_two) {
                                              _two = true;
                                              _zoom0 = zoom / d.scale;
                                              _from = d.localFocalPoint;
                                            }
                                            _last = null;
                                            setState(() => _set(_zoom0 * d.scale, _from, d.localFocalPoint));
                                            _from = d.localFocalPoint;
                                          } else if (!_two && _last != null) {
                                            final a = _last!;
                                            _last = d.localFocalPoint;
                                            _line(a, d.localFocalPoint);
                                          }
                                        },
                                        onScaleEnd: (_) => _save(),
                                        child: ClipRRect(
                                            borderRadius: BorderRadius.circular(12),
                                            child: AnimatedBuilder(
                                                animation: shine,
                                                builder: (_, __) => CustomPaint(
                                                    size: Size.infinite,
                                                    painter: _MosaicPainter(m, laid, finished ? -1 : hand,
                                                        zoom: zoom,
                                                        move: move,
                                                        stamp: stamp,
                                                        shine: shine.isAnimating ? shine.value : -1,
                                                        fresh: {for (final e in fresh.entries) e.key: (now.difference(e.value).inMilliseconds / 420).clamp(0.0, 1.0)})))))));
                          }))))),
          Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              child: finished
                  ? Column(children: [
                      Text(tr('Beautiful! Every stone is in its place.'), textAlign: TextAlign.center, style: txt(18, w: 700)),
                      const SizedBox(height: 10),
                      BigButton('Start this picture again', () => setState(() {
                            laid = List.filled(m.n, false);
                            zoom = 1;
                            move = Offset.zero;
                            stamp++;
                            _count();
                            hand = left.indexWhere((x) => x > 0);
                            changed = true;
                            _save();
                          }), quiet: true),
                    ])
                  : Column(children: [
                      Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
                        for (final (i, c) in m.colours.indexed)
                          Semantics(
                              button: true,
                              selected: i == hand,
                              label: tr('{0} stones', [left[i]]),
                              child: GestureDetector(
                                  onTap: left[i] == 0 ? null : () => setState(() => hand = i),
                                  child: AnimatedContainer(
                                      duration: const Duration(milliseconds: 160),
                                      width: 50,
                                      height: 50,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                          color: left[i] == 0 ? c.withValues(alpha: .25) : c,
                                          borderRadius: BorderRadius.circular(12),
                                          border: Border.all(color: i == hand ? pal.ink : Colors.transparent, width: 3)),
                                      child: ExcludeSemantics(
                                          child: left[i] == 0
                                              ? Icon(Icons.check_rounded, color: pal.ink)
                                              : Text('${left[i]}',
                                                  style: figure(13, c: c.computeLuminance() > .36 ? Colors.black : Colors.white)))))),
                      ]),
                      const SizedBox(height: 8),
                      Text(tr('Choose a stone, then draw over its places. Two fingers make it larger.'),
                          textAlign: TextAlign.center, style: txt(14, c: pal.muted)),
                    ])),
        ])));
  }
}

// ---------------------------------------------------------------- Bingo

void paintSight(Canvas c, Art a, int i, Rect r) {
  const s = 176.0;
  c.save();
  c.clipRRect(RRect.fromRectAndRadius(r, Radius.circular(r.width * .12)));
  c.drawImageRect(a.bingo, Rect.fromLTWH(i % 8 * s + .5, i ~/ 8 * s + .5, s - 1, s - 1), r, Paint()..filterQuality = FilterQuality.medium);
  c.restore();
}

class _Sight extends CustomPainter {
  final Art a;
  final int i;
  const _Sight(this.a, this.i);
  @override
  void paint(Canvas c, Size z) => paintSight(c, a, i, Offset.zero & z);
  @override
  bool shouldRepaint(_Sight o) => o.i != i;
}

class BingoScreen extends StatefulWidget {
  /// A fixed shuffle, for the test pictures.
  final int? seed;
  const BingoScreen({super.key, this.seed});
  @override
  State<BingoScreen> createState() => _BingoScreenState();
}

class _BingoScreenState extends State<BingoScreen> {
  static const _colours = [Color(0xFFD9534A), Color(0xFF2F86C5), Color(0xFF4C9A4A), Color(0xFFB0691B)];
  String where = 'a';
  int players = 2, at = 0;
  List<List<int>> cards = [];
  List<int> hits = [];
  String cheer = '';

  @override
  void initState() {
    super.initState();
    if (widget.seed != null) {
      cards = [for (var i = 0; i < 2; i++) bingoCard('a', math.Random(widget.seed! + i))];
      hits = [0x0F21, 0x18];
      cheer = tr('Bingo! Player {0} has a line.', [1]);
      return;
    }
    final m = _saved('bingo');
    try {
      final c = [for (final l in m['cards'] as List) [for (final v in l as List) v as int]];
      final h = [for (final v in m['hits'] as List) v as int];
      if (c.isNotEmpty && c.length < 5 && c.length == h.length && c.every((l) => l.length == 16 && l.every((i) => i >= 0 && i < sights.length))) {
        cards = c;
        hits = h;
        at = (m['at'] as int).clamp(0, c.length - 1);
        where = m['where'] == 'r' ? 'r' : 'a';
        players = c.length;
      }
    } catch (_) {
      // Nothing saved yet.
    }
  }

  void _save() {
    store.games['bingo'] = cards.isEmpty ? <String, dynamic>{} : {'cards': cards, 'hits': hits, 'at': at, 'where': where};
    unawaited(store.save());
  }

  void _tap(int i) {
    final before = linesOf(hits[at]);
    setState(() {
      hits[at] ^= 1 << i;
      final n = linesOf(hits[at]);
      cheer = hits[at] == 0xFFFF
          ? tr('Everything found! Player {0} wins the whole card.', [at + 1])
          : n > before
              ? tr('Bingo! Player {0} has a line.', [at + 1])
              : n == before ? cheer : '';
    });
    if (hits[at] == 0xFFFF) {
      Sound.play('finish');
    } else if (linesOf(hits[at]) > before) {
      Sound.play('line');
    } else {
      Sound.play('tick', pitch: hits[at] >> i & 1 == 1 ? 1 : .7);
    }
    _save();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
      future: Art.load(),
      initialData: Art.now,
      builder: (context, s) {
        final a = s.data;
        if (a == null) return const Page2('Window Bingo', []);
        if (cards.isEmpty) {
          return Page2('Window Bingo', [
            Text(tr('Look out of the window. When you see something from your card, tap it. Four in a row, down or slanted is Bingo!'), style: txt(17)),
            const Heading('Where are you?'),
            Segments([tr('In a plane'), tr('Car or train')], where == 'a' ? 0 : 1, (i) => setState(() => where = i == 0 ? 'a' : 'r')),
            const Heading('How many play?'),
            Row(children: [
              for (var i = 1; i < 5; i++) ...[
                if (i > 1) const SizedBox(width: 8),
                Expanded(child: BigButton('$i', () => setState(() => players = i), quiet: players != i)),
              ]
            ]),
            const SizedBox(height: 24),
            BigButton('Deal the cards', () {
              final r = math.Random();
              setState(() {
                cards = [for (var i = 0; i < players; i++) bingoCard(where, r)];
                hits = List.filled(players, 0);
                at = 0;
                cheer = '';
              });
              _save();
            }),
          ], action: const SoundButton());
        }
        final win = {for (final l in bingoLines) if (l.every((i) => hits[at] >> i & 1 == 1)) ...l};
        return Page2('Window Bingo', [
          if (cards.length > 1)
            Row(children: [
              for (var i = 0; i < cards.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                    child: Semantics(
                        button: true,
                        selected: i == at,
                        label: tr('Player {0}', [i + 1]),
                        child: Material(
                            color: i == at ? _colours[i] : pal.raised,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                                borderRadius: BorderRadius.circular(14),
                                onTap: () => setState(() => at = i),
                                child: SizedBox(
                                    height: 50,
                                    child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                                      Icon(Icons.person_rounded, color: i == at ? Colors.white : _colours[i]),
                                      const SizedBox(width: 4),
                                      Text('${i + 1}', style: figure(17, c: i == at ? Colors.white : pal.ink)),
                                      if (linesOf(hits[i]) > 0)
                                        Icon(Icons.star_rounded, color: i == at ? Colors.white : _gold),
                                    ])))))),
              ]
            ]),
          const SizedBox(height: 12),
          GridView.count(
              crossAxisCount: 4,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              mainAxisSpacing: 8,
              crossAxisSpacing: 8,
              childAspectRatio: .72,
              children: [
                for (var i = 0; i < 16; i++)
                  Semantics(
                      button: true,
                      selected: hits[at] >> i & 1 == 1,
                      child: GestureDetector(
                          onTap: () => _tap(i),
                          child: Column(children: [
                            Expanded(
                                child: AspectRatio(
                                    aspectRatio: 1,
                                    child: Stack(fit: StackFit.expand, children: [
                                      CustomPaint(painter: _Sight(a, cards[at][i])),
                                      if (hits[at] >> i & 1 == 1)
                                        TweenAnimationBuilder<double>(
                                            key: ValueKey('$at $i'),
                                            tween: Tween(begin: .4, end: 1),
                                            duration: const Duration(milliseconds: 260),
                                            curve: Curves.easeOutBack,
                                            builder: (_, v, child) => Transform.scale(scale: v, child: child),
                                            child: DecoratedBox(
                                                decoration: BoxDecoration(
                                                    borderRadius: BorderRadius.circular(10),
                                                    color: Colors.black.withValues(alpha: .18),
                                                    border: Border.all(color: win.contains(i) ? _gold : _colours[at], width: 5)),
                                                child: Align(
                                                    alignment: Alignment.bottomRight,
                                                    child: Container(
                                                        margin: const EdgeInsets.all(2),
                                                        width: 34,
                                                        height: 34,
                                                        decoration: BoxDecoration(
                                                            shape: BoxShape.circle,
                                                            color: win.contains(i) ? const Color(0xFFB07A17) : _colours[at],
                                                            border: Border.all(color: Colors.white, width: 2.5)),
                                                        child: const Icon(Icons.check_rounded, color: Colors.white, size: 24))))),
                                    ]))),
                            const SizedBox(height: 3),
                            SizedBox(
                                height: 31,
                                child: Text(tr(sights[cards[at][i]].$1),
                                    maxLines: 2, overflow: TextOverflow.ellipsis, textAlign: TextAlign.center, style: txt(12, w: 600, h: 1.2))),
                          ]))),
              ]),
          const SizedBox(height: 8),
          if (cheer.isNotEmpty)
            Text(cheer, textAlign: TextAlign.center, style: txt(20, w: 700, c: pal.accent))
          else
            Text(cards.length > 1 ? tr('Pass the phone to whoever saw something, and tap their number first.') : tr('Tap what you see. Tap again to take it back.'),
                textAlign: TextAlign.center, style: txt(15, c: pal.muted)),
          const SizedBox(height: 16),
          BigButton('New cards', () {
            setState(() => cards = []);
            _save();
          }, quiet: true),
        ], action: const SoundButton());
      });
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
