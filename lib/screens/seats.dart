// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';

import '../app.dart';
import '../i18n.dart';
import '../people.dart';
import '../seat_plans.dart';
import '../store.dart';
import '../widgets.dart';
import 'lists.dart';

String className(String cls) => switch (cls) {
      'J' => tr('Business'),
      'P' => tr('Premium economy'),
      _ => tr('Economy'),
    };

String seatText(SeatPlan p, String seat) {
  final at = p.find(seat);
  // A usual plan may lack the row, but the letter still tells the side.
  final part = at?.$1 ?? p.sections.last, letter = seat.isEmpty ? '' : seat[seat.length - 1];
  final k = part.kind(letter);
  if (k == null || at == null && p.own) return '';
  return switch (k) {
    SeatKind.window => part.leftSide(letter) ? tr('{0}: window, left side', [seat]) : tr('{0}: window, right side', [seat]),
    SeatKind.aisle => tr('{0}: on the aisle', [seat]),
    SeatKind.middle => tr('{0}: in the middle', [seat]),
  };
}

/// What is good and bad about one seat.
List<String> seatNotes(SeatPlan p, String seat) {
  final at = p.find(seat);
  if (at == null) return const [];
  final (part, row, _) = at;
  final all = p.parts, i = all.indexWhere((e) => e.isSeats && e.cls == part.cls && e.from == part.from);
  final before = i > 0 ? all[i - 1] : null, after = i < all.length - 1 ? all[i + 1] : null;
  final (a, b) = p.wing;
  return [
    if (part.exits.contains(row)) tr('Near an emergency exit: more legroom, but not allowed with children.'),
    if (row == part.from && !part.exits.contains(row)) tr('First row of this part: nobody in front of you, but your bag must go up.'),
    if (row - part.from < 2 && (before?.toilets ?? 0) > 0 || part.to - row < 2 && (after?.toilets ?? 0) > 0)
      tr('Close to a toilet: a short walk, but people wait and doors close.'),
    if (row == part.to || part.exits.contains(row + 1)) tr('This seat may not lean back.'),
    if (row >= a && row <= b) tr('Over the wing: the smoothest ride, but the wing is in your view.'),
  ];
}

/// Where to sit: the cabin from nose to tail.
class SeatScreen extends StatefulWidget {
  final Trip? trip;
  final String type, callsign;
  const SeatScreen({super.key, this.trip, this.type = '', this.callsign = ''});
  @override
  State<SeatScreen> createState() => _SeatScreenState();
}

class _SeatScreenState extends State<SeatScreen> {
  late final callsign = widget.callsign.isNotEmpty ? widget.callsign : widget.trip?.callsign ?? '';
  late final seen = widget.type.isNotEmpty
      ? widget.type
      : widget.trip == null ? '' : watcher.of(watcher.asFav(widget.trip!))?.type ?? '';
  late final found = planFor(seen, callsign);
  late final List<SeatPlan> ours = [
    for (final p in seatPlans)
      if (p.own && callsign.startsWith(p.airline)) p
  ];
  late SeatPlan plan = found ?? (ours.isNotEmpty ? ours.first : seatPlans.firstWhere((p) => !p.own && p.types.contains('A320')));
  late bool more = found == null && ours.isEmpty;

  String _line(SeatPlan p) => offline.airlineOf('${p.airline}1')?.name ?? p.airline;

