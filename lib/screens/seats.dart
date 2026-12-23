import 'package:flutter/material.dart';

import '../app.dart';
import '../i18n.dart';
import '../people.dart';
import '../store.dart';
import '../widgets.dart';
import 'lists.dart';

/// How the seats usually stand next to each other in economy class. This is
/// decided by the width of the cabin, so it is nearly the same with every
/// airline; rows, legroom and business class are not, and are not shown.
class Cabin {
  final String name, letters;

  /// Whether the wing is around the middle of the cabin or further back.
  final double wingFrom, wingTo;
  const Cabin(this.name, this.letters, {this.wingFrom = .36, this.wingTo = .62});
}

const cabins = <String, Cabin>{
  'a320': Cabin('Airbus A319, A320, A321', 'ABC DEF'),
  'b737': Cabin('Boeing 737', 'ABC DEF'),
  'b757': Cabin('Boeing 757', 'ABC DEF'),
  'a220': Cabin('Airbus A220', 'AC DEF'),
  'ejet': Cabin('Embraer E170 to E195', 'AC DF'),
  'crj': Cabin('Bombardier CRJ', 'AC DF', wingFrom: .5, wingTo: .75),
  'atr': Cabin('ATR 42 and 72', 'AC DF', wingFrom: .3, wingTo: .5),
  'dash': Cabin('Dash 8', 'AC DF', wingFrom: .3, wingTo: .5),
  'a330': Cabin('Airbus A330, A340', 'AC DEFG HK'),
  'a350': Cabin('Airbus A350', 'ABC DEF GHK'),
  'a380': Cabin('Airbus A380, main deck', 'ABC DEFG HJK'),
  'b767': Cabin('Boeing 767', 'AB DEF HJ'),
  'b777': Cabin('Boeing 777', 'ABC DEFG HJK'),
  'b787': Cabin('Boeing 787', 'ABC DEF GHK'),
  'b747': Cabin('Boeing 747', 'ABC DEFG HJK'),
};

/// The cabin that belongs to an aircraft type code, such as A21N.
String? cabinOf(String type) {
  if (type.length < 3) return null;
  for (final (start, k) in const [
    ('A19N', 'a320'), ('A20N', 'a320'), ('A21N', 'a320'), ('A318', 'a320'), ('A319', 'a320'), ('A320', 'a320'), ('A321', 'a320'),
    ('B73', 'b737'), ('B3', 'b737'), ('B75', 'b757'), ('BCS', 'a220'),
    ('E17', 'ejet'), ('E75', 'ejet'), ('E19', 'ejet'), ('E29', 'ejet'), ('CRJ', 'crj'), ('AT4', 'atr'), ('AT7', 'atr'), ('DH8', 'dash'),
    ('A33', 'a330'), ('A34', 'a330'), ('A35', 'a350'), ('A38', 'a380'),
    ('B76', 'b767'), ('B77', 'b777'), ('B78', 'b787'), ('B74', 'b747'),
  ]) {
    // B3xx are the newer 737 (B37M, B38M, B39M); B350 is a small King Air.
    if (type.startsWith(start) && (start != 'B3' || type.endsWith('M'))) return k;
  }
  return null;
}

enum SeatKind { window, middle, aisle }

SeatKind? seatKind(Cabin c, String letter) {
  final blocks = c.letters.split(' ');
  for (final (i, b) in blocks.indexed) {
    final at = b.indexOf(letter);
    if (at < 0 || letter.length != 1) continue;
    if (i == 0 && at == 0 || i == blocks.length - 1 && at == b.length - 1) return SeatKind.window;
    // Next to an aisle: the end of a block that is not at the wall.
    if (at == 0 && i > 0 || at == b.length - 1 && i < blocks.length - 1) return SeatKind.aisle;
    return SeatKind.middle;
  }
  return null;
}

