// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;
import 'dart:typed_data';

/// Grey values of a picture: width, height and one byte for each point.
typedef Grey = (int, int, Uint8List);

/// A quarter turn to the right.
Grey turnGrey(Grey g) {
  final (w, h, d) = g;
  final o = Uint8List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      o[x * h + (h - 1 - y)] = d[y * w + x];
    }
  }
  return (h, w, o);
}

/// Makes a photo of a paper look like a clean copy: black letters on white.
///
/// Every place is compared with the paper around it. So a shadow, a stain, a
/// marker pen and a coloured light go away, and white letters on a dark bar
/// become black ones. Lines, frames, pictures and the grain of the paper are
/// taken out, and a tilted page is put straight.
Grey cleanGrey(Grey g) {
  final (w, h, v) = g;
  const q = 4;
  final sw = w ~/ q, sh = h ~/ q, long = math.max(w, h), u = long / 2400;
  if (sw < 20 || sh < 20) return g;

  // The paper: the middle value of a wide neighbourhood.
  final small = Uint8List(sw * sh);
  for (var y = 0; y < sh; y++) {
    for (var x = 0; x < sw; x++) {
      var s = 0;
      for (var j = 0; j < q; j++) {
        final p = (y * q + j) * w + x * q;
        s += v[p] + v[p + 1] + v[p + 2] + v[p + 3];
      }
      small[y * sw + x] = s >> 4;
    }
  }
  final paper = _median(small, sw, sh, math.max(3, (13 * u).round()));

  // How much each point differs from it, and how strong the ink is around.
  final a = Uint8List(w * h);
  _wide(paper, sw, sh, w, h, q, (p, bg) => a[p] = (v[p] - bg).abs().round());
  final near = Float32List(sw * sh);
  for (var y = 0; y < sh; y++) {
    for (var x = 0; x < sw; x++) {
      var s = 0;
      for (var j = 0; j < q; j++) {
        final p = (y * q + j) * w + x * q;
        s += a[p] + a[p + 1] + a[p + 2] + a[p + 3];
      }
      near[y * sw + x] = s / 16;
    }
  }
  final r = math.max(2, (6 * u).round()), strong = _mean(_most(near, sw, sh, r), sw, sh, r);
  final sorted = Float32List.fromList(strong)..sort();
  final least = math.max(8.0, sorted[(sorted.length * .75).floor()] * .5);
  for (var i = 0; i < strong.length; i++) {
    strong[i] = math.max(strong[i], least) * 1.25;
  }
  final ink = Uint8List(w * h);
  _wide(strong, sw, sh, w, h, q, (p, m) => ink[p] = ((a[p] / m - .3) / .7 * 255).clamp(0, 255).round());

  // Points that hang together, as runs in every row.
  final from = <int>[], to = <int>[], row = <int>[], up = <int>[];
  int root(int i) {
    while (up[i] != i) {
      i = up[i] = up[up[i]];
    }
    return i;
  }

  var last = 0;
  for (var y = 0; y < h; y++) {
    final first = from.length;
    for (var x = 0; x < w; x++) {
      if (ink[y * w + x] < 64) continue;
      final s = x;
      while (x < w && ink[y * w + x] >= 64) {
        x++;
      }
      from.add(s);
      to.add(x);
      row.add(y);
      up.add(up.length);
    }
    var i = last;
    for (var k = first; k < from.length; k++) {
      while (i < first && to[i] < from[k]) {
        i++;
      }
      for (var n = i; n < first && from[n] <= to[k]; n++) {
        final p = root(n), t = root(k);
        if (p != t) up[math.max(p, t)] = math.min(p, t);
      }
    }
    last = first;
  }
  final n = from.length, x0 = List.filled(n, w), x1 = List.filled(n, 0), y0 = List.filled(n, h), y1 = List.filled(n, 0), size = List.filled(n, 0);
  for (var i = 0; i < n; i++) {
    final k = root(i);
    x0[k] = math.min(x0[k], from[i]);
    x1[k] = math.max(x1[k], to[i]);
    y0[k] = math.min(y0[k], row[i]);
    y1[k] = math.max(y1[k], row[i] + 1);
    size[k] += to[i] - from[i];
  }
  bool letter(int k) {
    final b = x1[k] - x0[k], t = y1[k] - y0[k];
    return size[k] >= 9 * u * u && b <= w / 9 && t <= h / 12 && !(b > 50 * u && t < b / 9) && !(t > 70 * u && b < t / 9);
  }

  final out = Uint8List(w * h)..fillRange(0, w * h, 255);
  final feet = <(double, double)>[];
  for (var i = 0; i < n; i++) {
    final k = root(i);
    if (!letter(k)) continue;
    for (var y = math.max(0, row[i] - 1); y <= math.min(h - 1, row[i] + 1); y++) {
      for (var x = math.max(0, from[i] - 1); x < math.min(w, to[i] + 1); x++) {
        out[y * w + x] = 255 - ink[y * w + x];
      }
    }
    final t = y1[k] - y0[k], b = x1[k] - x0[k];
    if (i == k && t > 11 * u && t < 60 * u && b < 80 * u && b > 4 * u) feet.add(((x0[k] + x1[k]) / 2, y1[k].toDouble()));
  }
  final tilt = _tilt(feet, 4 * u);
  return tilt.abs() < .3 ? (w, h, out) : _straight((w, h, out), tilt);
}