  Widget _legend(Widget mark, String s) => Row(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(width: 24, height: 24, child: Center(child: mark)),
        const SizedBox(width: 8),
        Flexible(child: Text(s, style: txt(15))),
      ]);
  Widget _box(Color c) => Container(width: 20, height: 20, decoration: BoxDecoration(color: c, borderRadius: BorderRadius.circular(5)));

  Widget _chips(Iterable<SeatPlan> l) => Wrap(spacing: 8, runSpacing: 8, children: [
        for (final p in l) Chip2(p.name, p.id == plan.id, () => setState(() => plan = p)),
      ]);

  void _tell(String seat) {
    final part = plan.find(seat)!.$1, notes = seatNotes(plan, seat);
    showModalBottomSheet<void>(
        context: context,
        backgroundColor: pal.surface,
        isScrollControlled: true,
        builder: (c) => SafeArea(
            child: Padding(
                padding: const EdgeInsets.fromLTRB(24, 22, 24, 26),
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(seatText(plan, seat), style: txt(23, w: 700)),
                  const SizedBox(height: 4),
                  Text(className(part.cls), style: txt(17, w: 700, c: pal.accent)),
                  for (final s in notes) Padding(padding: const EdgeInsets.only(top: 10), child: Text(s, style: txt(17))),
                ]))));
  }

  @override
  Widget build(BuildContext context) {
    final mine = [
      if (widget.trip != null)
        for (final t in store.trips) if (t.together(widget.trip!) && t.seat.isNotEmpty) t
    ];
    final counts = <String, int>{};
    for (final s in plan.sections) {
      counts[s.cls] = (counts[s.cls] ?? 0) + s.seats;
    }
    final exits = {for (final s in plan.sections) ...s.exits};
    final lines = {for (final p in seatPlans) if (p.own) p.airline};
    return Page2(tr('Where to sit'), [
      Text(
          found == null
              ? tr('Choose the aircraft. The airline or booking site shows it beside the flight.')
              : tr('This flight uses a {0} now.', [offline.typeName(seen)]),
          style: txt(16, c: pal.muted)),
      const SizedBox(height: 12),
      if (ours.isNotEmpty) ...[_chips(ours), const SizedBox(height: 10)],
      if (more) ...[
        for (final l in lines)
          if (ours.isEmpty || ours.first.airline != l) ...[
            Text(_line(seatPlans.firstWhere((p) => p.airline == l)), style: txt(15, w: 700, c: pal.muted)),
            const SizedBox(height: 6),
            _chips(seatPlans.where((p) => p.airline == l)),
            const SizedBox(height: 12),
          ],
        Text(tr('Other airlines, the usual cabin'), style: txt(15, w: 700, c: pal.muted)),
        const SizedBox(height: 6),
        _chips(seatPlans.where((p) => !p.own)),
      ] else
        BigButton(tr('Another aircraft'), () => setState(() => more = true), quiet: true, icon: Icons.flight_rounded),
      const SizedBox(height: 18),
      Text(plan.own ? '${_line(plan)}, ${plan.name}' : plan.name, style: txt(22, w: 700, h: 1.2)),
      const SizedBox(height: 4),
      Text([for (final e in counts.entries) '${className(e.key)} ${e.value}'].join('  ·  '), style: txt(16, w: 600)),
      const SizedBox(height: 6),
      Text(
          [
            plan.own
                ? tr('Classes, rows and seat letters of this airline. Toilets and kitchens are drawn about where they are.')
                : tr('The usual cabin of this aircraft. Your airline may have other rows, classes and exits.'),
            if (plan.roughExits) tr('The exit rows are roughly here.'),
            if (plan.gaps) tr('A few rows have fewer seats than drawn.'),
            if (plan.own) tr('Some of its aircraft have another cabin.'),
          ].join(' '),
          style: txt(15, c: pal.muted)),
      const SizedBox(height: 14),
      for (final t in mine)
        if (seatText(plan, t.seat) case final s when s.isNotEmpty)
          Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(t.who.isEmpty ? s : '${nameOf(t.who)}, $s', style: txt(18, w: 700, c: pal.accent))),
      Wrap(spacing: 18, runSpacing: 8, children: [
        for (final k in counts.keys) _legend(_box(cabinColor(k)), className(k)),
        if (mine.isNotEmpty) _legend(_box(pal.ink), tr('Your seat')),
        _legend(const Icon(Icons.exit_to_app_rounded, size: 22, color: exitGreen), tr('Exit')),
        _legend(Icon(Icons.wc_rounded, size: 22, color: pal.ink), tr('Toilet')),
        _legend(Icon(Icons.local_cafe_rounded, size: 20, color: pal.muted), tr('Kitchen')),
      ]),
      const SizedBox(height: 8),
      Text(tr('Tap a seat to know more about it.'), style: txt(15, c: pal.muted)),
      const SizedBox(height: 14),
      Semantics(
          label: [
            for (final s in plan.sections) '${className(s.cls)}, ${tr('rows {0} to {1}', [s.from, s.to])}',
            if (exits.isNotEmpty) '${tr('Exit')}: ${exits.join(', ')}',
          ].join('. '),
          child: ExcludeSemantics(
              child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Center(
                      child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 440),
                          child: LayoutBuilder(builder: (_, box) {
                            final l = CabinLayout(plan, box.maxWidth);
                            return GestureDetector(
                                onTapUp: (d) {
                                  final s = l.seatAt(d.localPosition);
                                  if (s != null) _tell(s);
                                },
                                child: CustomPaint(
                                    size: Size(box.maxWidth, l.height),
                                    painter: _CabinPainter(l, {for (final t in mine) t.seat.toUpperCase()}, tr('Front'), tr('Back'))));
                          })))))),
      Heading(tr('Good to know')),
      for (final s in [
        tr('At the front: quieter, and you are out first. Better with a short change of planes.'),
        tr('At the back: more noise and movement, and the last to leave.'),
        tr('Near an emergency exit: more legroom, but not allowed with children.'),
        tr('The last row and the row before an exit often do not lean back.'),
      ])
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('•  $s', style: txt(16))),
      const SizedBox(height: 10),
      BigButton(tr('Exact plans at aerolopa.com'), () => leaveApp(context, 'https://www.aerolopa.com/', 'aerolopa.com'),
          quiet: true, icon: Icons.open_in_new_rounded),
    ]);
  }
}

