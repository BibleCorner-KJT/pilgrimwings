// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../cockpit.dart';
import '../i18n.dart';
import '../app.dart';
import '../facts.dart';
import '../geo.dart';
import '../live.dart';
import '../airline_colors.dart';
import '../map_view.dart';
import '../me.dart';
import '../offline.dart';
import '../pilgrim.dart';
import '../seat_plans.dart';
import '../quiet.dart';
import '../store.dart';
import '../widgets.dart';
import '../wings.dart';
import '../world.dart';
import 'airport.dart';
import 'aloft.dart';
import 'family.dart';
import 'find.dart';
import 'lists.dart';
import 'map_screen.dart';
import 'seats.dart';
import 'timeline.dart';
import 'way.dart';
import 'window.dart';
import 'spot.dart';
import 'pilgrim.dart';
import 'trips.dart';

/// Where the plane is: from the phone's satellite receiver, or worked out
/// from the take-off time.
class Here {
  final LatLon at;
  final double? altM, kmh, track;
  final bool measured;

  /// Standing at an airport.
  final bool ground;
  const Here(this.at, {this.altM, this.kmh, this.track, this.measured = true, this.ground = false});
}

Duration airTime(double km) => Duration(minutes: (km / 800 * 60 + 18).round());

/// The likely place on the shortest way, [gone] after take-off.
Here alongRoute(Airport a, Airport b, Duration gone, {Duration? whole}) {
  return between(a.at, b.at, gone.inSeconds / math.max(60, (whole ?? airTime(distanceKm(a.at, b.at))).inSeconds));
}

/// The place after the part [part] of the shortest way from [a] to [b].
Here between(LatLon a, LatLon b, double part) {
  final f = part.clamp(0.0, 1.0), g = greatCircle(a, b, steps: 200);
  final x = f * (g.length - 1), i = math.min(x.floor(), math.max(0, g.length - 2));
  final p = g.length < 2 ? g.first : Offset.lerp(g[i], g[i + 1], x - i)!;
  final at = unproject(p);
  return Here(at, track: f >= 1 ? null : bearing(at, b), measured: false);
}

enum Side { ahead, left, right, below, behind }

/// Something to look for outside, and on which side of the plane.
class Sight {
  final String name;
  final double km;
  final Side side;
  final Spot? spot;
  final Holy? holy;
  const Sight(this.name, this.km, this.side, {this.spot, this.holy});
}

String sideName(Side s) => tr(switch (s) {
      Side.ahead => 'Ahead', Side.left => 'Left window', Side.right => 'Right window', Side.below => 'Below you', Side.behind => 'Behind you',
    });

Side sideOf(LatLon at, double? track, LatLon p) {
  if (track == null || distanceKm(at, p) <= 6) return Side.below;
  final r = ((bearing(at, p) - track) % 360 + 360) % 360;
  return r < 25 || r > 335 ? Side.ahead : r < 155 ? Side.right : r > 205 ? Side.left : Side.behind;
}

/// What can be seen outside, the closest first.
List<Sight> outside(Here h, [Facts? f]) {
  final l = <Sight>[];
  void add(String name, LatLon p, double most, {Spot? spot, Holy? holy}) {
    if ((p.lat - h.at.lat).abs() > most / 100) return;
    final km = distanceKm(h.at, p);
    if (km > most || l.any((e) => e.name == name)) return;
    l.add(Sight(name, km, sideOf(h.at, h.track, p), spot: spot, holy: holy));
  }

  for (final s in world.landmarks) {
    add(spotName(s, f), unproject(s.pos), 200, spot: s);
  }
  for (final p in pilgrim.shown(store.layers, store.holy)) {
    add(p.title.split(RegExp('[,،]')).first, p.at, 130, holy: p);
  }
  for (final q in offline.places) {
    if (q.rank > 7) break;
    add(q.name, unproject(q.pos), 110);
  }
  l.sort((a, b) => a.km.compareTo(b.km));
  return [for (final e in l) if (e.side != Side.behind) e];
}

/// The side of a seat such as 14A, or null when the letter says nothing.
Side? seatSide(String seat, [SeatPlan? plan]) {
  final c = seat.isEmpty ? '' : seat[seat.length - 1].toUpperCase();
  final p = plan?.find(seat)?.$1;
  if (p != null) return p.leftSide(c) ? Side.left : Side.right;
  return 'AB'.contains(c) && c.isNotEmpty ? Side.left : 'HJK'.contains(c) && c.isNotEmpty ? Side.right : null;
}

