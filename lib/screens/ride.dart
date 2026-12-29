// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:io' show Platform;
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../geo.dart';
import '../i18n.dart';
import '../metro.dart';
import '../ride.dart';
import '../store.dart';
import '../vehicles.dart';
import '../widgets.dart';
import 'metro.dart';
import 'metro_map.dart';

/// Just the map, the way as a little film, or somebody on the way right now.
enum RideMode { map, film, live }

/// The map over the whole screen, with the train that shows the way.
class RidePage extends StatefulWidget {
  final MetroPlan plan;
  final RideMode start;

  /// For the test pictures: how many seconds of the film are over.
  final double? still;
  const RidePage(this.plan, {super.key, this.start = RideMode.map, this.still});
  @override
  State<RidePage> createState() => _RidePageState();
}

class _RidePageState extends State<RidePage> with WidgetsBindingObserver {
  final map = GlobalKey<MetroMapState>(), card = GlobalKey();
  final show = RideShow();
  late RideMode mode = widget.start;
  Ride? ride;
  double t = 0;
  bool playing = true, gps = false, _asking = false;
  String note = '';
  Company? company;
  Timer? _clock;
  int _step = -1, _warned = -1;

  MetroPlan get plan => widget.plan;
  MetroCity get c => plan.city;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    show.tick = _tick;
    plan.addListener(_planned);
    _begin();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    plan.removeListener(_planned);
    _clock?.cancel();
    if (gps) Native.locateStop();
    show.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    // The satellite receiver rests while the app is not on the screen.
    if (gps && s == AppLifecycleState.paused) Native.locateStop();
    if (s == AppLifecycleState.resumed && mounted) _second();
  }

  void _planned() => setState(() {
        if (plan.way == null) mode = RideMode.map;
        _begin();
      });

  void _begin() {
    final w = plan.way;
    ride = w == null ? null : Ride(c, w);
    if (w == null) mode = RideMode.map;
    t = widget.still ?? 0;
    playing = widget.still == null;
    _step = _warned = -1;
    show.follow = mode != RideMode.map;
    company = mode == RideMode.live ? Company(ride!, DateTime.now()) : null;
    if (mode == RideMode.live && Platform.isAndroid && !gps && widget.still == null) _locate();
    _clock ??= mode == RideMode.live || gps ? Timer.periodic(const Duration(seconds: 2), (_) => _second()) : null;
    _place();
  }

  void _turn(RideMode m) => setState(() {
        mode = m;
        _begin();
        if (m == RideMode.map) map.currentState?.fit();
      });

  void _place() {
    final r = ride, q = company;
    show.moving = mode == RideMode.film && playing || (q?.rolling ?? false);
    show.spot = r == null || mode == RideMode.map
        ? null
        : q == null
            ? r.at(t)
            : RideSpot(q.leg, q.u, q.arrived ? Doing.arrived : q.leg > 0 && !q.rolling && !q.walking ? Doing.change : Doing.ride);
  }

  void _tick(double dt) {
    if (mode == RideMode.film && playing && ride != null) {
      t = math.min(ride!.length, t + dt * filmPace[store.filmSpeed]);
      if (t >= ride!.length) playing = false;
      final s = _steps.lastIndexWhere((x) => t >= x.$1 - .001);
      if (s != _step || !playing) setState(() => _step = s);
      _bar.value = t;
    } else if (company case final q? when q.rolling) {
      final was = q.left;
      q.tick(DateTime.now());
      if (q.left != was) setState(() {});
      _bar.value = q.u;
      _warn(q);
    }
    _place();
  }

  final _bar = ValueNotifier(0.0);

  /// The phone trembles once, one station before one gets out.
  void _warn(Company q) {
    if (q.walking || q.left != 1 || _warned == q.leg) return;
    _warned = q.leg;
    HapticFeedback.heavyImpact();
  }

  void _second() {
    if (!mounted) return;
    if (gps) _locate();
    if (company != null) setState(_place);
  }

  /// The position is only compared with the stations in the app. It is not
  /// saved and not sent to anybody.
  Future<void> _locate() async {
    if (_asking) return;
    if (!gps) setState(() => gps = true);
    _clock ??= Timer.periodic(const Duration(seconds: 2), (_) => _second());
    _asking = true;
    try {
      final l = await Native.locate();
      if (!mounted) return;
      if (l == null || l.length > 5 && l[5] > 25) {
        note = company?.rolling ?? false ? tr('No satellites here, as usual under the ground. Your place is worked out from the time.') : tr('Looking for satellites. Under the open sky it goes faster.');
        if (l != null) show.me = null;
      } else {
        final p = LatLon(l[0], l[1]), first = show.me == null;
        show.me = p;
        note = distanceKm(p, c.at) > 90 ? tr('You are not in this city now.') : '';
        final q = company;
        if (q != null) {
          if (note.isEmpty && !q.fix(p, DateTime.now())) note = _nearest(p);
          _warn(q);
        } else if (note.isEmpty) {
          note = _nearest(p);
          if (first) map.currentState?.goTo(p);
        }
      }
    } catch (e) {
      gps = false;
      show.me = null;
      note = e == 'off' ? tr('Location is switched off on this phone.') : tr('No permission for the location.');
      if (company != null) note += ' ${tr('The app goes by the time instead.')}';
    } finally {
      _asking = false;
    }
    if (mounted) setState(_place);
    show.changed();
  }

  int? _close(LatLon p) => c.near(p, km: 5).firstOrNull;
  String _nearest(LatLon p) {
    final i = _close(p);
    return i == null ? tr('No station is near you.') : tr('Your nearest station: {0}, {1}', [c.stops[i].label, distText(distanceKm(p, c.stops[i].at))]);
  }

  void _stopGps() => setState(() {
        gps = false;
        note = '';
        show.me = null;
        Native.locateStop();
        show.changed();
      });

  // ------------------------------------------------------------- the film

  /// Every step begins at a moment of the film: a ride, a walk or a change.
  List<(double, int, bool)> get _steps => [
        for (final (i, (from, run, rest)) in ride!.times.indexed) ...[
          (from, i, false),
          if (rest > 0 && ride!.leg(i).line != null && ride!.leg(i + 1).line != null) (from + run, i, true),
        ]
      ];

  void _jump(int by) {
    final l = _steps, now = l.lastIndexWhere((x) => t >= x.$1 - .001);
    // Back goes to the beginning of this step first.
    final to = by < 0 && t - l[now].$1 > 1.2 ? now : (now + by).clamp(0, l.length - 1);
    setState(() {
      t = l[to].$1;
      _step = to;
      show.follow = true;
      _place();
    });
    _bar.value = t;
  }

  Widget _round(IconData i, String label, VoidCallback? tap, {bool big = false}) => Semantics(
      button: true,
      label: label,
      child: Tooltip(
          message: label,
          child: Material(
              color: big ? pal.accent : pal.raised,
              shape: const CircleBorder(),
              child: InkWell(
                  customBorder: const CircleBorder(),
                  onTap: tap,
                  child: SizedBox.square(dimension: big ? 62 : 50, child: Icon(i, size: big ? 36 : 26, color: big ? pal.onAccent : tap == null ? pal.line : pal.ink))))));

  Widget _title(String s) => Text(s, style: txt(20, w: 750, h: 1.2));
  Widget _small(String s) => Text(s, style: txt(15, c: pal.muted));

  String _direction(MetroLeg l) =>
      l.ring ? tr('The ring line. The next station must be {0}', [c.stops[l.towards].full]) : tr('Direction {0}', [c.stops[l.towards].full]);

  Widget _onTrain(MetroLeg l, int leg, {String? text}) => Column(key: ValueKey('r$leg'), crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          LineBadge(l.line!, size: 19),
          const SizedBox(width: 12),
          Expanded(child: Text(_direction(l), maxLines: 2, overflow: TextOverflow.ellipsis, style: txt(16, w: 650, h: 1.2))),
        ]),
        const SizedBox(height: 10),
        _title(text ?? tr('Get out at {0}', [c.stops[l.stops.last].full])),
        const SizedBox(height: 10),
        ValueListenableBuilder(
            valueListenable: _bar,
            builder: (_, __, ___) => SizedBox(
                height: 26,
                width: double.infinity,
                child: CustomPaint(painter: _Pearls(l.stops.length, show.spot?.leg == leg ? show.spot!.u : 0, Color(l.line!.colour), pal.line, pal.surface, pal.ink, Directionality.of(context), l.line!.mode)))),
        _small('${_count(l)}, ${minutesText(l.minutes)}'),
      ]);

  static bool _bus(MetroLeg l) => l.line?.mode == 'b';
  static String _count(MetroLeg l) => l.stops.length == 2 ? tr(_bus(l) ? '1 stop' : '1 station') : tr(_bus(l) ? '{0} stops' : '{0} stations', [l.stops.length - 1]);

  Widget _onFoot(MetroLeg l, int leg) => Row(key: ValueKey('w$leg'), children: [
        Container(width: 48, height: 48, decoration: BoxDecoration(color: pal.accent, shape: BoxShape.circle), child: Icon(Icons.directions_walk_rounded, color: pal.onAccent, size: 28)),
        const SizedBox(width: 14),
        Expanded(child: _title(tr('Walk to {0}, {1}', [c.stops[l.stops.last].full, minutesText(l.minutes)]))),
      ]);

  /// The close-up of a change: out of this train, into that one.
  Widget _changing(int leg) {
    final a = ride!.leg(leg), b = ride!.leg(leg + 1);
    return Column(key: ValueKey('c$leg'), crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Flexible(child: Opacity(opacity: .6, child: LineBadge(a.line!, size: 19))),
        const SizedBox(width: 6),
        const _Chevrons(),
        const SizedBox(width: 6),
        Flexible(child: LineBadge(b.line!, size: 24)),
      ]),
      const SizedBox(height: 12),
      _title(tr('Change at {0}', [c.stops[a.stops.last].full])),
      const SizedBox(height: 6),
      Text(_direction(b), style: txt(17, w: 700, c: pal.accent, h: 1.25)),
    ]);
  }

  Widget _there() => Row(key: const ValueKey('end'), children: [
        Icon(Icons.place_rounded, color: pal.accent, size: 44),
        const SizedBox(width: 12),
        Expanded(child: _title(tr('You are there: {0}', [c.stops[ride!.way.legs.last.stops.last].full]))),
      ]);

  Widget _film() {
    final s = show.spot!, end = s.doing == Doing.arrived, l = ride!.leg(s.leg);
    final steps = _steps, now = steps.lastIndexWhere((x) => t >= x.$1 - .001);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Row(children: [
        Expanded(child: _small(tr('Step {0} of {1}', [now + 1, steps.length]))),
        _small(minutesText(ride!.way.minutes)),
      ]),
      const SizedBox(height: 8),
      _swap(end ? _there() : steps[now].$3 ? _changing(s.leg) : l.line == null ? _onFoot(l, s.leg) : _onTrain(l, s.leg)),
      const SizedBox(height: 8),
      Row(mainAxisAlignment: MainAxisAlignment.center, children: [
        _round(Icons.skip_previous_rounded, tr('Step back'), () => _jump(-1)),
        const SizedBox(width: 18),
        _round(end ? Icons.replay_rounded : playing ? Icons.pause_rounded : Icons.play_arrow_rounded, end ? tr('Again') : playing ? tr('Pause') : tr('Play'), () => setState(() {
              if (end) t = 0;
              playing = end || !playing;
              show.follow = true;
              _place();
            }), big: true),
        const SizedBox(width: 18),
        _round(Icons.skip_next_rounded, tr('Next step'), now >= steps.length - 1 ? null : () => _jump(1)),
      ]),
      const SizedBox(height: 12),
      Segments(const ['Slow', 'Normal speed', 'Fast'], store.filmSpeed, (i) => setState(() => store.change(() => store.filmSpeed = i))),
    ]);
  }

  Widget _swap(Widget w) => AnimatedSwitcher(
      duration: const Duration(milliseconds: 350),
      switchInCurve: Curves.easeOutCubic,
      layoutBuilder: (now, old) => Stack(alignment: Alignment.topLeft, children: [...old, if (now != null) now]),
      transitionBuilder: (x, a) => FadeTransition(opacity: a, child: SlideTransition(position: Tween(begin: const Offset(.08, 0), end: Offset.zero).animate(a), child: x)),
      child: KeyedSubtree(key: w.key, child: SizedBox(width: double.infinity, child: w)));

  // ------------------------------------------------------------ real life

  Widget _live() {
    final q = company!, now = DateTime.now(), l = ride!.leg(q.leg), out = c.stops[l.stops.last].full;
    final last = q.leg == ride!.way.legs.length - 1;
    void act(void Function(DateTime) f) => setState(() {
          f(DateTime.now());
          show.follow = true;
          _place();
        });
    final then = last || ride!.leg(q.leg + 1).line == null ? '' : tr('then change to {0}', [ride!.leg(q.leg + 1).line!.spoken]);
    final Widget say;
    final List<Widget> keys;
    if (q.arrived) {
      say = _there();
      keys = [BigButton('Close', () => Navigator.of(context).pop())];
    } else if (q.walking) {
      say = _onFoot(l, q.leg);
      keys = [BigButton('I am there', () => act(q.out))];
    } else if (!q.rolling) {
      say = q.leg > 0 && ride!.leg(q.leg - 1).line != null ? _changing(q.leg - 1) : _onTrain(l, q.leg, text: tr('Get on at {0}', [c.stops[l.stops.first].full]));
      keys = [BigButton(_bus(l) ? 'My bus leaves now' : 'My train leaves now', () => act(q.leave), icon: Icons.play_arrow_rounded)];
    } else {
      final n = q.left;
      say = _onTrain(l, q.leg,
          text: [
            n <= 1 ? tr(_bus(l) ? 'Get out at the next stop: {0}' : 'Get out at the next station: {0}', [out]) : tr(_bus(l) ? '{0} more stops, get out at {1}' : '{0} more stations, get out at {1}', [n, out]),
            if (then.isNotEmpty) then,
          ].join(', '));
      keys = [
        BigButton(q.next >= l.stops.length - 1 ? tr('I got out at {0}', [c.stops[l.stops.last].label]) : tr('I am at {0} now', [c.stops[l.stops[q.next]].label]), () => act(q.here), quiet: n > 1, icon: Icons.check_rounded)
      ];
    }
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (!q.arrived)
        Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(children: [
              Icon(q.rolling && !q.estimated(now) ? Icons.satellite_alt_rounded : Icons.schedule_rounded, size: 17, color: pal.muted),
              const SizedBox(width: 7),
              Expanded(child: _small(!q.rolling ? tr(q.walking ? 'You begin on foot' : _bus(l) ? 'Waiting for your bus' : 'Waiting for your train') : q.estimated(now) ? tr('Worked out from the time') : tr('From the satellites'))),
            ])),
      _swap(say),
      const SizedBox(height: 12),
      ...keys,
    ]);
  }

  // -------------------------------------------------------------- the map

  Widget _plain() {
    final way = plan.way, near = show.me == null || distanceKm(show.me!, c.at) > 90 ? null : _close(show.me!);
    return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (way == null)
        _small(tr('Tap two stations, one for the beginning and one for the end.'))
      else ...[
        Text('${minutesText(way.minutes)}, ${way.rides == 0 ? tr('on foot') : way.changes == 0 ? tr('no change') : way.changes == 1 ? tr('1 change') : tr('{0} changes', [way.changes])}', style: txt(19, w: 750)),
        if (way.rides > 0) ...[const SizedBox(height: 4), Text(sayWay(c, way), maxLines: 3, overflow: TextOverflow.ellipsis, style: txt(16, w: 600, h: 1.25))],
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: BigButton('Watch', () => _turn(RideMode.film), icon: Icons.play_arrow_rounded)),
          const SizedBox(width: 10),
          Expanded(child: BigButton('Go with me', () => _turn(RideMode.live), quiet: true, icon: Icons.near_me_rounded)),
        ]),
      ],
      if (near != null && near != plan.from && plan.fromPort == null && plan.fromSpot == null) ...[
        const SizedBox(height: 10),
        BigButton(tr('Begin at {0}', [c.stops[near].label]), () => plan.set(true, stop: near), quiet: true),
      ],
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context), pad = MediaQuery.paddingOf(context), wide = size.width > size.height * 1.15 && size.width > 640;
    // The map keeps the train out of the way of the card.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final b = card.currentContext?.size;
      if (!mounted || b == null) return;
      final to = wide ? EdgeInsets.only(left: b.width + 24) : EdgeInsets.only(top: pad.top + 64, bottom: b.height + pad.bottom + 14);
      if (to != show.inset) {
        final first = show.inset == EdgeInsets.zero;
        show.inset = to;
        if (first) map.currentState?.fit();
        show.changed();
      }
    });
    final ends = plan.way == null ? tr(c.name) : '${c.stops[plan.way!.legs.first.stops.first].label}  →  ${c.stops[plan.way!.legs.last.stops.last].label}';
    final panel = Container(
        key: card,
        width: wide ? 360 : double.infinity,
        constraints: BoxConstraints(maxHeight: size.height * (wide ? .9 : .56)),
        margin: EdgeInsets.fromLTRB(12 + pad.left, 0, wide ? 0 : 12 + pad.right, 10 + pad.bottom),
        decoration: BoxDecoration(
            color: pal.surface.withValues(alpha: .96),
            borderRadius: BorderRadius.circular(26),
            border: Border.all(color: pal.line),
            boxShadow: const [BoxShadow(color: Color(0x40000000), blurRadius: 22, offset: Offset(0, 6))]),
        child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
            child: AnimatedSize(
                duration: const Duration(milliseconds: 220),
                alignment: Alignment.topCenter,
                child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  switch (mode) { RideMode.film => _film(), RideMode.live => _live(), _ => _plain() },
                  if (note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 10), child: Text(note, style: txt(14.5, w: 600, c: pal.muted))),
                ]))));
    return Scaffold(
        backgroundColor: pal.raised,
        body: SizedBox.expand(
            child: Stack(fit: StackFit.expand, children: [
          MetroMap(c, key: map, way: plan.way, from: plan.starts.firstOrNull, to: plan.goals.firstOrNull, show: show, onStop: mode == RideMode.live ? null : (s) => stationSheet(context, plan, s)),
          PositionedDirectional(
              start: 12,
              end: 12,
              top: pad.top + 10,
              child: Row(children: [
                SquareButton(Icons.arrow_back_rounded, tr('Back'), () => mode == RideMode.map || widget.start == mode ? Navigator.of(context).pop() : _turn(RideMode.map)),
                const SizedBox(width: 10),
                Expanded(
                    child: Align(alignment: AlignmentDirectional.centerStart, child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                        decoration: BoxDecoration(color: pal.surface.withValues(alpha: .88), borderRadius: BorderRadius.circular(18)),
                        child: Text(ends, maxLines: 2, overflow: TextOverflow.ellipsis, textDirection: TextDirection.ltr, style: txt(15, w: 700))))),
                const SizedBox(width: 10),
                Column(children: [
                  if (Platform.isAndroid) SquareButton(gps ? Icons.my_location_rounded : Icons.location_searching_rounded, gps ? tr('Stop using my location') : tr('Where am I?'), () => gps ? _stopGps() : _locate(), on: gps),
                ]),
              ])),
          if (mode != RideMode.map && !show.follow)
            PositionedDirectional(
                end: 12,
                top: pad.top + 72,
                child: SquareButton(ride != null && show.spot != null && ride!.leg(show.spot!.leg).line == null ? Icons.directions_walk_rounded : modeIcon(show.spot == null ? '' : ride?.leg(show.spot!.leg).line?.mode ?? '') ?? Icons.train_rounded, tr('Back to the train'), () => setState(() => show.follow = true), on: true)),
          Align(alignment: wide ? AlignmentDirectional.bottomStart : Alignment.bottomCenter, child: panel),
        ])));
  }
}

