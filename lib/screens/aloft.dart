// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../app.dart';
import '../geo.dart';
import '../i18n.dart';
import '../live.dart';
import '../offline.dart' show Airport;
import '../store.dart';
import '../ticket.dart' show dayKey;
import '../widgets.dart';
import 'connect.dart' show arrival;
import 'gate.dart';
import 'home.dart' show untilText;
import 'rail.dart' show DoorButton;
import 'lists.dart';
import 'locate.dart';
import 'map_screen.dart' show tab;
import 'onboard.dart';
import 'timeline.dart';
import 'trips.dart';

/// What is really known about a flight. The timetable alone never puts one's
/// own plane into the air: [ask] means that it should have left, and that
/// nobody has said or seen yet whether it did.
enum Air { ground, ask, air, landed }

int _s(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;
DateTime _d(int s) => DateTime.fromMillisecondsSinceEpoch(s * 1000);

/// A plane is usually off the ground a quarter of an hour after its gate time.
const untilOff = 15;

DateTime? offOf(Trip t) => t.off > 0 ? _d(t.off) : null;

/// The take-off on the clock of the airport it left from, the same everywhere.
String offText(Trip t) {
  final a = offline.airport(t.from), d = offOf(t);
  return d == null ? '' : clock((a == null ? null : zoneTime(a, d)) ?? d);
}

/// How much later or earlier than planned it left, or will leave at best.
Duration shiftOf(Trip t) {
  final d = departure(t);
  if (d == null) return Duration.zero;
  final plan = d.add(const Duration(minutes: untilOff));
  if (t.off > 0) {
    final x = _d(t.off).difference(plan);
    return x < const Duration(minutes: -30) ? const Duration(minutes: -30) : x;
  }
  if (t.wait > 0) {
    final x = _d(t.wait).add(const Duration(minutes: 10)).difference(plan);
    return x.isNegative ? Duration.zero : x;
  }
  return Duration.zero;
}

Air airOf(Trip t, DateTime now) {
  if (t.landed > 0) return Air.landed;
  final d = departure(t), land = landingOf(t);
  if (d == null || land == null) return Air.ground;
  if (t.off > 0) return now.isBefore(land.add(const Duration(minutes: 25))) ? Air.air : Air.landed;
  if (now.isBefore(d.subtract(const Duration(minutes: 20)))) return Air.ground;
  final a = offline.airport(t.from), b = offline.airport(t.to), p = watcher.of(watcher.asFav(t));
  if (p != null && a != null && b != null && now.difference(p.seen).inMinutes.abs() < 10) {
    if (!p.onGround) return Air.air;
    if (distanceKm(p.at, b.at) < 10) return Air.landed;
    if (distanceKm(p.at, a.at) < 10) return Air.ground;
  }
  if (now.isBefore(d)) return Air.ground;
  if (t.who.isNotEmpty) return now.isBefore(d.add(const Duration(minutes: untilOff))) ? Air.ground : now.isBefore(land) ? Air.air : Air.landed;
  if (t.wait > 0 && now.difference(_d(t.wait)).inMinutes < 20) return Air.ground;
  return now.isBefore(land) || t.wait > 0 && now.difference(_d(t.wait)).inHours < 6 ? Air.ask : Air.landed;
}

/// Minutes in the air after [km], with the slow climb at the beginning.
double flownMinutes(double km, [double? kmh]) =>
    math.max(0, km - 200) / ((kmh ?? 0) > 400 ? kmh! : 800) * 60 + math.min(km, 200) / 8 + 1;

/// The speeds measured on this flight, the newest last: the mean of the last
/// minutes counts and not one gust. Only in the memory.
class Pace {
  static final List<(DateTime, double)> _l = [];
  static double? add(double? kmh, DateTime now) {
    _l.removeWhere((x) => now.difference(x.$1).inMinutes.abs() > 20);
    if (kmh != null && kmh > 400 && (_l.isEmpty || now.difference(_l.last.$1).inSeconds >= 15)) _l.add((now, kmh));
    if (_l.isEmpty || kmh == null || kmh <= 400) return kmh;
    return _l.fold(0.0, (a, x) => a + x.$2) / _l.length;
  }

  static void clear() => _l.clear();
}

/// What a position says about a flight. Null: it says nothing for sure.
/// [Air.ask] stands for a place that cannot belong to this flight.
Air? readPlace(Trip t, LatLon p, {double? altM, double? kmh}) {
  final a = offline.airport(t.from), b = offline.airport(t.to);
  if (a == null || b == null) return null;
  final da = distanceKm(a.at, p), db = distanceKm(b.at, p), whole = distanceKm(a.at, b.at);
  final fast = kmh != null && kmh >= 180, slow = kmh != null && kmh < 100, high = (altM ?? 0) > 2800;
  if (fast || kmh == null && high) return da + db > whole * 1.5 + 300 ? Air.ask : Air.air;
  if (da < 8 && (slow || kmh == null)) return Air.ground;
  if (db < 8 && (slow || kmh == null)) return Air.landed;
  if (slow || kmh == null) return Air.ask;
  return null;
}

/// When it will probably land. The airline knows the winds of the season on this
/// way, so far from the goal its timetable has a say too; the closer one
/// comes, the more only the distance and the measured speed count.
DateTime? foreseen(Trip t, LatLon p, double? kmh, DateTime now) {
  final a = offline.airport(t.from), b = offline.airport(t.to);
  if (a == null || b == null) return null;
  final whole = distanceKm(a.at, b.at), km = distanceKm(p, b.at), own = minutesLeft(km, whole, kmh, usualWind(p, b.at));
  final plan = arrival(t)?.add(shiftOf(t)).subtract(const Duration(minutes: 8)).difference(now).inMinutes;
  // A timetable that is far off is no help: another day, or a wrong time.
  final w = plan == null || (plan - own).abs() > math.max(45, own * .2) ? 0.0 : .4 * math.min(1, km / whole);
  return now.add(Duration(seconds: ((own * (1 - w) + (plan ?? 0) * w) * 60).round()));
}

/// Keeps what was seen with the trip: from where the plane is, back to when it
/// left, and forward to when it lands.
Trip learn(Trip t, Air? s, LatLon p, DateTime now, {double? kmh}) {
  final a = offline.airport(t.from), b = offline.airport(t.to), d = departure(t);
  if (a == null || b == null || d == null) return t;
  switch (s) {
    case Air.air:
      final off = t.off > 0 ? t.off : _s(now) - (flownMinutes(distanceKm(a.at, p), kmh) * 60).round();
      final due = _s(foreseen(t.copy(off: off, wait: 0), p, Pace.add(kmh, now), now)!);
      // Small corrections are not worth writing.
      final fresh = (_s(now) - t.fixAt).abs() < 240, x = fresh ? t : t.copy(landed: 0, fix: (p.lat, p.lon), fixAt: _s(now));
      if (t.off > 0 && t.landed == 0 && (t.due - due).abs() < 240) return x;
      if (t.said && t.due > _s(now)) return t.off > 0 && t.landed == 0 ? x : x.copy(off: off, landed: 0);
      return x.copy(off: off, due: due, landed: 0, said: false);
    case Air.ground when now.isAfter(d.subtract(const Duration(minutes: 5))):
      if (t.off == 0 && t.landed == 0 && _s(now) - t.wait < 120) return t;
      return t.copy(wait: _s(now), off: 0, due: 0, landed: 0, said: false);
    case Air.landed when t.landed == 0 && now.isAfter(d.add(const Duration(minutes: 20))):
      return t.copy(landed: _s(now), off: t.off > 0 ? t.off : math.max(_s(d), _s(now) - (flownMinutes(distanceKm(a.at, b.at)) * 60).round()));
    default:
      return t;
  }
}

Trip currentTrip(Trip t) => store.trips.where((x) => x.key == t.key).firstOrNull ?? t;
void _keep(Trip was, Trip t) {
  if (!identical(was, t)) store.setTrip(t);
}

/// A plane that volunteers hear tells about every trip with its number.
void heard(Aircraft p, DateTime now) {
  for (final t in [...store.trips]) {
    final d = departure(t);
    if (t.callsign != p.callsign && !watcher.isPlane(t, p) || d == null || now.isBefore(d.subtract(const Duration(minutes: 20))) || !activeTrip(t, now)) continue;
    if (t.landed > 0 || now.difference(p.seen).inMinutes.abs() > 3) continue;
    _keep(t, learn(t, readPlace(t, p.at, altM: p.onGround ? 0 : 9000, kmh: p.onGround ? 0 : math.max(200, (p.speedKt ?? 0) * 1.852)), p.at, now));
  }
}

void sayOff(Trip t, DateTime at) => store.setTrip(currentTrip(t).copy(off: _s(at), due: currentTrip(t).said ? null : 0, wait: 0, landed: 0));
void sayNotYet(Trip t) => store.setTrip(currentTrip(t).copy(off: 0, due: 0, landed: 0, said: false, wait: _s(DateTime.now())));

/// The place of a flight by what is known, without internet.
Here? placeOf(Trip t, DateTime now) {
  final a = offline.airport(t.from), b = offline.airport(t.to), d = departure(t), land = landingOf(t);
  if (a == null || b == null || d == null || land == null) return null;
  return switch (airOf(t, now)) {
    Air.ground || Air.ask => Here(a.at, measured: false, ground: true),
    Air.landed => Here(b.at, measured: false, ground: true),
    Air.air => () {
        final off = offOf(t) ?? d.add(const Duration(minutes: untilOff));
        // From the last place that is sure, straight on to the goal.
        if (t.fix case final f? when t.fixAt >= _s(off) && !_d(t.fixAt).isAfter(now) && t.fixAt < _s(land)) {
          return between(LatLon(f.$1, f.$2), b.at, now.difference(_d(t.fixAt)).inSeconds / (_s(land) - t.fixAt));
        }
        final gone = now.difference(off);
        return alongRoute(a, b, gone.isNegative ? Duration.zero : gone, whole: t.due > 0 ? _d(t.due).difference(off) : null);
      }(),
  };
}

/// "Took off", asked for on the phone's clock.
Future<void> askOff(BuildContext context, Trip t) async {
  final a = offline.airport(t.from), n = DateTime.now();
  if (a == null) return;
  final m = offOf(currentTrip(t)) ?? n, was = zoneTime(a, m) ?? m, today = zoneTime(a, n) ?? n;
  final x = await showTimePicker(
      context: context, initialTime: TimeOfDay(hour: was.hour, minute: was.minute), helpText: tr('Take-off, time in {0}', [a.place]));
  if (x == null) return;
  String two(int n) => '$n'.padLeft(2, '0');
  var d = airportMoment(a, dayKey(today), '${two(x.hour)}:${two(x.minute)}') ?? n;
  if (d.isAfter(n.add(const Duration(minutes: 2)))) d = d.subtract(const Duration(days: 1));
  sayOff(t, d);
}

/// The moment a clock at [b] shows [hour] and [minute], the one closest to [near].
DateTime? clockNear(Airport b, int hour, int minute, DateTime near) {
  final z = zoneTime(b, near) ?? near;
  String two(int n) => '$n'.padLeft(2, '0');
  DateTime? best;
  for (final i in const [-1, 0, 1]) {
    final m = airportMoment(b, dayKey(DateTime(z.year, z.month, z.day + i)), '${two(hour)}:${two(minute)}');
    if (m != null && (best == null || m.difference(near).abs() < best.difference(near).abs())) best = m;
  }
  return best;
}

/// The landing as the person says it: earlier or later than planned, on the
/// clock of the place where one lands. What the pilot says beats every sum.
Trip sayLand(Trip t, DateTime at, DateTime now) => at.isAfter(now)
    ? t.copy(due: _s(at), said: true, landed: 0, wait: 0, off: t.off > 0 ? t.off : _s(departure(t)!) + untilOff * 60)
    : t.copy(landed: _s(at), off: t.off > 0 ? t.off : _s(departure(t)!) + untilOff * 60);

Future<void> askLand(BuildContext context, Trip t) async {
  final b = offline.airport(t.to), now = DateTime.now(), l = landingOf(currentTrip(t));
  if (b == null || l == null) return;
  final was = zoneTime(b, l) ?? l;
  final x = await showTimePicker(context: context, initialTime: TimeOfDay(hour: was.hour, minute: was.minute), helpText: tr('Landing, time in {0}', [b.place]));
  if (x == null) return;
  final at = clockNear(b, x.hour, x.minute, l), off = offOf(currentTrip(t)) ?? departure(t);
  if (at == null) return;
  if (off != null && at.isBefore(off.add(const Duration(minutes: 10)))) {
    say(tr('That is before the take-off.'));
    return;
  }
  store.setTrip(sayLand(currentTrip(t), at, now));
}

/// When it lands or landed, to be put right by hand.
class LandingRow extends StatelessWidget {
  final Trip trip;
  const LandingRow(this.trip, {super.key});
  @override
  Widget build(BuildContext context) {
    final t = currentTrip(trip), b = offline.airport(t.to), l = landingOf(t);
    if (b == null || l == null) return const SizedBox.shrink();
    final at = clock(zoneTime(b, l) ?? l);
    // Many hours before, nobody knows the minute: a time from and a time to.
    final left = l.difference(DateTime.now()).inMinutes, give = t.said || t.landed > 0 || left < 120 ? 0 : math.max(10, (left * .035).round());
    String ten(int by) {
      final x = DateTime.fromMillisecondsSinceEpoch((l.millisecondsSinceEpoch / 600000 + by / 10).round() * 600000);
      return clock(zoneTime(b, x) ?? x);
    }
    return Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(Icons.flight_land_rounded, color: pal.accent, size: 26),
            const SizedBox(width: 10),
            Expanded(child: Text(t.landed > 0 ? tr('Landed at {0}, time in {1}', [at, b.place]) : give > 0 ? tr('Lands between {0} and {1}, time in {2}', [ten(-give), ten(give), b.place]) : tr('Lands at about {0}, time in {1}', [at, b.place]), style: txt(18, w: 700))),
            TextButton(onPressed: () => askLand(context, t), child: Text(tr('Change'), style: txt(15, w: 700, c: pal.accent))),
          ]),
          if (t.said && t.landed == 0)
            Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: () => store.setTrip(currentTrip(t).copy(due: 0, said: false)),
                    child: Text(tr('Your own time. Tap to let the app work it out again.'), style: txt(15, w: 600, c: pal.muted)))),
        ]));
  }
}