/// Where another plane is: heard a moment ago, or carried on from the last
/// place it was heard, along the way to its destination.
Here hereOf(Aircraft a, FlightRoute? r, DateTime now) {
  final quiet = now.difference(a.seen), alt = a.altFt == null ? null : a.altFt! * .3048, v = (a.speedKt ?? 0) * 1.852;
  if (quiet.inSeconds < 75 || a.onGround || v < 100) {
    return Here(a.atTime(now), altM: alt, kmh: v, track: a.track);
  }
  final km = v * quiet.inSeconds / 3600;
  if (r == null || !r.sure) {
    return Here(destination(a.at, a.track ?? 0, km), altM: alt, kmh: v, track: a.track, measured: false);
  }
  final whole = distanceKm(a.at, r.to.at);
  if (km >= whole) return Here(r.to.at, measured: false);
  final g = greatCircle(a.at, r.to.at, steps: 200);
  final x = km / whole * (g.length - 1), i = math.min(x.floor(), g.length - 2);
  final at = unproject(Offset.lerp(g[i], g[i + 1], x - i)!);
  return Here(at, altM: alt, kmh: v, track: bearing(at, r.to.at), measured: false);
}

/// The country below, from the closest airfield; empty far from any.
Airport? closestAirfield(LatLon p) {
  Airport? best;
  var near = double.infinity;
  for (final a in offline.airports) {
    if ((a.lat - p.lat).abs() * 111 > near) continue;
    final d = distanceKm(a.at, p);
    if (d < near) {
      near = d;
      best = a;
    }
  }
  return best;
}

String belowText(LatLon p) {
  final city = offline.cityNear(p), a = closestAirfield(p);
  if (a == null) return '';
  final km = distanceKm(a.at, p);
  if (city == null && km > 160) return tr('Over the sea or empty land');
  final land = km < 120 ? world.country(a.country) : '';
  return [city == null ? a.place : tr('Near {0}', [city]), land].where((s) => s.isNotEmpty).join(', ');
}

/// The view from a plane: from the seat, without any internet, or from far
/// away, of a flight that somebody else is on.
class OnboardScreen extends StatefulWidget {
  final Trip? trip;
  final Aircraft? plane;
  const OnboardScreen({super.key, this.trip, this.plane});
  @override
  State<OnboardScreen> createState() => _OnboardScreenState();
}

class _OnboardScreenState extends State<OnboardScreen> with WidgetsBindingObserver {
  final cam = MapCamera(const LatLon(45, 10), 5);
  final extra = ValueNotifier<MapExtra?>(null);
  Timer? _t;
  Here? here;
  bool gps = false, asking = false, moved = false, _rests = false, _lit = false;
  List<double>? raw;

  /// Whose satellites were already switched on: the page remembers it while the app runs.
  static String _asksFor = '';
  String? _key;
  Trip? get mine => _key == null ? null : store.trips.where((x) => x.key == _key).firstOrNull ?? (widget.trip?.key == _key ? widget.trip : null);
  late bool other = widget.plane != null;
  late Aircraft? plane = widget.plane;
  String note = '';
  Airport? from, to;
  DateTime? off;
  Side? window;

  /// Whether the seat is at the wing or behind it, so that one sees it.
  bool wing = true;
  double behind = 3.5;

