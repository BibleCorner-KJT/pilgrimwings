import 'app.dart';
import 'geo.dart';
import 'live.dart';
import 'offline.dart';
import 'store.dart';

/// One moment of a flight, always on the clock of the destination, so that
/// the times run in order.
class Step {
  final String label;
  final DateTime at;
  final Airport place;
  final bool done;

  /// True when the app saw it happen; otherwise it is worked out.
  final bool seen;
  const Step(this.label, this.at, this.place, this.done, this.seen);

  String get time => '${seen ? '' : 'about '}${clock(zoneTime(place, _round(at)) ?? at)}';
  DateTime _round(DateTime t) => seen
      ? t
      : DateTime.fromMillisecondsSinceEpoch((t.millisecondsSinceEpoch / 300000).round() * 300000);
}

/// Gate, take-off, halfway, descent and landing. Empty when the route is not
/// certain or the aircraft has not left.
List<Step> timeline(FlightRoute r, Aircraft a, LatLon p, DateTime now) {
  final left = r.timeLeft(a, p);
  if (left == null) return const [];
  final km = distanceKm(r.from.at, p);
  final v = (a.speedKt ?? 400) * 1.852;
  final kmh = km > 300 ? v.clamp(720.0, 1000.0) : v.clamp(280.0, 1000.0);
  final off = a.tookOff ?? now.subtract(Duration(minutes: (km / kmh * 60 + 4).round()));
  final land = now.add(left);
  final all = land.difference(off);
  final half = off.add(all ~/ 2);
  final down = land.subtract(Duration(minutes: r.km > 700 ? 25 : r.km > 300 ? 18 : 11));
  return [
    Step('Left the gate', a.leftGate ?? off.subtract(const Duration(minutes: 15)), r.to, true,
        a.leftGate != null),
    Step('Took off', off, r.to, true, a.tookOff != null),
    Step('Halfway', half, r.to, !half.isAfter(now), false),
    Step('Starts to descend', down, r.to, !down.isAfter(now), false),
    Step('Lands', land, r.to, false, false),
  ];
}

/// The flight in plain words, for a message to family.
String shareText(Aircraft a, {String who = ''}) {
  final now = DateTime.now(), p = a.atTime(now), r = live.routeOf(a);
  final line = offline.airlineOf(a.callsign)?.name;
  final name = [
    if (line != null) line,
    a.callsign.isEmpty ? a.reg : offline.flightLabel(a.callsign)
  ].join(' ');
  final city = offline.cityNear(p);
  final sure = r != null && r.sure;
  return [
    if (who.isNotEmpty) '$who is on $name.' else '$name.',
    if (sure) '${r.from.place} (${r.from.code}) to ${r.to.place} (${r.to.code}).',
    if (a.onGround)
      'On the ground${city == null ? '' : ' near $city'}.'
    else
      'In the air${city == null ? '' : ' near $city'}, ${altText(a.altFt)}, ${speedText(a.speedKt)}.',
    if (sure && landingText(r, a, p, now).isNotEmpty) 'Lands ${landingText(r, a, p, now)}.',
    'Estimate from public live data at ${clock(now)}, made with Safe Travels.'
  ].join(' ');
}

/// The arrival time on the ticket for a flight, from a followed flight or
/// from a coming flight of these days.
String ticketFor(Aircraft a, DateTime now) {
  final f = store.fav(FavKind.flight, a.callsign) ?? store.fav(FavKind.plane, a.reg);
  if (f != null && f.arr.isNotEmpty) return f.arr;
  for (final t in store.trips) {
    final d = DateTime.tryParse(t.day);
    if (t.callsign == a.callsign && d != null && now.difference(d).inHours.abs() < 48) return t.arr;
  }
  return '';
}