/// One's own place from the satellites of the phone, for the map and for On
/// board. Kept in the memory only, and read only while one asks for it.
class MyFix {
  static Here? here;
  static DateTime at = DateTime(2000);
  /// How exact the last one was, in metres, and when the search began.
  static double? within;
  static void set(Here h, [List<double>? raw]) {
    here = h;
    at = DateTime.now().subtract(Duration(seconds: raw != null && raw.length > 5 && raw[5].isFinite ? raw[5].round() : 0));
    if (raw != null) within = raw.length > 6 && raw[6].isFinite ? raw[6] : null;
    watcher.doubt(h.at, DateTime.now());
  }

  /// Green, yellow or red, and the same in words: whether one's own place has
  /// been found, and how good it is.
  static (Color, String) light(DateTime now) {
    final age = now.difference(at).inSeconds.abs(), m = within;
    if (here == null || age > 150) return (const Color(0xFFE5484D), tr('GPS: not found yet. Hold the phone at the window'));
    final how = m == null ? '' : ', ${tr('exact to {0}', [m < 995 ? '${math.max(5, (m / 5).round() * 5)} m' : '${(m / 1000).round()} km'])}';
    if (age > 30) return (const Color(0xFFE0A100), tr('GPS: last place {0} s ago', [age]));
    return m != null && m > 100 ? (const Color(0xFFE0A100), '${tr('GPS: weak')}$how') : (const Color(0xFF2FA84F), '${tr('GPS: your place is found')}$how');
  }