/// The stations of a ride like pearls on a string, with the train on it.
class _Pearls extends CustomPainter {
  final int n;
  final double u;
  final Color line, rest, paper, ink;
  final TextDirection way;
  final String mode;
  const _Pearls(this.n, this.u, this.line, this.rest, this.paper, this.ink, this.way, this.mode);
  @override
  void paint(Canvas c, Size z) {
    if (way == TextDirection.rtl) {
      c.translate(z.width, 0);
      c.scale(-1, 1);
    }
    final y = z.height / 2, w = z.width - 24, p = Paint()..strokeCap = StrokeCap.round;
    double x(double k) => 12 + w * k / (n - 1);
    c.drawLine(Offset(x(0), y), Offset(x(n - 1.0), y), p..strokeWidth = 7..color = rest);
    c.drawLine(Offset(x(0), y), Offset(x(u), y), p..color = line);
    final small = (w / (n - 1) * .22).clamp(1.6, 4.4);
    for (var i = 0; i < n; i++) {
      final end = i == 0 || i == n - 1;
      c.drawCircle(Offset(x(i.toDouble()), y), end ? 8 : small, Paint()..color = end ? ink : i <= u + .02 ? Colors.white : ink.withValues(alpha: .7));
      if (end) c.drawCircle(Offset(x(i.toDouble()), y), 4.6, Paint()..color = i <= u + .02 ? line : paper);
    }
    c.save();
    c.translate(x(u), mode == 'b' ? y + 9 : y);
    mode == 'b' ? paintBus(c, line, x(u), size: .72) : paintCar(c, carsOf(mode).first, line, mode == 'l' ? .9 : 1.15, 0);
    c.restore();
  }

  @override
  bool shouldRepaint(_Pearls o) => o.u != u || o.n != n || o.line != line || o.rest != rest;
}

/// Three small arrows, one lighting up after the other.
class _Chevrons extends StatefulWidget {
  const _Chevrons();
  @override
  State<_Chevrons> createState() => _ChevronsState();
}

class _ChevronsState extends State<_Chevrons> with SingleTickerProviderStateMixin {
  late final a = AnimationController(vsync: this, duration: const Duration(milliseconds: 1100))..repeat();
  @override
  void dispose() {
    a.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
      animation: a,
      builder: (_, __) => Row(mainAxisSize: MainAxisSize.min, children: [
            for (var i = 0; i < 3; i++)
              Opacity(
                  opacity: .25 + .75 * math.max(0, math.cos((a.value - i / 3.6) * 2 * math.pi)),
                  child: SizedBox(width: 15, height: 28, child: OverflowBox(maxWidth: 28, child: Icon(Icons.chevron_right_rounded, color: pal.accent, size: 28)))),
          ]));
}
