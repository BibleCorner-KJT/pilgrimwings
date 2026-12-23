import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../app.dart';
import '../geo.dart';
import '../map_view.dart';
import '../offline.dart';
import '../pilgrim.dart';
import '../store.dart';
import '../widgets.dart';
import '../world.dart';
import 'airport.dart';
import 'family.dart';
import 'find.dart';
import 'pilgrim.dart';
import 'trips.dart';

/// Where the plane is: from the phone's satellite receiver, or worked out
/// from the take-off time.
class Here {
  final LatLon at;
  final double? altM, kmh, track;
  final bool measured;
  const Here(this.at, {this.altM, this.kmh, this.track, this.measured = true});
}

Duration airTime(double km) => Duration(minutes: (km / 800 * 60 + 18).round());

/// The likely place on the shortest way, [gone] after take-off.
Here alongRoute(Airport a, Airport b, Duration gone) {
  final km = distanceKm(a.at, b.at);
  final f = (gone.inSeconds / math.max(60, airTime(km).inSeconds)).clamp(0.0, 1.0);
  final g = greatCircle(a.at, b.at, steps: 200);
  final x = f * (g.length - 1), i = math.min(x.floor(), math.max(0, g.length - 2));
  final p = g.length < 2 ? g.first : Offset.lerp(g[i], g[i + 1], x - i)!;
  final at = unproject(p);
  return Here(at, track: f >= 1 ? null : bearing(at, b.at), measured: false);
}