  static Here? fresh(DateTime now) => here != null && now.difference(at).inSeconds.abs() < 150 ? here : null;
}

/// What one wants to know in the air: how far it still is, how fast one flies
/// and how far one has come.
class AloftNow {
  final Trip trip;
  final Here here;
  final double toGo, flown;
  final double? kmh;

  /// From the satellites or from the plane itself, not worked out.
  final bool real;
  const AloftNow(this.trip, this.here, this.toGo, this.flown, this.kmh, this.real);

  static AloftNow? of(DateTime now) {
    final t = store.trips.where((t) => t.who.isEmpty && airOf(t, now) == Air.air).firstOrNull;
    if (t == null) return null;
    final a = offline.airport(t.from), b = offline.airport(t.to), d = departure(t), land = landingOf(t);
    if (a == null || b == null || d == null || land == null) return null;
    final fix = MyFix.fresh(now), p = watcher.of(watcher.asFav(t));
    final heard = p != null && !p.onGround && !Watcher.quiet(p, now) ? Here(p.atTime(now), kmh: (p.speedKt ?? 0) * 1.852, track: p.track) : null;
    final h = fix ?? heard ?? placeOf(t, now);
    if (h == null) return null;
    final off = offOf(t) ?? d.add(const Duration(minutes: untilOff)), min = land.difference(off).inMinutes;
    // Without a signal: the usual speed of this flight, a little more than its average.
    final usual = min < 20 ? null : distanceKm(a.at, b.at) / math.max(20, min - 14) * 60;
    return AloftNow(t, h, distanceKm(h.at, b.at), distanceKm(a.at, h.at), h.kmh ?? usual?.clamp(300, 980).toDouble(), fix != null || heard != null);
  }
}