const exitGreen = Color(0xFF2FA866);
Color cabinColor(String cls) => switch (cls) {
      'J' => pal.accent,
      'P' => Color.lerp(pal.accent, pal.edge, .55)!,
      _ => pal.edge,
    };

/// Works out where everything is, for drawing and for touching.
class CabinLayout {
  final SeatPlan plan;
  final double width;
  late final double left = width * .1, inner = width * .8;
  late final double seat;
  final seats = <String, Rect>{};
  final rows = <(PlanPart, int, double, double)>[];
  final bands = <(PlanPart, double, double)>[];
  final heads = <(PlanPart, double)>[];

  /// How wide a seat is in each part.
  final sizes = <PlanPart, double>{};
  late final double height, nose, tail;

  CabinLayout(this.plan, this.width) {
    double units(PlanPart p) => p.letters.replaceAll(' ', '').length + ' '.allMatches(p.letters).length * 1.0;
    final widest = plan.sections.map(units).reduce((a, b) => a > b ? a : b);
    seat = ((inner - 16) / widest).clamp(12.0, 42.0);
    nose = width * .3;
    tail = width * .16;
    var y = nose;
    String last = '';
    for (final p in plan.parts) {
      if (!p.isSeats) {
        bands.add((p, y, seat * 1.5));
        y += seat * 1.5 + 4;
        continue;
      }
      heads.add((p, y));
      y += p.cls == last ? 20 : 42;
      last = p.cls;
      final size = p.cls == 'Y' ? seat : (seat * (p.cls == 'J' ? 1.5 : 1.15)).clamp(0.0, (inner - 16) / units(p));
      final deep = p.cls == 'J' ? size * 1.35 : p.cls == 'P' ? size * 1.25 : size * 1.12;
      final at = columns(p, size);
      sizes[p] = size;
      for (var r = p.from; r <= p.to; r++) {
        // A little more room at an exit, as in the real cabin.
        if (p.exits.contains(r)) y += seat * .55;
        for (final e in at.entries) {
          if (p.has(r, e.key)) {
            seats['$r${e.key}'] = Rect.fromCenter(center: Offset(e.value, y + deep / 2), width: size * .86, height: deep * .82);
          }
        }
        rows.add((p, r, y, deep));
        y += deep;
      }
      y += 6;
    }
    height = y + tail;
  }