/// What can be seen outside: name, distance and side of the plane.
List<(String, double, String)> outside(Here h) {
  final t = h.track;
  final l = <(String, double, String)>[];
  void add(String name, LatLon p, double most) {
    if ((p.lat - h.at.lat).abs() > most / 100) return;
    final km = distanceKm(h.at, p);
    if (km > most || l.any((e) => e.$1 == name)) return;
    var side = tr('near you');
    if (t != null && km > 4) {
      final r = ((bearing(h.at, p) - t) % 360 + 360) % 360;
      side = r < 25 || r > 335 ? tr('ahead') : r < 155 ? tr('right window') : r > 205 ? tr('left window') : tr('behind you');
    }
    l.add((name, km, side));
  }

  for (final s in world.landmarks) {
    add(s.name, unproject(s.pos), 170);
  }
  for (final q in offline.places) {
    if (q.rank > 7) break;
    add(q.name, unproject(q.pos), 110);
  }
  if (store.layers.contains('pilgrim')) {
    for (final h in pilgrim.places) {
      add(h.name.split(',').first, h.at, 130);
    }
  }
  l.sort((a, b) => a.$2.compareTo(b.$2));
  return l.where((e) => e.$3 != tr('behind you')).take(8).toList();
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

/// Follows the flight from the seat, without any internet.
class OnboardScreen extends StatefulWidget {
  final Trip? trip;
  const OnboardScreen({super.key, this.trip});
  @override
  State<OnboardScreen> createState() => _OnboardScreenState();
}

class _OnboardScreenState extends State<OnboardScreen> with WidgetsBindingObserver {
  final cam = MapCamera(const LatLon(45, 10), 5);
  final extra = ValueNotifier<MapExtra?>(null);
  Timer? _t;
  Here? here;
  bool gps = false, asking = false, moved = false;
  String note = '';
  Airport? from, to;
  DateTime? off;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final now = DateTime.now();
    Trip? t = widget.trip;
    for (final x in store.trips) {
      if (t == null && x.who.isEmpty && activeTrip(x, now)) t = x;
    }
    if (t != null) {
      from = offline.airport(t.from);
      to = offline.airport(t.to);
      final d = departure(t);
      // A plane is usually off the ground a quarter of an hour after its gate time.
      if (d != null) off = d.add(const Duration(minutes: 15));
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _tick());
    _t = Timer.periodic(const Duration(seconds: 3), (_) => _tick());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _t?.cancel();
    if (gps) Native.locateStop();
    extra.dispose();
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
    if (gps) {
      asking = true;
      try {
        final l = await Native.locate();
        if (l != null) {
          double? v(int i) => l[i].isNaN ? null : l[i];
          h = Here(LatLon(l[0], l[1]), altM: v(2), kmh: v(3) == null ? null : v(3)! * 3.6, track: v(4));
          note = '';
        } else {
          note = tr('Looking for satellites. Hold the phone at the window; it can take a few minutes.');
        }
      } catch (e) {
        gps = false;
        note = e == 'off'
            ? tr('Location is switched off on this phone. Switch it on in the phone\'s settings; it also works in flight mode.')
            : tr('No permission for the location. You can still follow the flight by its take-off time.');
      } finally {
        asking = false;
      }
      if (!mounted) return;
      h ??= gps ? here : null;
    }
    final a = from, b = to;
    if (h == null && !gps && a != null && b != null && off != null) {
      final gone = DateTime.now().difference(off!);
      if (!gone.isNegative) h = alongRoute(a, b, gone);
    }
    setState(() => here = h);
    _draw();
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
      cam.show(h.at, zoom: math.max(cam.zoom, 6));
    } else if (a != null && b != null) {
      cam.fit(greatCircle(a.at, b.at), closest: 8, side: 40);
    }
  }

  Future<void> _pick(bool leaving) async {
    final a = await Navigator.of(context).push(MaterialPageRoute<Airport>(
        builder: (_) => PickAirport(leaving ? tr('From') : tr('To'))));
    if (a == null) return;
    setState(() => leaving ? from = a : to = a);
    moved = false;
    _tick();
  }

  Future<void> _time() async {
    final now = off ?? DateTime.now();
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

  @override
  Widget build(BuildContext context) {
    final h = here, a = from, b = to;
    final togo = h == null || b == null ? null : distanceKm(h.at, b.at);
    final v = (h?.kmh ?? 0) > 400 ? h!.kmh! : 800.0;
    final left = togo == null
        ? null
        : h!.measured
            ? Duration(minutes: (math.max(0, togo - 200) / v * 60 + math.min(togo, 200) / 8 + 3).round())
            : off!.add(airTime(distanceKm(a!.at, b!.at))).difference(DateTime.now());
    final view = h == null ? const <(String, double, String)>[] : outside(h);
    final there = b == null ? null : zoneTime(b, DateTime.now());
    return Page2('On board', [
      Text(tr('Works without internet, also in flight mode.'), style: txt(16, c: pal.muted)),
      const SizedBox(height: 12),
      ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: SizedBox(
              height: 300,
              child: Listener(
                  onPointerDown: (_) => moved = true,
                  child: MapView(cam, extra: extra)))),
      if (moved && h != null)
        Align(
            alignment: Alignment.centerRight,
            child: TextButton(
                onPressed: () => setState(() { moved = false; _draw(); }),
                child: Text(tr('Back to the plane'), style: txt(15, w: 700, c: pal.accent)))),
      if (h != null) ...[
        const SizedBox(height: 14),
        Text(belowText(h.at), style: txt(24, w: 700, h: 1.2)),
        if (!h.measured)
          Text(tr('Worked out from the take-off time. The real way can differ.'), style: txt(14, c: pal.muted)),
        const SizedBox(height: 12),
        Stats([
          if (h.altM != null) (tr('Altitude'), altText((h.altM! / .3048).round())),
          if (h.kmh != null) (tr('Speed'), speedText(h.kmh! / 1.852)),
          if (togo != null) (tr('To go'), distText(togo)),
          if (left != null && !left.isNegative) (tr('Lands in about'), leftText(left)),
        ]),
        if (there != null) ...[
          const SizedBox(height: 10),
          Text(tr('It is {0} in {1}', [clock(there), b!.place]), style: txt(16, w: 600)),
        ],
        if (view.isNotEmpty) const Heading('Out of the window'),
        if (store.layers.contains('pilgrim'))
          for (final (holy, km) in pilgrim.near(h.at, 130).take(2))
            Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: InkWell(
                    onTap: () => go(HolyScreen(holy)),
                    child: Row(children: [
                      const CrossIcon(size: 26),
                      const SizedBox(width: 10),
                      Expanded(
                          child: Text(tr('You are near {0}, {1}', [holy.name, distText(km)]),
                              style: txt(16, w: 700, c: pal.accent))),
                      Icon(Icons.chevron_right_rounded, color: pal.muted),
                    ]))),
        for (final (name, km, side) in view)
          Padding(
              padding: const EdgeInsets.symmetric(vertical: 7),
              child: Row(children: [
                Expanded(child: Text(name, style: txt(16, w: 700))),
                Text('${distText(km)}, $side', style: txt(15, c: pal.muted)),
              ])),
      ],
      if (note.isNotEmpty)
        Padding(padding: const EdgeInsets.only(top: 14), child: Text(note, style: txt(16, w: 600))),
      const SizedBox(height: 14),
      if (Platform.isAndroid)
        BigButton(gps ? tr('Stop using my location') : tr('Use my location'), () {
          if (gps) Native.locateStop();
          setState(() { gps = !gps; note = ''; here = null; moved = false; });
          _tick();
        }, quiet: gps, icon: gps ? Icons.location_off_rounded : Icons.my_location_rounded),
      Heading(Platform.isAndroid ? tr('Or follow by the clock') : tr('Your flight')),
      _row(tr('From'), a == null ? '' : '${a.place} (${a.code})', () => _pick(true)),
      _row(tr('To'), b == null ? '' : '${b.place} (${b.code})', () => _pick(false)),
      _row(tr('Took off at'), off == null ? '' : clock(off!.toLocal()), _time),
      const SizedBox(height: 16),
      BigButton('Prayers for the way', () => go(const PrayerScreen('')), quiet: true),
      const SizedBox(height: 14),
      Text(
          Platform.isAndroid
              ? tr('Your location is used only on this page, stays on this phone, is not saved and is never sent.')
              : tr('Computers have no satellite receiver, so the position is worked out from the take-off time.'),
          style: txt(14, c: pal.muted)),
      if (a != null && b != null)
        Text(tr('Usual flight time {0}.', [flightTime(distanceKm(a.at, b.at))]), style: txt(14, c: pal.muted)),
    ]);
  }
}