/// Has my place been found? One coloured dot, and the answer beside it.
class GpsLight extends StatelessWidget {
  const GpsLight({super.key});
  @override
  Widget build(BuildContext context) {
    final (c, s) = MyFix.light(DateTime.now());
    return Row(children: [
      Container(width: 12, height: 12, margin: const EdgeInsetsDirectional.only(end: 7), decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
      Expanded(child: Text(s, style: txt(13, w: 600))),
    ]);
  }
}

/// The strip on the map while one flies.
class AloftStrip extends StatefulWidget {
  /// For the test pictures.
  final AloftNow? still;
  const AloftStrip({super.key, this.still});
  @override
  State<AloftStrip> createState() => _AloftStripState();
}

class _AloftStripState extends State<AloftStrip> with WidgetsBindingObserver {
  Timer? _t;
  static bool gps = false;
  bool _asking = false;
  String note = '';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _t = Timer.periodic(const Duration(seconds: 10), (_) => _tick());
    if (gps) _tick();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _t?.cancel();
    if (gps) unawaited(Native.locateStop());
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (gps && s == AppLifecycleState.paused) unawaited(Native.locateStop());
  }

  Future<void> _tick() async {
    if (!mounted) return;
    setState(() {});
    // Nobody looks at the map: the receiver rests.
    if (!gps || _asking || tab.value != 0 && ModalRoute.of(context)?.isFirst != false || WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) return;
    _asking = true;
    try {
      final l = await Native.locate(), t = AloftNow.of(DateTime.now())?.trip;
      if (l != null && t != null && (l.length < 6 || l[5] < 60)) {
        double? v(int i) => l[i].isNaN ? null : l[i];
        final h = Here(LatLon(l[0], l[1]), altM: v(2), kmh: v(3) == null ? null : v(3)! * 3.6, track: v(4));
        if (readPlace(t, h.at, altM: h.altM, kmh: h.kmh) == Air.ask) {
          note = tr('The satellites are disturbed here');
        } else {
          MyFix.set(h, l);
          note = '';
          final x = learn(t, readPlace(t, h.at, altM: h.altM, kmh: h.kmh), h.at, DateTime.now(), kmh: h.kmh);
          if (!identical(x, t)) store.setTrip(x);
        }
      }
    } catch (e) {
      gps = false;
      note = e == 'off' ? tr('Location is switched off on this phone') : tr('No permission for the location');
    } finally {
      _asking = false;
    }
    if (mounted) setState(() {});
  }

