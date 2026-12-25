// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'i18n.dart';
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

  String get time => '${seen ? '' : tr('about ')}${clock(zoneTime(place, _round(at)) ?? at)}';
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
    Step(tr('Left the gate'), a.leftGate ?? off.subtract(const Duration(minutes: 15)), r.to, true,
        a.leftGate != null),
    Step(tr('Took off'), off, r.to, true, a.tookOff != null),
    Step(tr('Halfway'), half, r.to, !half.isAfter(now), false),
    Step(tr('Starts to descend'), down, r.to, !down.isAfter(now), false),
    Step(tr('Lands'), land, r.to, false, false),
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
    if (who.isNotEmpty) tr('{0} is on {1}.', [who, name]) else '$name.',
    if (sure) tr('{0} ({1}) to {2} ({3}).', [r.from.place, r.from.code, r.to.place, r.to.code]),
    if (a.onGround)
      tr('On the ground{0}.', [city == null ? '' : tr(' near {0}', [city])])
    else
      tr('In the air{0}, {1}, {2}.', [city == null ? '' : tr(' near {0}', [city]), altText(a.altFt), speedText(a.speedKt)]),
    if (sure && landingText(r, a, p, now).isNotEmpty) tr('Lands {0}.', [landingText(r, a, p, now)]),
    tr('Estimate from public live data at {0}, made with Safe Travels.', [clock(now)])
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
