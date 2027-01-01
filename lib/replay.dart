// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'app.dart';
import 'geo.dart';
import 'i18n.dart';
import 'map_view.dart';
import 'ruler.dart';
import 'screens/onboard.dart';
import 'store.dart';

/// One's own flight once more, from the places that were kept on this device.
class Replay {
  final Trip trip;

  /// The line on the map that belongs to it; with another one it is over.
  final MapExtra extra;

  /// Places, and the second at which the plane was there.
  final List<(LatLon, double)> places;

  /// The part of the time that has gone by, 0 to 1.
  double part = 0;
  Replay._(this.trip, this.extra, this.places);

  /// Null when too little is known.
  static Replay? of(Trip t, MapExtra extra) {
    final l = [for (final x in store.ways[t.key] ?? const <List<num>>[]) (LatLon(x[0].toDouble(), x[1].toDouble()), x[2].toDouble())];
    if (l.length < 2) return null;
    final a = offline.airport(t.from), b = offline.airport(t.to);
    // To the airports at the usual speed: nobody wrote those minutes down.
    double sec(LatLon x, LatLon y) => distanceKm(x, y) / 720 * 3600 + 60;
    if (a != null) l.insert(0, (a.at, l.first.$2 - sec(a.at, l.first.$1)));
    if (b != null && (t.landed > 0 || DateTime.now().millisecondsSinceEpoch / 1000 - l.last.$2 > 7200)) l.add((b.at, l.last.$2 + sec(l.last.$1, b.at)));
    return Replay._(t, extra, l);
  }

  static Replay? get on => replay.value != null && identical(replay.value!.extra, mapExtra.value) ? replay.value : null;

  double get whole => places.last.$2 - places.first.$2;
  Duration get gone => Duration(seconds: (whole * part).round());

  (int, double) _at() {
    final s = places.first.$2 + whole * part.clamp(0.0, 1.0);
    var i = 0;
    while (i < places.length - 2 && places[i + 1].$2 <= s) {
      i++;
    }
    final d = places[i + 1].$2 - places[i].$2;
    return (i, d <= 0 ? 0 : ((s - places[i].$2) / d).clamp(0.0, 1.0));
  }

  /// Where the plane is at this moment, its way and its speed.
  Here get now {
    final (i, k) = _at();
    final a = places[i], b = places[i + 1], km = distanceKm(a.$1, b.$1);
    final h = between(a.$1, b.$1, k);
    return Here(h.at, track: km < .1 ? null : bearing(k > .98 ? a.$1 : h.at, b.$1), kmh: km / math.max(1, b.$2 - a.$2) * 3600);
  }

  double get km {
    final (i, k) = _at();
    var n = 0.0;
    for (var j = 0; j < i; j++) {
      n += distanceKm(places[j].$1, places[j + 1].$1);
    }
    return n + distanceKm(places[i].$1, places[i + 1].$1) * k;
  }

  /// The way until now, as one line that may cross the edge of the map.
  List<Offset> get flown {
    final (i, _) = _at();
    final out = <Offset>[];
    void put(LatLon a, LatLon b) {
      for (final p in greatCircle(a, b, steps: (distanceKm(a, b) / 80).ceil().clamp(1, 90))) {
        out.add(out.isEmpty ? p : p.translate((out.last.dx - p.dx).roundToDouble(), 0));
      }
    }

    for (var j = 0; j < i; j++) {
      put(places[j].$1, places[j + 1].$1);
    }
    put(places[i].$1, now.at);
    return out;
  }
}

/// The flight that plays now. It tells everybody at each step.
class _Plays extends ValueNotifier<Replay?> {
  _Plays() : super(null);
  void step() => notifyListeners();
}

final replay = _Plays();

/// Play, stop, and a line to slide along.
class ReplayCard extends StatefulWidget {
  /// Still, for the test pictures.
  static bool still = false;
  const ReplayCard({super.key});
  @override
  State<ReplayCard> createState() => _ReplayCardState();
}

class _ReplayCardState extends State<ReplayCard> with SingleTickerProviderStateMixin {
  late final Ticker _tick = createTicker(_go);
  Duration _last = Duration.zero;

  /// A short flight takes twenty seconds, the longest one minute.
  double get _takes => ((Replay.on?.whole ?? 0) / 3600 * 4 + 16).clamp(20, 60).toDouble();

  @override
  void initState() {
    super.initState();
    if (!ReplayCard.still) _play();
  }

  void _play() {
    final r = Replay.on;
    if (r == null) return;
    if (r.part >= 1) r.part = 0;
    _last = Duration.zero;
    _tick.start();
    setState(() {});
  }

  void _stop() {
    _tick.stop();
    setState(() {});
  }

  void _go(Duration t) {
    final r = Replay.on;
    if (r == null) return _tick.stop();
    if ((t - _last).inMilliseconds < 30) return;
    r.part += math.min(.2, (t - _last).inMicroseconds / 1e6) / _takes;
    _last = t;
    if (r.part >= 1) {
      r.part = 1;
      _stop();
    }
    replay.step();
  }

  @override
  void dispose() {
    _tick.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: replay,
      builder: (context, _) {
        final r = Replay.on;
        if (r == null) return const SizedBox.shrink();
        final on = _tick.isActive, a = offline.airport(r.trip.from), b = offline.airport(r.trip.to);
        return Material(
            color: pal.surface,
            elevation: 12,
            shadowColor: Colors.black,
            borderRadius: BorderRadius.circular(24),
            child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Row(children: [
                    IconButton.filled(
                        style: IconButton.styleFrom(backgroundColor: pal.accent, foregroundColor: pal.onAccent, minimumSize: const Size.square(52)),
                        tooltip: on ? tr('Pause') : tr('Play'),
                        onPressed: on ? _stop : _play,
                        icon: Icon(on ? Icons.pause_rounded : r.part >= 1 ? Icons.replay_rounded : Icons.play_arrow_rounded, size: 30)),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text([if (a != null) a.place, if (b != null) b.place].join(' – '), maxLines: 1, overflow: TextOverflow.ellipsis, style: txt(16, w: 700)),
                      Text(tr('{0} after take-off', [leftText(r.gone)]), maxLines: 1, overflow: TextOverflow.ellipsis, style: txt(14.5, w: 600)),
                      Text('${kmText(r.km)}  ·  ${speedText((r.now.kmh ?? 0) / 1.852)}', maxLines: 1, style: txt(14, w: 600, c: pal.muted)),
                    ])),
                    IconButton(onPressed: () => mapExtra.value = null, tooltip: tr('Close'), icon: Icon(Icons.close_rounded, color: pal.muted)),
                  ]),
                  Slider(
                      value: r.part.clamp(0.0, 1.0),
                      activeColor: pal.accent,
                      inactiveColor: pal.line,
                      semanticFormatterCallback: (_) => leftText(r.gone),
                      onChanged: (v) {
                        if (_tick.isActive) _stop();
                        r.part = v;
                        replay.step();
                      }),
                  Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(tr('The line is where you really were. Dots: nobody heard the plane there.'), style: txt(13, c: pal.muted))),
                ])));
      });
}