  void _satellites() {
    setState(() {
      gps = !gps;
      note = '';
      if (!gps) MyFix.here = null;
    });
    gps ? _tick() : unawaited(Native.locateStop());
  }

  @override
  Widget build(BuildContext context) {
    final n = widget.still ?? AloftNow.of(DateTime.now());
    if (n == null) return const SizedBox.shrink();
    Widget fact(String name, String v) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: txt(13, c: pal.muted)),
      FittedBox(fit: BoxFit.scaleDown, alignment: AlignmentDirectional.centerStart, child: Text(v, style: figure(18))),
    ]));
    return Material(
        color: pal.surface,
        elevation: 3,
        shadowColor: Colors.black45,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => go(OnboardScreen(trip: n.trip)),
            child: Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(14, 9, 4, 9),
                child: Row(children: [
                  Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      fact(tr('To go'), distText(n.toGo)),
                      const SizedBox(width: 8),
                      fact(tr('Speed'), n.kmh == null ? '–' : speedText(n.kmh! / 1.852)),
                      const SizedBox(width: 8),
                      fact(tr('Flown'), distText(n.flown)),
                    ]),
                    if (gps && note.isEmpty)
                      const GpsLight()
                    else
                      Text(note.isNotEmpty ? note : '${offline.flightLabel(n.trip.callsign)}: ${n.real ? tr('from the plane') : tr('Estimate')}', style: txt(13, w: 600, c: n.real ? pal.accent : pal.muted)),
                  ])),
                  if (Platform.isAndroid || widget.still != null)
                    IconButton(
                        onPressed: _satellites,
                        tooltip: gps ? tr('Stop using my location') : tr('Use my location'),
                        icon: Icon(gps ? Icons.my_location_rounded : Icons.location_searching_rounded, color: gps ? pal.accent : pal.muted)),
                ]))));
  }
}