String seatText(Cabin c, String seat) {
  final m = RegExp(r'^(\d{1,2})([A-Z])$').firstMatch(seat.toUpperCase());
  if (m == null) return '';
  final k = seatKind(c, m[2]!);
  if (k == null) return '';
  final left = c.letters.indexOf(m[2]!) < c.letters.length / 2;
  return switch (k) {
    SeatKind.window => left ? tr('{0}: window, left side', [seat]) : tr('{0}: window, right side', [seat]),
    SeatKind.aisle => tr('{0}: on the aisle', [seat]),
    SeatKind.middle => tr('{0}: in the middle', [seat]),
  };
}

/// Where to sit: the usual cabin of an aircraft, before a seat is chosen.
class SeatScreen extends StatefulWidget {
  final Trip? trip;
  final String type;
  const SeatScreen({super.key, this.trip, this.type = ''});
  @override
  State<SeatScreen> createState() => _SeatScreenState();
}

class _SeatScreenState extends State<SeatScreen> {
  late final seen = widget.type.isNotEmpty
      ? widget.type
      : widget.trip == null ? '' : watcher.of(watcher.asFav(widget.trip!))?.type ?? '';
  late String kind = cabinOf(seen) ?? 'a320';
  final _letter = <String>{};

  Widget _legend(Color c, String s, {bool line = false}) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
            width: 20, height: 20,
            decoration: BoxDecoration(
                color: line ? null : c, borderRadius: BorderRadius.circular(5), border: Border.all(color: line ? pal.edge : c, width: 2))),
        const SizedBox(width: 8),
        Flexible(child: Text(s, style: txt(15))),
      ]);

  @override
  Widget build(BuildContext context) {
    final c = cabins[kind]!;
    final mine = [
      if (widget.trip != null)
        for (final t in store.trips) if (t.together(widget.trip!) && t.seat.isNotEmpty) t
    ];
    _letter
      ..clear()
      ..addAll([for (final t in mine) t.seat[t.seat.length - 1]]);
    return Page2(tr('Where to sit'), [
      Text(
          cabinOf(seen) == null
              ? tr('Choose the aircraft. The airline or booking site shows it beside the flight.')
              : tr('This flight uses a {0} now.', [offline.typeName(seen)]),
          style: txt(16, c: pal.muted)),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 8, children: [
        for (final e in cabins.entries) Chip2(e.value.name, kind == e.key, () => setState(() => kind = e.key)),
      ]),
      const SizedBox(height: 18),
      for (final t in mine)
        if (seatText(c, t.seat) case final s when s.isNotEmpty)
          Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(t.who.isEmpty ? s : '${nameOf(t.who)}, $s', style: txt(18, w: 700, c: pal.accent))),
      Semantics(
          label: tr('Seats next to each other: {0}', [c.letters]),
          child: ExcludeSemantics(
              child: Directionality(
                  textDirection: TextDirection.ltr,
                  child: Center(
                      child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 380),
                          child: AspectRatio(
                              aspectRatio: .62,
                              child: CustomPaint(painter: _CabinPainter(c, {..._letter}, tr('Front'), tr('Wing'), tr('Back'))))))))),
      const SizedBox(height: 12),
      Wrap(spacing: 18, runSpacing: 10, children: [
        _legend(pal.accent, tr('Window')),
        _legend(pal.edge, tr('Aisle')),
        _legend(pal.edge, tr('Middle'), line: true),
      ]),
      Heading(tr('Good to know')),
      for (final s in [
        tr('Over the wing: the smoothest ride, but the wing is in your view.'),
        tr('At the front: quieter, and you are out first. Better with a short change of planes.'),
        tr('At the back: more noise and movement, and the last to leave.'),
        tr('Near an emergency exit: more legroom, but not allowed with children.'),
        tr('The last row and the row before an exit often do not lean back.'),
      ])
        Padding(padding: const EdgeInsets.only(bottom: 8), child: Text('•  $s', style: txt(16))),
      const SizedBox(height: 10),
      Text(
          tr('This is the usual economy cabin of this aircraft, not the exact plan of your airline: row numbers, business class, legroom and exits differ. Exact plans are not free data. Your airline shows its own plan when you choose a seat.'),
          style: txt(14, c: pal.muted)),
      const SizedBox(height: 12),
      BigButton(tr('Exact plans at aerolopa.com'), () => leaveApp(context, 'https://www.aerolopa.com/', 'aerolopa.com'),
          quiet: true, icon: Icons.open_in_new_rounded),
    ]);
  }
}