  /// The kind of plane, chosen by hand when nobody tells it.
  String model = '';
  Weather? sky;
  DateTime _asked = DateTime(2000), _skyAt = DateTime(2000);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final now = DateTime.now();
    Trip? t = widget.trip;
    for (final x in store.trips) {
      if (t == null && plane == null && x.who.isEmpty && activeTrip(x, now)) t = x;
    }
    if (t != null) {
      from = offline.airport(t.from);
      to = offline.airport(t.to);
      final d = departure(t);
      if (t.who.isEmpty && d != null) {
        // One's own flight leaves when somebody says or sees that it left.
        _key = t.key;
        gps = _asksFor == t.key || me.on;
        me.give();
      } else if (d != null) {
        off = offOf(t) ?? d.add(const Duration(minutes: untilOff));
      }
      final plan = planFor(watcher.of(watcher.asFav(t))?.type ?? '', t.callsign);
      window = seatSide(t.seat, plan);
      final row = int.tryParse(RegExp(r'\d+').firstMatch(t.seat)?[0] ?? '');
      if (row != null && plan != null) {
        wing = row >= plan.wing.$1 - 1 && row <= plan.wing.$2 + 14;
        behind = (row - plan.wing.$2) * .8;
      }
      model = watcher.of(watcher.asFav(t))?.type ?? '';
      if (t.who.isNotEmpty) {
        plane = watcher.of(watcher.asFav(t));
        other = plane != null;
      }
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _tick());
    _t = Timer.periodic(const Duration(seconds: 3), (_) => _tick());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _t?.cancel();
    if (gps) Native.locateStop();
    if (_lit) unawaited(Native.awake(false));
    extra.dispose();
    _beat.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    // The satellite receiver rests while the app is not on screen.
    if (gps && s == AppLifecycleState.paused) Native.locateStop();
  }

  Future<void> _tick() async {
    if (!mounted || asking) return;
    Here? h;
    final now = DateTime.now();
    if (other) {
      final a = plane;
      if (a != null) {
        if (now.difference(_asked).inSeconds >= 12) {
          _asked = now;
          live.byHex(a.hex);
        }
        final r = live.routeOf(a);
        from = r?.from;
        to = r != null && r.sure ? r.to : null;
        h = hereOf(a, r, now);
      }
    } else if (gps && mine != null && now.difference(MyFix.at).inSeconds < Me.pause && (MyFix.here?.kmh ?? 0) > 300 && (MyFix.within ?? 0) <= 100) {
      // Up in the air one place a minute is enough, and the battery lasts.
      h = MyFix.fresh(now);
      note = '';
      if (!_rests) unawaited(Native.locateStop());
      _rests = true;
    } else if (gps) {
      asking = true;
      _rests = false;
      try {
        final l = raw = await Native.locate();
        unawaited(me.keep(now));
        if (l != null) {
          double? v(int i) => l[i].isNaN ? null : l[i];
          // An old place is no place: the phone may have lost the satellites.
          if (l.length > 5 && l[5] > 60) {
            note = tr('Looking for satellites. Hold the phone at the window; it can take a few minutes.');
          } else {
            h = Here(LatLon(l[0], l[1]), altM: v(2), kmh: v(3) == null ? null : v(3)! * 3.6, track: v(4));
            note = '';
            if (mine case final t?) {
              final s = readPlace(t, h.at, altM: h.altM, kmh: h.kmh);
              if (s == Air.ask) {
                note = tr('The satellites say you are {0} from {1}. That does not fit this flight; near some countries they are disturbed on purpose. So you see the plane where it should be.', [distText(distanceKm(h.at, from!.at)), from!.place]);
                h = null;
              } else {
                seenAt(t, s, h.at, now, kmh: h.kmh);
                if (s == Air.ground || s == Air.landed) h = Here(h.at, altM: h.altM, kmh: h.kmh, ground: true);
              }
            }
          }
        } else {
          final (n, good) = await Native.heard();
          note = n > 0
              ? tr('GPS: {0} satellites heard, {1} of them well. Four are needed', [n, good])
              : tr('Looking for satellites. Hold the phone at the window; it can take a few minutes.');
        }
        // A search that stops with the screen begins anew, so the screen stays on.
        final lit = h == null && !me.dark;
        if (_lit != lit) unawaited(Native.awake(_lit = lit));
      } catch (e) {
        gps = false;
        note = e == 'off'
            ? tr('Location is switched off on this phone. Switch it on in the phone\'s settings; it also works in flight mode.')
            : tr('No permission for the location. You can still follow the flight by its take-off time.');
      } finally {
        asking = false;
      }
      if (!mounted) return;
      if (h case final x? when mine != null && gps && !x.ground) MyFix.set(x, raw);
      if (mine == null) h ??= gps ? here : null;
    }
    if (h == null && !other && mine != null) h = placeOf(mine!, now);
    final a = from, b = to;
    if (h == null && !other && !gps && mine == null && a != null && b != null && off != null) {
      final gone = now.difference(off!);
      if (!gone.isNegative) h = alongRoute(a, b, gone);
    }
    setState(() => here = h);
    _draw();
    if (h != null && !h.ground && now.difference(_skyAt).inMinutes >= 5) {
      _skyAt = now;
      // Without internet there is simply no answer.
      live.weatherBelow(h.at).then((w) { if (mounted) setState(() => sky = w?.$2); });
    }
  }

  void _draw() {
    final a = from, b = to, h = here;
    extra.value = MapExtra([
      if (h != null) MapPin(project(h.at.lat, h.at.lon), '', Icons.navigation_rounded, heading: h.track ?? 0),
    ], lines: [
      if (a != null && b != null) greatCircle(a.at, b.at, steps: 90)
    ], dots: [
      if (a != null) a.pos,
      if (b != null) b.pos
    ]);
    if (moved) return;
    if (h != null) {
      cam.show(h.at, zoom: h.ground ? math.max(cam.zoom, 11.5) : cam.zoom > 11 ? 6 : math.max(cam.zoom, 6));
    } else if (a != null && b != null) {
      cam.fit(greatCircle(a.at, b.at), closest: 8, side: 40);
    }
  }

  Future<void> _pick(bool leaving) async {
    final a = await Navigator.of(context).push(MaterialPageRoute<Airport>(
        builder: (_) => PickAirport(leaving ? tr('From') : tr('To'))));
    if (a == null) return;
    // Another way than that of the trip: then it is no longer the trip.
    setState(() { leaving ? from = a : to = a; _key = null; });
    moved = false;
    _tick();
  }

  Future<void> _time() async {
    if (mine case final t?) {
      await askOff(context, t);
      return _tick();
    }
    final now = phoneTime(off ?? DateTime.now());
    final t = await showTimePicker(
        context: context, initialTime: TimeOfDay(hour: now.hour, minute: now.minute),
        helpText: tr('Take-off, on your phone\'s clock'));
    if (t == null) return;
    final n = DateTime.now();
    var d = DateTime(n.year, n.month, n.day, t.hour, t.minute);
    // A take-off later than now was yesterday.
    if (d.isAfter(n.add(const Duration(minutes: 20)))) d = d.subtract(const Duration(days: 1));
    setState(() => off = d);
    moved = false;
    _tick();
  }

  void _satellites() {
    if (gps) Native.locateStop();
    if (_lit) unawaited(Native.awake(_lit = false));
    setState(() { gps = !gps; note = ''; here = null; moved = false; });
    _asksFor = gps ? _key ?? '' : '';
    if (mine != null) me.turn(gps, here: false);
    _tick();
  }

  void _switch(bool v) {
    if (gps) Native.locateStop();
    setState(() {
      other = v;
      gps = moved = false;
      here = null;
      note = '';
      if (!v) { from = to = null; _key = null; }
      _skyAt = _asked = DateTime(2000);
      sky = null;
    });
    _tick();
  }

  Widget _row(String label, String value, VoidCallback on) => InkWell(
      onTap: on,
      child: Container(
          constraints: const BoxConstraints(minHeight: 54),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
          child: Row(children: [
            Expanded(child: Text(label, style: txt(16))),
            const SizedBox(width: 12),
            Flexible(
                child: Text(value.isEmpty ? tr('Choose') : value,
                    textAlign: TextAlign.right,
                    style: txt(16, w: 700, c: value.isEmpty ? pal.muted : pal.ink))),
          ])));

  /// Flights in the air that belong to somebody the person knows.
  List<(String, Aircraft)> _known() {
    final out = <String, (String, Aircraft)>{};
    for (final t in store.trips) {
      if (t.who.isEmpty) continue;
      if (watcher.of(watcher.asFav(t)) case final a? when !a.onGround) out[a.hex] = (t.who, a);
    }
    for (final f in store.favs) {
      if (f.kind == FavKind.airport) continue;
      if (watcher.of(f) case final a? when !a.onGround) out[a.hex] ??= (f.who, a);
    }
    if (selected.value case final a? when !a.onGround) out[a.hex] ??= ('', a);
    return out.values.toList();
  }

  List<Widget> _choose() => [
        Text(tr('See the world from the plane of somebody you love.'), style: txt(18, w: 700)),
        const SizedBox(height: 8),
        for (final (who, a) in _known())
          Row(children: [
            Expanded(child: PlaneRow(a, right: who.isEmpty ? null : who, onTap: () {
              setState(() => plane = a);
              moved = false;
              _tick();
            })),
          ]),
        const SizedBox(height: 12),
        BigButton('Choose on the map', () {
          say(tr('Tap a plane, then On board'));
          goHome();
          tab.value = 0;
        }, icon: Icons.map_outlined),
        const SizedBox(height: 10),
        BigButton('Search a flight number', () => go(const FindScreen()), quiet: true, icon: Icons.search_rounded),
      ];

  /// Where the position comes from, always in words.
  (IconData, String, String) _source(Here h) {
    final a = plane;
    if (other && a != null) {
      final q = DateTime.now().difference(a.seen);
      return h.measured
          ? (Icons.sensors_rounded, tr('Live'), tr('Heard by volunteers on the ground {0} s ago.', [math.max(0, q.inSeconds)]))
          : (Icons.timeline_rounded, tr('Estimate'),
              tr('No signal for {0}. That is normal over the sea and empty land. The place is worked out from the last speed and the way to the destination; the real plane can be somewhere else.', [leftText(q)]));
    }
    if (h.ground && mine != null && airOf(mine!, DateTime.now()) == Air.landed) return (Icons.flight_land_rounded, tr('Landed'), tr('Welcome. Thanks be to God.'));
    if (h.ground && !h.measured) return (Icons.local_airport_rounded, tr('On the ground'), tr('The plane stays here until you say that it took off, or the satellites see it.'));
    return h.measured
        ? (Icons.my_location_rounded, tr('Your position'), tr('From the satellites, read by this phone alone.'))
        : (Icons.timeline_rounded, tr('Estimate'),
            tr('Worked out without internet from the take-off time, the shortest way and the usual speed. The real plane may fly around weather or be earlier or later, so what you see can differ.'));
  }

  Widget _sight(Sight s) => InkWell(
      onTap: s.spot != null
          ? () => showSpot(context, s.spot!)
          : s.holy != null ? () => go(HolyScreen(s.holy!)) : null,
      child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 46),
          child: Row(children: [
            SizedBox(
                width: 38,
                child: s.spot != null
                    ? SymbolIcon(world.iconName(s.spot!.icon), size: 30)
                    : s.holy != null
                        ? CrossIcon(size: 26, latin: s.holy!.latin)
                        : Icon(Icons.location_city_rounded, size: 21, color: pal.muted)),
            Expanded(child: Text(s.name, style: txt(16, w: s.spot != null || s.holy != null ? 700 : 500))),
            const SizedBox(width: 8),
            Text(distText(s.km), style: txt(15, c: pal.muted)),
            if (s.spot != null || s.holy != null) Icon(Icons.chevron_right_rounded, color: pal.muted),
          ])));

  Side get _looks => window ?? Side.left;
  static const _ways = [Side.left, Side.ahead, Side.right];
  String get _type => other && plane != null ? plane!.type : model;
  String get _desc => offline.types[_type]?[1] as String? ?? '';
  bool get _heli => offline.kindOf(_type, other && plane != null ? plane!.category : '') == 'heli';

  Future<void> _model() async {
    final x = await showModalBottomSheet<String>(
        context: context,
        backgroundColor: pal.surface,
        showDragHandle: true,
        isScrollControlled: true,
        constraints: BoxConstraints(maxWidth: 560, maxHeight: MediaQuery.sizeOf(context).height * .75),
        builder: (c) => SafeArea(
            child: ListView(shrinkWrap: true, children: [
          for (final k in wingChoice)
            ListTile(
                title: Text(offline.typeName(k), style: txt(17, w: k == model ? 700 : 500)),
                trailing: k == model ? Icon(Icons.check_rounded, color: pal.accent) : null,
                onTap: () => Navigator.of(c).pop(k)),
        ])));
    if (x != null && mounted) setState(() => model = x);
  }

  /// The height when nobody tells it: planes climb and come down slowly.
  Here _seen(Here h) {
    if (h.altM != null && h.track != null) return h;
    final a = from, b = to;
    final d = math.min(a == null ? 300.0 : distanceKm(a.at, h.at), b == null ? 300.0 : distanceKm(b.at, h.at));
    return Here(h.at, altM: h.altM ?? (d * 58).clamp(500.0, 10600.0), kmh: h.kmh ?? 780, track: h.track ?? (b == null ? 90 : bearing(h.at, b.at)), measured: h.measured);
  }

  double? get _clouds => switch (sky?.sky) {
        null || '' => null,
        'clear' => .05,
        'some cloud' => .35,
        'cloudy' => .65,
        _ => .95,
      };

  /// The page over the whole screen listens to this.
  final _beat = ValueNotifier(0);
  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _beat.value++;
  }

  Widget _view(Here h, {bool whole = false}) => WindowView(_seen(h), _looks,
      clouds: _clouds,
      wing: wing,
      shape: wingOf(_type, desc: _desc),
      pit: cockpitOf(_type, desc: _desc, heli: _heli),
      rotor: _heli ? rotorOf(_type) : null,
      wheels: wheeled.contains(_type),
      behind: behind,
      goal: to,
      whole: whole,
      tail: other && plane != null ? planeColor(plane!.callsign, onDark: false) : null);

  void _wholeScreen() => play(WholeWindow(_beat,
      view: () => here == null ? null : _view(here!, whole: true),
      side: () => _looks,
      turn: (s) => setState(() => window = s),
      words: () => [
            if (here?.altM case final m?) altText((m / .3048).round()),
            if (here?.kmh case final v?) speedText(v / 1.852),
          ].join('   ')));

  /// The painted window, and which one it is.
  List<Widget> _pane(Here h) => [
        const SizedBox(height: 4),
        ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: SizedBox(
                height: MediaQuery.sizeOf(context).width > 700 ? 520 : (MediaQuery.sizeOf(context).height * .54).clamp(380, 500),
                child: Stack(fit: StackFit.expand, children: [
                  _view(h),
                  PositionedDirectional(
                      end: 10,
                      bottom: 10,
                      child: Semantics(
                          container: true,
                          button: true,
                          label: tr('Full screen'),
                          child: Material(
                              color: pal.surface.withValues(alpha: .72),
                              shape: const CircleBorder(),
                              child: InkWell(
                                  customBorder: const CircleBorder(),
                                  onTap: _wholeScreen,
                                  child: SizedBox.square(dimension: 48, child: Icon(Icons.fullscreen_rounded, color: pal.ink, size: 28)))))),
                ]))),
        const SizedBox(height: 10),
        Segments([tr('Left window'), tr('Cockpit'), tr('Right window')], math.max(0, _ways.indexOf(_looks)), (i) => setState(() => window = _ways[i])),
        const SizedBox(height: 6),
        Text(_looks == Side.ahead
            ? Platform.isAndroid
                ? tr('What the pilot sees. Slide your finger to look around. Tap twice to look ahead again.')
                : tr('What the pilot sees. Drag with the mouse, or use the arrow keys, to look around. Click twice to look ahead again.')
            : tr('A painting of what lies there. Slide your finger to look around, and tap a place for its story.'), style: txt(14, c: pal.muted)),
        if (wing || _heli || _looks == Side.ahead)
          other
              ? Padding(padding: const EdgeInsets.only(top: 6), child: Text(tr(_heli ? 'This helicopter: {0}' : _looks == Side.ahead ? 'The cockpit of this plane: {0}' : 'The wing of this plane: {0}', [offline.typeName(_type)]), style: txt(14, w: 600)))
              : _row(tr('Your plane'), model.isEmpty ? '' : offline.typeName(model), _model),
        const SizedBox(height: 14),
      ];

  List<Widget> _window(Here h) {
    final f = Facts.now(() { if (mounted) setState(() {}); });
    final all = outside(h, f), high = sunHeight(h.at, DateTime.now());
    final field = closestAirfield(h.at);
    final land = field != null && distanceKm(field.at, h.at) < 120 ? world.countryEnglish(field.country) : '';
    final emblem = world.emblems.where((e) => e.name == land).firstOrNull;
    final grey = const {'cloudy', 'overcast', 'fog', 'mist', 'rain', 'snow', 'storm'}.any((s) => (sky?.sky ?? '').contains(s));
    return [
      const Heading('What you can see'),
      Wrap(spacing: 8, runSpacing: 8, children: [
        Chip2('Both sides', window == null, () => setState(() => window = null)),
        Chip2('Left window', window == Side.left, () => setState(() => window = Side.left)),
        Chip2('Right window', window == Side.right, () => setState(() => window = Side.right)),
      ]),
      if (high < -6 || grey)
        Padding(
            padding: const EdgeInsets.only(top: 12),
            child: Row(children: [
              Icon(high < -6 ? Icons.nightlight_round : Icons.cloud_rounded, color: pal.muted, size: 22),
              const SizedBox(width: 10),
              Expanded(
                  child: Text(
                      high < -6
                          ? tr('It is dark out there now. Look for the lights of towns.')
                          : tr('It is cloudy below, so the ground may be hidden.'),
                      style: txt(15, c: pal.muted))),
            ])),
      for (final side in [Side.ahead, Side.below, Side.left, Side.right])
        if (window == null || side == window || side == Side.ahead || side == Side.below)
          if ([for (final s in all) if (s.side == side) s].take(window == null ? 4 : 7).toList() case final l when l.isNotEmpty) ...[
            Padding(
                padding: const EdgeInsets.only(top: 16, bottom: 2),
                child: Text(sideName(side), style: txt(16, w: 700, c: pal.accent))),
            for (final s in l) _sight(s),
          ],
      if (all.isEmpty)
        Padding(
            padding: const EdgeInsets.only(top: 14),
            child: Text(tr('Nothing well known is close by. Enjoy the sky.'), style: txt(16, c: pal.muted))),
      if (emblem != null) ...[
        Padding(
            padding: const EdgeInsets.only(top: 16, bottom: 2),
            child: Text(tr('About {0}', [world.countryNamed(land)]), style: txt(16, w: 700, c: pal.accent))),
        InkWell(
            onTap: () => showSpot(context, emblem),
            child: Row(children: [
              SymbolIcon(world.iconName(emblem.icon), size: 44),
              const SizedBox(width: 12),
              Expanded(
                  child: Text(f?.emblem(emblem.emblem) ?? '', maxLines: 3, overflow: TextOverflow.ellipsis, style: txt(15))),
            ])),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) {
    final h = here, a = from, b = to, p = plane;
    final togo = h == null || b == null ? null : distanceKm(h.at, b.at);
    final v = (h?.kmh ?? 0) > 400 ? h!.kmh! : 800.0;
    final t = mine, now = DateTime.now(), ground = h?.ground ?? false;
    final left = togo == null || ground
        ? null
        : t != null && !other ? landingOf(t)?.difference(now)
        : h!.measured || other
            ? Duration(minutes: minutesLeft(togo, a == null || b == null ? togo : distanceKm(a.at, b.at), v,
                usualWind(h.at, b!.at)).round())
            : off!.add(airTime(distanceKm(a!.at, b!.at))).difference(DateTime.now());
    final there = b == null ? null : zoneTime(b, DateTime.now());
    final src = h == null ? null : _source(h);
    return Page2('On board', [
      Segments([tr('I am on board'), tr('Another flight')], other ? 1 : 0, (i) => _switch(i == 1)),
      const SizedBox(height: 14),
      if (other && p == null) ..._choose() else ...[
        if (other && p != null) ...[
          Row(children: [
            Expanded(
                child: Text(
                    [
                      p.callsign.isEmpty ? p.reg : offline.flightLabel(p.callsign),
                      if (a != null && b != null) tr('{0} to {1}', [a.place, b.place])
                    ].join(', '),
                    style: txt(20, w: 700))),
            TextButton(
                onPressed: () => setState(() { plane = null; here = null; from = to = null; }),
                child: Text(tr('Change'), style: txt(15, w: 700, c: pal.accent))),
          ]),
          const SizedBox(height: 8),
        ] else ...[
          Text(tr('Works without internet, also in flight mode.'), style: txt(16, c: pal.muted)),
          const SizedBox(height: 12),
        ],
        if (!other && t != null) ...[
          Text('${offline.flightLabel(t.callsign)}: ${tr('{0} to {1}', [a?.place ?? t.from, b?.place ?? t.to])}', style: txt(20, w: 700)),
          TakeOffCard(t, satellites: gps ? null : _satellites),
          const SizedBox(height: 14),
        ],
        if (h != null && !ground) ...[
          Stats([
            if (togo != null && togo > 5) (tr('To go'), distText(togo)),
            if (h.kmh ?? (mine == null ? null : AloftNow.of(now)?.kmh) case final v?) (tr('Speed'), speedText(v / 1.852)),
            if (a != null) (tr('Flown'), distText(distanceKm(a.at, h.at))),
          ]),
          const SizedBox(height: 8),
          if (gps && !other && mine != null) const Padding(padding: EdgeInsets.only(bottom: 8), child: GpsLight()),
          Stats([
            if (left != null && !left.isNegative) (tr('Lands in about'), leftText(left)),
            if (h.altM != null) (tr('Altitude'), altText((h.altM! / .3048).round())),
          ]),
          const SizedBox(height: 14),
        ],
        if (h != null && !ground) ..._pane(h),
        ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: SizedBox(
                height: 300,
                child: Listener(
                    onPointerDown: (_) => moved = true,
                    child: SmallMap(cam, tr('On board'), extra: extra)))),
        if (moved && h != null)
          Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                  onPressed: () => setState(() { moved = false; _draw(); }),
                  child: Text(tr('Back to the plane'), style: txt(15, w: 700, c: pal.accent)))),
        if (h != null) ...[
          const SizedBox(height: 14),
          Text(ground ? (closestAirfield(h.at)?.shortName ?? '') : belowText(h.at), style: txt(24, w: 700, h: 1.2)),
          const SizedBox(height: 8),
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(src!.$1, size: 20, color: h.measured ? pal.accent : pal.muted),
            const SizedBox(width: 8),
            Expanded(
                child: Text.rich(TextSpan(children: [
              TextSpan(text: '${src.$2}. ', style: txt(14, w: 700)),
              TextSpan(text: src.$3, style: txt(14, c: pal.muted)),
            ]))),
          ]),
          const SizedBox(height: 14),
          if (there != null) ...[
            const SizedBox(height: 10),
            Text(tr('It is {0} in {1}', [clock(there), b!.place]), style: txt(16, w: 600)),
          ],
          if (!ground) const WayLine('up'),
          if (!ground) ..._window(h),
        ],
        if (note.isNotEmpty)
          Padding(padding: const EdgeInsets.only(top: 14), child: Text(note, style: txt(16, w: 600))),
        const SizedBox(height: 14),
        if (!other) ...[
          if (Platform.isAndroid)
            BigButton(gps ? tr('Stop using my location') : tr('Use my location'), _satellites, quiet: gps, icon: gps ? Icons.location_off_rounded : Icons.my_location_rounded),
          Heading(Platform.isAndroid ? tr('Or follow by the clock') : tr('Your flight')),
          _row(tr('From'), a == null ? '' : '${a.place} (${a.code})', () => _pick(true)),
          _row(tr('To'), b == null ? '' : '${b.place} (${b.code})', () => _pick(false)),
          _row(t != null ? tr('Took off, time in {0}', [a?.place ?? '']) : tr('Took off at'),
              t != null ? (offOf(t) == null ? tr('Not yet') : offText(t)) : off == null ? '' : clock(phoneTime(off!)), _time),
        ],
        const SizedBox(height: 16),
        BigButton('Prayers for the way', () => go(const PrayerScreen('')), quiet: true),
        const SizedBox(height: 10),
        BigButton('Where to sit', () => go(const SeatScreen()), quiet: true, icon: Icons.airline_seat_recline_normal_rounded),
        const SizedBox(height: 14),
        if (!other)
          Text(
              Platform.isAndroid
                  ? tr('Your location is used only on this page, stays on this phone, is not saved and is never sent.')
                  : tr('Computers have no satellite receiver, so the position is worked out from the take-off time.'),
              style: txt(14, c: pal.muted)),
        if (a != null && b != null)
          Text(tr('Usual flight time {0}.', [flightTime(distanceKm(a.at, b.at))]), style: txt(14, c: pal.muted)),
      ],
    ]);
  }
}