/// On board, but is it flying? One tap answers; the satellites can do it too.
class TakeOffCard extends StatelessWidget {
  final Trip trip;

  /// Shown when the page can ask the satellites.
  final VoidCallback? satellites;
  const TakeOffCard(this.trip, {super.key, this.satellites});

  static bool needed(Trip t, DateTime now) {
    final d = departure(t), l = landingOf(t);
    if (t.who.isNotEmpty || d == null || l == null) return false;
    if (t.landed > 0) return false;
    if (now.isBefore(d.subtract(const Duration(minutes: 10))) || now.isAfter(l.add(const Duration(hours: 3)))) return false;
    final s = airOf(t, now);
    return s != Air.landed || t.off > 0;
  }

  Widget _two(Widget a, Widget b) => Row(children: [Expanded(child: a), const SizedBox(width: 10), Expanded(child: b)]);

  @override
  Widget build(BuildContext context) {
    final t = currentTrip(trip), now = DateTime.now(), s = airOf(t, now), a = offline.airport(t.from), late = shiftOf(t);
    if (!needed(t, now)) return const SizedBox.shrink();
    final land = landingOf(t)!, off = offOf(t);
    final landing = s == Air.landed || s == Air.air && now.isAfter(land);
    final title = landing
        ? tr('Have you landed?')
        : s == Air.air
            ? (off == null ? tr('In the air') : tr('Took off at {0}, time in {1}', [offText(t), a?.place ?? '']))
            : s == Air.ask ? tr('Have you taken off?') : tr('On board, not taken off yet');
    return Container(
        margin: const EdgeInsets.only(top: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(20), border: Border.all(color: pal.accent.withValues(alpha: .6), width: 1.5)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Icon(landing ? Icons.flight_land_rounded : s == Air.air ? Icons.flight_rounded : Icons.flight_takeoff_rounded, color: pal.accent, size: 26),
            const SizedBox(width: 10),
            Expanded(child: Text(title, style: txt(18, w: 700))),
            if (s == Air.air && !landing) TextButton(onPressed: () => askOff(context, t), child: Text(tr('Change'), style: txt(15, w: 700, c: pal.accent))),
          ]),
          if (!landing && late.inMinutes >= 10)
            Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(tr('{0} later than planned. All times have moved with it.', [leftText(late)]), style: txt(15, c: pal.muted))),
          if (s == Air.air && !landing) LandingRow(t),
          if (landing) ...[
            const SizedBox(height: 12),
            _two(BigButton('Yes', () => store.setTrip(t.copy(landed: _s(DateTime.now())))),
                BigButton('Not yet', () => store.setTrip(t.copy(due: _s(DateTime.now()) + 900, said: false, off: t.off > 0 ? t.off : _s(departure(t)!) + untilOff * 60)), quiet: true)),
            const SizedBox(height: 10),
            BigButton('Set the landing time', () => askLand(context, t), quiet: true),
          ] else if (s != Air.air) ...[
            if (s == Air.ground && a != null)
              Padding(padding: const EdgeInsets.only(top: 6), child: Text(tr('Your plane is still at {0}.', [a.shortName]), style: txt(15, c: pal.muted))),
            const SizedBox(height: 12),
            _two(BigButton(s == Air.ask ? 'Yes, just now' : 'Just took off', () => sayOff(t, DateTime.now())),
                BigButton('Earlier', () => askOff(context, t), quiet: true)),
            if (s == Air.ask) ...[const SizedBox(height: 10), BigButton('Not yet', () => sayNotYet(t), quiet: true)],
          ] else if (t.off > 0) ...[
            Align(
                alignment: AlignmentDirectional.centerStart,
                child: TextButton(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: () => sayNotYet(t), child: Text(tr('No, still on the ground'), style: txt(15, w: 600, c: pal.muted)))),
          ],
          if (satellites != null && Platform.isAndroid && s != Air.air && !landing) ...[
            const SizedBox(height: 10),
            BigButton('Let the satellites tell', satellites!, quiet: true, icon: Icons.satellite_alt_rounded),
          ],
        ]));
  }
}

