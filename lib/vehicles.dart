// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// The small sign of a kind of line; the metro needs none.
IconData? modeIcon(String mode) => switch (mode) {
      'b' => Icons.directions_bus_rounded,
      't' || 'i' => Icons.train_rounded,
      'x' => Icons.directions_transit_rounded,
      'l' || 'r' => Icons.tram_rounded,
      _ => null,
    };

const _glass = Color(0xFF17324A), _night = Color(0xFF232C35);

/// A colour that glows: very dark ones are lifted a little.
Color seen(Color c) => c.computeLuminance() < .06 ? Color.lerp(c, Colors.white, .35)! : c;

RRect _box(double l, double w, double r) => RRect.fromRectAndRadius(Rect.fromCenter(center: Offset.zero, width: l, height: w), Radius.circular(r));

/// A city bus from the side, 54 long, with its wheels on the origin. [roll]
/// is how far it went, for the wheels.
void paintBus(Canvas c, Color col, double roll, {double size = 1}) {
  final paint = Paint();
  c.save();
  c.scale(size);
  c.drawOval(const Rect.fromLTRB(-29, -3, 29, 4), paint..color = const Color(0x45000000));
  final body = RRect.fromRectAndCorners(const Rect.fromLTRB(-27, -28, 27, -4),
      topLeft: const Radius.circular(5), topRight: const Radius.circular(7), bottomLeft: const Radius.circular(3), bottomRight: const Radius.circular(3));
  c.drawRRect(body.inflate(1.6), paint..color = const Color(0xF0FFFFFF));
  c.drawRRect(body, paint..color = seen(col));
  c.save();
  c.clipRRect(body);
  c.drawRect(const Rect.fromLTRB(-28, -11.5, 28, -9.5), paint..color = Colors.white.withValues(alpha: .85));
  c.drawRect(const Rect.fromLTRB(-28, -28, 28, -25.6), paint..color = Colors.white.withValues(alpha: .35));
  c.restore();
  // Windows, the door, and the large one of the driver.
  for (var i = 0; i < 4; i++) {
    final r = RRect.fromRectAndRadius(Rect.fromLTWH(-24 + i * 9.4, -23, 8, 9.6), const Radius.circular(1.6));
    c.drawRRect(r, paint..color = _glass);
    c.drawPath(Path()..addPolygon([r.outerRect.topLeft + const Offset(1.5, 1), r.outerRect.topLeft + const Offset(4, 1), r.outerRect.bottomLeft + const Offset(1.5, -2)], true), paint..color = const Color(0x55CFE8FF));
  }
  c.drawRRect(RRect.fromLTRBR(14, -23, 19.4, -6, const Radius.circular(1.2)), paint..color = _glass);
  c.drawRect(const Rect.fromLTRB(16.4, -23, 17, -6), paint..color = Colors.white.withValues(alpha: .7));
  c.drawRRect(RRect.fromRectAndCorners(const Rect.fromLTRB(21, -23.6, 27, -13), topRight: const Radius.circular(4)), paint..color = _glass);
  c.drawCircle(const Offset(25.4, -8), 1.7, paint..color = const Color(0xFFFFE27A));
  c.drawRect(const Rect.fromLTRB(-27, -9, -25.4, -6), paint..color = const Color(0xFFE5483A));
  for (final x in const [-16.0, 9.6]) {
    c.drawCircle(Offset(x, -4), 5.6, paint..color = _night);
    c.drawCircle(Offset(x, -4), 2.7, paint..color = const Color(0xFFD5DCE2));
    for (var i = 0; i < 3; i++) {
      final a = roll / 5 + i * 2 * math.pi / 3;
      c.drawLine(Offset(x, -4), Offset(x + math.cos(a) * 2.7, -4 + math.sin(a) * 2.7), paint..color = _night..strokeWidth = 1);
    }
  }
  c.restore();
}