/// The window or the cockpit over the whole screen, upright or sideways. The
/// buttons are away; the small one in the corner brings them back.
class WholeWindow extends StatefulWidget {
  final Listenable beat;
  final Widget? Function() view;
  final Side Function() side;
  final ValueChanged<Side> turn;
  final String Function() words;
  const WholeWindow(this.beat, {super.key, required this.view, required this.side, required this.turn, required this.words});
  @override
  State<WholeWindow> createState() => _WholeWindowState();
}

class _WholeWindowState extends State<WholeWindow> with QuietGame {
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: widget.beat,
      builder: (context, _) => Scaffold(
          backgroundColor: Colors.black,
          body: Stack(fit: StackFit.expand, children: [
            widget.view() ?? const SizedBox(),
            quietTop(context, frame: widget.beat, title: '', start: () => false, score: () => Text(widget.words(), style: figure(14)), buttons: [
              SquareButton(Icons.close_fullscreen_rounded, tr('Back'), () => Navigator.of(context).pop()),
              for (final (icon, name, s) in [
                (Icons.west_rounded, tr('Left window'), Side.left),
                (Icons.north_rounded, tr('Cockpit'), Side.ahead),
                (Icons.east_rounded, tr('Right window'), Side.right),
              ])
                SquareButton(icon, name, () => widget.turn(s), on: widget.side() == s),
            ]),
          ])));
}
