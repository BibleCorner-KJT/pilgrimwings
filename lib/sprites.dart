// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'offline.dart';

/// All aircraft outlines drawn once onto one picture. The graphics chip can
/// then stamp hundreds of planes in a single step, instead of working out
/// every outline again ten times a second.
class Sprites {
  final ui.Image image;
  final double scale, cell;
  final int _cols;
  final Map<String, int> _at;
  Sprites._(this.image, this.scale, this.cell, this._cols, this._at);

  static Future<Sprites> make(
      Map<String, PlaneShape> shapes, double scale, ui.Color? halo) async {
    final list = shapes.values.toList();
    final biggest = list.fold(0.0, (m, s) => math.max(m, s.size));
    final cell = ((biggest + 5) * scale).ceilToDouble();
    final cols = math.sqrt(list.length).ceil();
    final rows = (list.length / cols).ceil();
    final rec = ui.PictureRecorder(), c = ui.Canvas(rec);
    final at = <String, int>{};
    final fill = ui.Paint()..color = const ui.Color(0xFFFFFFFF);
    for (var i = 0; i < list.length; i++) {
      at[list[i].id] = i;
      c.save();
      c.translate((i % cols + .5) * cell, (i ~/ cols + .5) * cell);
      c.scale(scale);
      if (halo != null) {
        c.drawPath(
            list[i].path,
            ui.Paint()
              ..color = halo
              ..style = ui.PaintingStyle.stroke
              ..strokeJoin = ui.StrokeJoin.round
              ..strokeWidth = 1.7);
      }
      c.drawPath(list[i].path, fill);
      c.restore();
    }
    final pic = rec.endRecording();
    final img = await pic.toImage((cols * cell).ceil(), (rows * cell).ceil());
    pic.dispose();
    return Sprites._(img, scale, cell, cols, at);
  }

  void draw(ui.Canvas canvas, List<Stamp> stamps) {
    if (stamps.isEmpty) return;
    final n = stamps.length;
    final t = Float32List(n * 4), r = Float32List(n * 4), col = Int32List(n);
    for (var i = 0; i < n; i++) {
      final s = stamps[i], k = _at[s.shape] ?? 0, z = s.scale / scale;
      final cos = math.cos(s.turn) * z, sin = math.sin(s.turn) * z, h = cell / 2;
      t[i * 4] = cos;
      t[i * 4 + 1] = sin;
      t[i * 4 + 2] = s.at.dx - cos * h + sin * h;
      t[i * 4 + 3] = s.at.dy - sin * h - cos * h;
      final x = (k % _cols) * cell, y = (k ~/ _cols) * cell;
      r[i * 4] = x;
      r[i * 4 + 1] = y;
      r[i * 4 + 2] = x + cell;
      r[i * 4 + 3] = y + cell;
      col[i] = s.color;
    }
    canvas.drawRawAtlas(image, t, r, col, ui.BlendMode.modulate, null,
        ui.Paint()..filterQuality = ui.FilterQuality.low);
  }

  void dispose() => image.dispose();
}

class Stamp {
  final String shape;
  final ui.Offset at;
  final double turn, scale;
  final int color;
  const Stamp(this.shape, this.at, this.turn, this.scale, this.color);
}