/// Goes over all points of the large picture with the value between the four
/// nearest ones of the small picture.
void _wide(List<num> s, int sw, int sh, int w, int h, int q, void Function(int p, double v) put) {
  for (var y = 0; y < h; y++) {
    final fy = ((y + .5) / q - .5).clamp(0.0, sh - 1.0), a = fy.floor(), b = math.min(sh - 1, a + 1), ky = fy - a;
    for (var x = 0; x < w; x++) {
      final fx = ((x + .5) / q - .5).clamp(0.0, sw - 1.0), c = fx.floor(), d = math.min(sw - 1, c + 1), kx = fx - c;
      final t = s[a * sw + c] * (1 - kx) + s[a * sw + d] * kx, z = s[b * sw + c] * (1 - kx) + s[b * sw + d] * kx;
      put(y * w + x, t * (1 - ky) + z * ky);
    }
  }
}

/// The middle value within [r] points. The counts move along with the window.
Uint8List _median(Uint8List s, int w, int h, int r) {
  final out = Uint8List(w * h), half = (2 * r + 1) * (2 * r + 1) ~/ 2;
  for (var y = 0; y < h; y++) {
    final count = Int32List(256);
    final rows = [for (var j = -r; j <= r; j++) (y + j).clamp(0, h - 1) * w];
    for (final p in rows) {
      for (var i = -r; i <= r; i++) {
        count[s[p + i.clamp(0, w - 1)]]++;
      }
    }
    var mid = 0, below = 0;
    for (var x = 0; x < w; x++) {
      if (x > 0) {
        final gone = math.max(0, x - 1 - r), come = math.min(w - 1, x + r);
        for (final p in rows) {
          final a = s[p + gone], b = s[p + come];
          count[a]--;
          if (a < mid) below--;
          count[b]++;
          if (b < mid) below++;
        }
      }
      while (below > half) {
        below -= count[--mid];
      }
      while (below + count[mid] <= half) {
        below += count[mid++];
      }
      out[y * w + x] = mid;
    }
  }
  return out;
}

Float32List _most(Float32List s, int w, int h, int r) {
  final a = Float32List(w * h), b = Float32List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var m = 0.0;
      for (var i = math.max(0, x - r); i <= math.min(w - 1, x + r); i++) {
        m = math.max(m, s[y * w + i]);
      }
      a[y * w + x] = m;
    }
  }
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var m = 0.0;
      for (var i = math.max(0, y - r); i <= math.min(h - 1, y + r); i++) {
        m = math.max(m, a[i * w + x]);
      }
      b[y * w + x] = m;
    }
  }
  return b;
}

Float32List _mean(Float32List s, int w, int h, int r) {
  final a = Float32List(w * h), b = Float32List(w * h);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var m = 0.0;
      for (var i = -r; i <= r; i++) {
        m += s[y * w + (x + i).clamp(0, w - 1)];
      }
      a[y * w + x] = m / (2 * r + 1);
    }
  }
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      var m = 0.0;
      for (var i = -r; i <= r; i++) {
        m += a[(y + i).clamp(0, h - 1) * w + x];
      }
      b[y * w + x] = m / (2 * r + 1);
    }
  }
  return b;
}

/// By how many degrees the lines go down to the right. When the page is
/// straight, the feet of the letters stand in few rows.
double _tilt(List<(double, double)> feet, double step) {
  if (feet.length < 60) return 0;
  double order(double deg) {
    final k = math.tan(deg * math.pi / 180), rows = <int, int>{};
    for (final (x, y) in feet) {
      final r = ((y - x * k) / step).floor();
      rows[r] = (rows[r] ?? 0) + 1;
    }
    return rows.values.fold(0.0, (s, n) => s + n * n);
  }

  var best = 0.0, most = order(0) * 1.03;
  for (var d = -15.0; d <= 15; d += .5) {
    final o = order(d);
    if (o > most) (best, most) = (d, o);
  }
  for (var d = best - .4; d <= best + .41; d += .1) {
    final o = order(d);
    if (o > most) (best, most) = (d, o);
  }
  return best;
}

Grey _straight(Grey g, double deg) {
  final (w, h, d) = g;
  final a = deg * math.pi / 180, c = math.cos(a), s = math.sin(a);
  final nw = (w * c + h * s.abs()).ceil(), nh = (h * c + w * s.abs()).ceil(), o = Uint8List(nw * nh);
  for (var y = 0; y < nh; y++) {
    for (var x = 0; x < nw; x++) {
      final dx = x - nw / 2, dy = y - nh / 2, fx = dx * c - dy * s + w / 2, fy = dx * s + dy * c + h / 2;
      final i = fx.floor(), j = fy.floor();
      if (i < 0 || j < 0 || i >= w - 1 || j >= h - 1) {
        o[y * nw + x] = 255;
        continue;
      }
      final kx = fx - i, ky = fy - j, p = j * w + i;
      o[y * nw + x] = ((d[p] * (1 - kx) + d[p + 1] * kx) * (1 - ky) + (d[p + w] * (1 - kx) + d[p + w + 1] * kx) * ky).round();
    }
  }
  return (nw, nh, o);
}