class _CabinPainter extends CustomPainter {
  final Cabin c;
  final Set<String> mine;
  final String front, wing, back;
  final Color accent = pal.accent, on = pal.onAccent, edge = pal.edge, ink = pal.ink, body = pal.raised, line = pal.line, muted = pal.muted;
  _CabinPainter(this.c, this.mine, this.front, this.wing, this.back);

  void _say(Canvas canvas, String s, Offset at, double size, Color col, {bool bold = true}) {
    final t = TextPainter(
        text: TextSpan(text: s, style: txt(size, w: bold ? 700 : 500, c: col)), textDirection: TextDirection.ltr, maxLines: 1)
      ..layout();
    t.paint(canvas, at - Offset(t.width / 2, t.height / 2));
  }

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width * .62, x0 = (s.width - w) / 2, h = s.height;
    // Wings behind the cabin.
    final a = h * c.wingFrom, b = h * c.wingTo;
    final p = Paint()..color = line;
    for (final side in const [-1.0, 1.0]) {
      final x = side < 0 ? x0 + 4 : x0 + w - 4, far = side < 0 ? 0.0 : s.width;
      canvas.drawPath(
          Path()..moveTo(x, a)..lineTo(far, a + h * .09)..lineTo(far, b + h * .02)..lineTo(x, b)..close(), p);
    }
    final shape = RRect.fromLTRBAndCorners(x0, 0, x0 + w, h,
        topLeft: Radius.elliptical(w / 2, h * .16), topRight: Radius.elliptical(w / 2, h * .16),
        bottomLeft: Radius.elliptical(w / 2, h * .1), bottomRight: Radius.elliptical(w / 2, h * .1));
    canvas.drawRRect(shape, Paint()..color = body);
    canvas.drawRRect(shape, Paint()..color = edge..style = PaintingStyle.stroke..strokeWidth = 2);
    _say(canvas, front, Offset(s.width / 2, h * .055), 13, muted);
    _say(canvas, back, Offset(s.width / 2, h * .962), 13, muted);
    canvas.save();
    canvas.translate(s.width * .075, (a + b) / 2 + h * .03);
    _say(canvas, wing, Offset.zero, 12, muted);
    canvas.restore();
    // One column for each letter and a wider gap for each aisle.
    final columns = c.letters.split('');
    final units = columns.fold(0.0, (n, e) => n + (e == ' ' ? .75 : 1));
    final k = (w - 26) / units, seat = (k * .84).clamp(6.0, 30.0);
    var x = x0 + 13;
    const rows = 12;
    final top = h * .15, step = h * .77 / rows;
    for (final e in columns) {
      if (e == ' ') {
        x += k * .75;
        continue;
      }
      final cx = x + k / 2, kind = seatKind(c, e), own = mine.contains(e);
      _say(canvas, e, Offset(cx, top - h * .028), 14, own ? accent : ink);
      for (var r = 0; r < rows; r++) {
        final q = RRect.fromRectAndRadius(
            Rect.fromCenter(center: Offset(cx, top + step * (r + .5)), width: seat, height: (step * .7).clamp(6.0, seat)),
            Radius.circular(seat * .24));
        if (kind == SeatKind.middle) {
          canvas.drawRRect(q.deflate(1), Paint()..color = edge..style = PaintingStyle.stroke..strokeWidth = 2);
        } else {
          canvas.drawRRect(q, Paint()..color = kind == SeatKind.window ? accent : edge);
        }
      }
      x += k;
    }
  }

  @override
  bool shouldRepaint(_CabinPainter o) => o.c != c || o.accent != accent || o.mine.length != mine.length || o.front != front;
}