/// One car of a train, seen from above, with its front to the right.
class Car {
  final double long, wide;
  final int kind;
  const Car(this.long, this.wide, this.kind);
}

/// The cars from the first to the last.
List<Car> carsOf(String mode) => switch (mode) {
      // The light train: two long, slim cars.
      'l' => const [Car(35, 12.5, 1), Car(35, 12.5, 2)],
      'r' => const [Car(21, 11, 3), Car(17, 11, 4), Car(21, 11, 4)],
      // The train: an engine and its coaches.
      't' => const [Car(27, 14, 5), Car(22, 13, 6), Car(22, 13, 6), Car(22, 13, 6)],
      // The long-distance train: a long nose at both ends.
      'i' => const [Car(38, 13.5, 8), Car(25, 13.5, 9), Car(25, 13.5, 9), Car(38, 13.5, 10)],
      _ => const [Car(19, 12.5, 0), Car(19, 12.5, 7), Car(19, 12.5, 7)],
    };

void paintCar(Canvas c, Car car, Color line, double size, double light) {
  final l = car.long * size, w = car.wide * size, first = const [0, 1, 3, 5, 8].contains(car.kind), col = seen(line), p = Paint();
  if (first) {
    // The light of the lamps on the track ahead.
    c.drawPath(Path()..moveTo(l * .4, 0)..lineTo(l * .5 + 50 * light, -21 * light)..quadraticBezierTo(l * .5 + 60 * light, 0, l * .5 + 50 * light, 21 * light)..close(),
        Paint()..shader = ui.Gradient.radial(Offset(l * .45, 0), 64 * light, [const Color(0xFFFFF3C4).withValues(alpha: .6), const Color(0x00FFF3C4)]));
  }
  void hull(RRect r, Color fill, {double rim = 1.6}) {
    c.drawRRect(r.shift(const Offset(0, 2)).inflate(1.5), p..color = const Color(0x40000000));
    c.drawRRect(r.inflate(rim), p..color = col);
    c.drawRRect(r, p..color = fill);
  }

  void lamps(double x, double y) {
    for (final s in [-y, y]) {
      c.drawCircle(Offset(x, s), 1.5 * size, p..color = const Color(0xFFFFE27A));
    }
  }

  switch (car.kind) {
    case 1 || 2:
      // A long nose of glass, a roof of dark glass and a stripe of colour.
      final box = Rect.fromCenter(center: Offset.zero, width: l, height: w);
      final front = Radius.elliptical(w * .95, w * .5), back = Radius.circular(w * .16);
      final r = first ? RRect.fromRectAndCorners(box, topRight: front, bottomRight: front, topLeft: back, bottomLeft: back) : RRect.fromRectAndCorners(box, topLeft: front, bottomLeft: front, topRight: back, bottomRight: back);
      hull(r, const Color(0xFFF4F7F9), rim: 1.4);
      c.save();
      c.clipRRect(r);
      c.drawRect(Rect.fromLTRB(-l, -w * .5, l, -w * .34), p..color = col);
      c.drawRect(Rect.fromLTRB(-l, w * .34, l, w * .5), p..color = col);
      final s = first ? 1.0 : -1.0;
      c.drawRect(Rect.fromLTRB(math.min(l * .26 * s, l * .6 * s), -w * .5, math.max(l * .26 * s, l * .6 * s), w * .5), p..color = _night);
      c.restore();
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(-l * .1 * s, 0), width: l * .58, height: w * .26), Radius.circular(w * .13)), p..color = const Color(0xFF9FB4C4));
      if (first) lamps(l * .4, w * .24);
    case 8 || 9 || 10:
      // Deep in colour with a white line, windows on both sides and a pointed nose.
      final box = Rect.fromCenter(center: Offset.zero, width: l, height: w), nose = Radius.elliptical(w * 1.45, w * .5), flat = Radius.circular(w * .12);
      final r = RRect.fromRectAndCorners(box, topRight: car.kind == 8 ? nose : flat, bottomRight: car.kind == 8 ? nose : flat, topLeft: car.kind == 10 ? nose : flat, bottomLeft: car.kind == 10 ? nose : flat);
      hull(r, col, rim: .8);
      c.drawRRect(r, Paint()..style = PaintingStyle.stroke..strokeWidth = 1.3..color = Colors.white.withValues(alpha: .9));
      final s = car.kind == 10 ? -1.0 : 1.0, long = car.kind == 9 ? .84 : .5, mid = car.kind == 9 ? 0.0 : -.2 * s;
      for (final y in [-w * .43, w * .29]) {
        for (var i = 0; i < (car.kind == 9 ? 5 : 4); i++) {
          final n = car.kind == 9 ? 5 : 4;
          c.drawRect(Rect.fromLTWH(l * (mid - long / 2 + i * long / n), y, l * long / n * .72, w * .14), p..color = _glass);
        }
      }
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(l * mid, 0), width: l * long, height: w * .16), Radius.circular(w * .08)), p..color = Colors.white.withValues(alpha: .92));
      if (car.kind != 9) {
        c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(l * .2 * s, 0), width: l * .1, height: w * .52), Radius.circular(w * .16)), p..color = _glass);
        if (first) lamps(l * .39, w * .16);
      }
    case 3 || 4:
      hull(_box(l, w, w * (first ? .4 : .22)), col, rim: .6);
      c.drawRRect(_box(l * .6, w * .62, w * .16), p..color = Colors.white.withValues(alpha: .9));
      if (first) {
        c.drawRRect(RRect.fromLTRBR(l * .32, -w * .34, l * .43, w * .34, Radius.circular(w * .12)), p..color = _glass);
        lamps(l * .47, w * .28);
      } else {
        for (final y in [-w * .2, w * .2]) {
          c.drawLine(Offset(-l * .12, y), Offset(l * .12, -y), p..color = _night..strokeWidth = 1.3 * size);
        }
      }
    case 5:
      // The engine in the colour of the line, with its grilles.
      hull(_box(l, w, w * .3), col, rim: 1);
      c.drawRRect(_box(l, w, w * .3), Paint()..style = PaintingStyle.stroke..strokeWidth = 1.2..color = Colors.white.withValues(alpha: .85));
      for (var i = 0; i < 3; i++) {
        c.drawRRect(RRect.fromLTRBR(l * (-.38 + i * .17), -w * .26, l * (-.28 + i * .17), w * .26, Radius.circular(w * .08)), p..color = _night.withValues(alpha: .7));
      }
      c.drawRRect(RRect.fromLTRBR(l * .2, -w * .38, l * .34, w * .38, Radius.circular(w * .12)), p..color = _glass);
      lamps(l * .44, w * .27);
    case 6:
      // A coach of steel with a row of windows on both sides.
      hull(_box(l, w, w * .16), const Color(0xFFDDE3E8), rim: 1.2);
      for (final y in [-w * .5, w * .32]) {
        for (var i = 0; i < 4; i++) {
          c.drawRect(Rect.fromLTWH(-l * .42 + i * l * .22, y, l * .15, w * .18), p..color = _glass);
        }
      }
      c.drawRect(Rect.fromLTRB(-l * .44, -w * .07, l * .44, w * .07), p..color = col.withValues(alpha: .8));
    default:
      hull(_box(l, w, w * (first ? .46 : .28)), Colors.white);
      c.drawRRect(RRect.fromRectAndRadius(Rect.fromCenter(center: Offset(first ? -l * .1 : 0, 0), width: l * .56, height: w * .5), Radius.circular(w * .2)), p..color = col.withValues(alpha: .85));
      if (first) {
        c.drawRRect(RRect.fromLTRBR(l * .24, -w * .32, l * .4, w * .32, Radius.circular(w * .16)), p..color = _glass);
        lamps(l * .46, w * .3);
      }
  }
}