/// One's own flight as a large card, before, in and after it.
/// Those who travel on the same plane as oneself.
List<String> withMe(Trip t) => {for (final x in store.trips) if (x.who.isNotEmpty && x.callsign == t.callsign && x.day == t.day && x.from == t.from) x.who}.toList();

/// At the airport or in the air with a flight of one's own: nobody is on two.
bool flyingNow(DateTime now) => store.trips.any((t) => t.who.isEmpty && const {Phase.airport, Phase.air}.contains(phaseOf(t, now)));

class MyFlightCard extends StatelessWidget {
  final Trip trip;

  /// Among the trips a tap opens the trip itself, and its menu is at hand.
  final Widget? menu;
  const MyFlightCard(this.trip, {super.key, this.menu});

  static List<Widget> _facts(List<(String, String)> l) => [
        for (var i = 0; i < l.length; i += 2) Padding(padding: const EdgeInsets.only(bottom: 8), child: Stats(l.sublist(i, math.min(i + 2, l.length)))),
      ];

  @override
  Widget build(BuildContext context) {
    final t = trip, now = DateTime.now(), p = phaseOf(t, now), s = airOf(t, now);
    final a = offline.airport(t.from)!, b = offline.airport(t.to)!, d = departure(t)!, land = landingOf(t)!;
    final h = placeOf(t, now), there = zoneTime(b, now), plane = watcher.of(watcher.asFav(t));
    final inside = now.isAfter(d) && s != Air.landed || s == Air.air;
    final head = s == Air.landed
        ? tr('Arrived in {0}', [b.place])
        : inside ? tr('You are on this flight') : '${offline.flightLabel(t.callsign)} ${untilText(d, now)}';
    final r = FlightRoute(a, b), whole = distanceKm(a.at, b.at);
    final done = h == null || whole == 0 ? 0.0 : s == Air.air ? (distanceKm(a.at, h.at) / whole).clamp(0.0, 1.0) : s == Air.landed ? 1.0 : 0.0;
    void open() => go(menu != null ? TimelineScreen(t.key) : s == Air.landed ? GateScreen.trip(t, arriving: true) : inside ? OnboardScreen(trip: t) : TimelineScreen(t.key));
    return Padding(
        padding: const EdgeInsets.only(top: 10),
        child: Material(
            color: pal.raised,
            borderRadius: BorderRadius.circular(24),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
                onTap: open,
                child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [Expanded(child: Text(head, style: txt(24, w: 700, c: pal.accent, h: 1.15))), if (menu != null) menu!]),
                      Text('${offline.flightLabel(t.callsign)}: ${tr('{0} to {1}', [a.place, b.place])}', style: txt(16, w: 600)),
                      if (plane != null && plane.callsign.length > 3 && plane.callsign != t.callsign) Text(tr('On the radio: {0}', [plane.callsign]), style: txt(16, w: 600, c: pal.muted)),
                      if (withMe(t) case final w when w.isNotEmpty) Text(tr('With you: {0}', [w.join(', ')]), style: txt(16, w: 600, c: pal.muted)),
                      const SizedBox(height: 12),
                      RouteLine(r, done, offline.shapeFor(plane?.type ?? '', plane?.category ?? 'A3'), size: 28),
                      const SizedBox(height: 10),
                      ..._facts([
                        if (!inside && s != Air.landed) (tr('Leaves'), t.dep),
                        if (s == Air.air) (tr('Lands in about'), leftText(land.isBefore(now) ? Duration.zero : land.difference(now))),
                        if (s == Air.air && h != null) (tr('To go'), distText(distanceKm((AloftNow.of(now)?.here ?? h).at, b.at))),
                        if (s == Air.air && h != null) (tr('Below you'), belowText(h.at)),
                        if (there != null && inside) (tr('Time in {0}', [b.place]), clock(there)),
                        if (t.seat.isNotEmpty && s != Air.landed) (tr('Seat'), t.seat),
                        if (!inside && s != Air.landed && t.gate.isNotEmpty) (tr('Gate'), t.gate),
                        if ((inside || s == Air.landed) && t.gateIn.isNotEmpty) (tr('Gate where you arrive'), t.gateIn),
                      ]),
                      if (s == Air.air && (plane == null || Watcher.quiet(plane, now))) ...[
                        Padding(padding: const EdgeInsets.only(top: 8), child: Text(t.fixAt > 0 ? tr('No signal from the plane here: worked out from the last place that was sure.') : tr('No signal from the plane here: worked out from the time you took off.'), style: txt(14, c: pal.muted))),
                        Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: TextButton.icon(
                                onPressed: () => go(LocateScreen(watcher.asFav(t), trip: t)),
                                icon: Icon(Icons.travel_explore_rounded, size: 20, color: pal.accent),
                                label: Text(tr('Where is it?'), style: txt(15, w: 700, c: pal.accent)))),
                      ],
                      TakeOffCard(t),
                      if (t.landed > 0) LandingRow(t),
                      if (p == Phase.arrived && s == Air.landed) ...[
                        const SizedBox(height: 12),
                        BigButton('Luggage and exit', () => go(GateScreen.trip(t, arriving: true)), icon: Icons.luggage_rounded),
                        DoorButton(b),
                      ],
                    ])))));
  }
}

/// A trip out of a followed flight, as far as it is known.
Trip? tripFrom(String callsign, Aircraft? p, DateTime now) {
  final r = p == null ? null : live.routeOf(p), l = offline.routes.find(callsign);
  final from = r?.from.icao ?? (l.length > 1 ? l.first : ''), to = r?.to.icao ?? (l.length > 1 ? l.last : '');
  final a = offline.airport(from);
  if (a == null || offline.airport(to) == null) return null;
  final flying = p != null && !p.onGround;
  final left = flying ? now.subtract(Duration(minutes: flownMinutes(distanceKm(a.at, p.at)).round() + untilOff)) : now;
  final z = zoneTime(a, left) ?? left;
  return Trip(callsign, dayKey(z), flying ? '${'${z.hour}'.padLeft(2, '0')}:${'${z.minute}'.padLeft(2, '0')}' : '', '', from, to,
      off: flying ? _s(left) + untilOff * 60 : 0);
}