  /// The blocks at the walls stand at the walls, the others between them.
  Map<String, double> columns(PlanPart p, double size) {
    final blocks = p.letters.split(' '), out = <String, double>{};
    final x0 = left + 8, w = inner - 16;
    final free = w - blocks.fold(0.0, (n, b) => n + b.length * size);
    var x = x0;
    for (final b in blocks) {
      for (final (i, c) in b.split('').indexed) {
        out[c] = x + (i + .5) * size;
      }
      x += b.length * size + free / (blocks.length - 1);
    }
    return out;
  }

  String? seatAt(Offset o) {
    for (final e in seats.entries) {
      if (e.value.inflate(3).contains(o)) return e.key;
    }
    return null;
  }
}

class _CabinPainter extends CustomPainter {
  final CabinLayout l;
  final Set<String> mine;
  final String front, back;
  final Color ink = pal.ink, body = pal.raised, line = pal.line, edge = pal.edge, muted = pal.muted, own = pal.surface;
  _CabinPainter(this.l, this.mine, this.front, this.back);

  void _say(Canvas canvas, String s, Offset at, double size, Color col, {int w = 600}) {
    final t = TextPainter(text: TextSpan(text: s, style: txt(size, w: w, c: col, h: 1)), textDirection: TextDirection.ltr, maxLines: 1)..layout();
    t.paint(canvas, at - Offset(t.width / 2, t.height / 2));
  }

  void _icon(Canvas canvas, IconData i, Offset at, double size, Color col, {bool flip = false}) {
    final t = TextPainter(
        text: TextSpan(text: String.fromCharCode(i.codePoint), style: TextStyle(fontFamily: i.fontFamily, fontSize: size, color: col, height: 1)),
        textDirection: TextDirection.ltr)..layout();
    canvas.save();
    canvas.translate(at.dx, at.dy);
    if (flip) canvas.scale(-1, 1);
    t.paint(canvas, Offset(-t.width / 2, -t.height / 2));
    canvas.restore();
  }

  void _exit(Canvas canvas, double y) {
    final x0 = l.left, x1 = l.left + l.inner;
    final p = Paint()..color = exitGreen;
    for (final x in [x0, x1]) {
      canvas.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, y), width: 6, height: l.seat * .95), const Radius.circular(3)), p);
    }
    _icon(canvas, Icons.exit_to_app_rounded, Offset(x0 / 2 - 1, y), 22, exitGreen, flip: true);
    _icon(canvas, Icons.exit_to_app_rounded, Offset(x1 + x0 / 2 + 1, y), 22, exitGreen);
  }

  @override
  void paint(Canvas canvas, Size s) {
    final x0 = l.left, x1 = l.left + l.inner, h = l.height, mid = s.width / 2;
    // The wing, as far as it fits beside the cabin.
    final (wa, wb) = l.plan.wing;
    final beside = l.rows.where((r) => r.$2 >= wa && r.$2 <= wb);
    if (beside.isNotEmpty) {
      final a = beside.first.$3, b = beside.last.$3 + beside.last.$4;
      for (final side in const [-1, 1]) {
        final x = side < 0 ? x0 + 3 : x1 - 3, far = side < 0 ? 0.0 : s.width;
        canvas.drawPath(Path()..moveTo(x, a)..lineTo(far, a + 26)..lineTo(far, b + 10)..lineTo(x, b)..close(), Paint()..color = line);
      }
    }
    final shape = Path()
      ..moveTo(x0, l.nose)
      ..cubicTo(x0, l.nose * .35, mid - l.inner * .22, 2, mid, 2)
      ..cubicTo(mid + l.inner * .22, 2, x1, l.nose * .35, x1, l.nose)
      ..lineTo(x1, h - l.tail)
      ..cubicTo(x1, h - l.tail * .4, mid + l.inner * .3, h - 2, mid, h - 2)
      ..cubicTo(mid - l.inner * .3, h - 2, x0, h - l.tail * .4, x0, h - l.tail)
      ..close();
    canvas.drawPath(shape, Paint()..color = body);
    canvas.drawPath(shape, Paint()..color = edge..style = PaintingStyle.stroke..strokeWidth = 2);
    _say(canvas, front, Offset(mid, l.nose * .62), 15, muted);
    _say(canvas, back, Offset(mid, h - l.tail * .5), 15, muted);

    for (final (p, y, deep) in l.bands) {
      final c = y + deep / 2;
      if (p.door) _exit(canvas, c);
      void room(double x, IconData i, Color col, double w) {
        canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(x, c), width: w, height: deep * .86), const Radius.circular(6)), Paint()..color = own);
        _icon(canvas, i, Offset(x, c), 21, col);
      }

      final w = l.seat * 1.6 < 34 ? 34.0 : l.seat * 1.6, a = x0 + 10 + w / 2, b = x1 - 10 - w / 2;
      final wide = l.plan.sections.any((s) => s.letters.split(' ').length > 2);
      // Aisles stay free: rooms stand at the walls and, in wide cabins, in the middle.
      final places = [a, b, if (wide) ...[mid - w / 2 - 2, mid + w / 2 + 2]];
      final toilets = p.toilets == 1 && p.galley ? [a] : [for (final (i, x) in places.indexed) if (i < p.toilets) x];
      for (final x in toilets) {
        room(x, Icons.wc_rounded, ink, w);
      }
      if (p.galley) {
        final x = wide && p.toilets > 0 ? mid : p.toilets == 1 ? b : mid;
        room(x, Icons.local_cafe_rounded, muted, w);
      }
    }

    String last = '';
    for (final (p, y) in l.heads) {
      if (p.cls != last) _say(canvas, className(p.cls), Offset(mid, y + 13), 15, ink, w: 700);
      final line = p.cls == last ? y + 9 : y + 31;
      for (final e in l.columns(p, l.sizes[p]!).entries) {
        _say(canvas, e.key, Offset(e.value, line), 13, muted, w: 700);
      }
      last = p.cls;
    }
    for (final (p, r, y, deep) in l.rows) {
      if (p.exits.contains(r)) _exit(canvas, y - l.seat * .1);
      final color = cabinColor(p.cls);
      for (final c in p.letters.replaceAll(' ', '').split('')) {
        final q = l.seats['$r$c'];
        if (q == null) continue;
        final own = mine.contains('$r$c');
        final rr = RRect.fromRectAndRadius(q, Radius.circular(q.width * .22));
        canvas.drawRRect(rr, Paint()..color = own ? ink : color);
        // The back of the seat, so that it is clear which way it looks.
        canvas.drawRRect(
            RRect.fromRectAndRadius(Rect.fromLTRB(q.left + 2, q.bottom - q.height * .2, q.right - 2, q.bottom - 1.5), const Radius.circular(3)),
            Paint()..color = body.withValues(alpha: .45));
        if (own) _icon(canvas, Icons.person_rounded, q.center, q.width * .8, this.own);
      }
      // The number stands in the first aisle.
      final blocks = p.letters.split(' ');
      if (blocks.length > 1) {
        final at = l.columns(p, l.sizes[p]!);
        final a = at[blocks[0][blocks[0].length - 1]]!, b = at[blocks[1][0]]!;
        _say(canvas, '$r', Offset((a + b) / 2, y + deep / 2), 12, muted);
      }
    }
  }

  @override
  bool shouldRepaint(_CabinPainter o) => o.l.plan != l.plan || o.l.width != l.width || o.ink != ink || o.body != body || o.front != front || o.mine.length != mine.length;
}
