// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'rail.dart';
import '../rail.dart';
import '../app.dart';
import '../geo.dart';
import '../i18n.dart';
import '../way.dart';
import '../live.dart';
import '../offline.dart';
import '../people.dart';
import '../store.dart';
import '../ticket.dart' show dayKey;
import '../widgets.dart';
import 'aloft.dart';
import 'family.dart';
import 'find.dart';
import 'flight.dart';
import 'locate.dart';
import 'map_screen.dart';
import 'onboard.dart' show hereOf;
import 'timeline.dart';
import 'trips.dart';

class AirportsScreen extends StatelessWidget {
  const AirportsScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([store, tab]),
      builder: (context, _) {
        final favs = [
          for (final f in store.favs)
            if (f.kind == FavKind.airport)
              if (offline.airport(f.id) case final a?) a
        ];
        final c = mainCamera.centre;
        final near = offline.airports
            .where((a) => a.size == 3 && !favs.contains(a))
            .toList()
          ..sort((x, y) => distanceKm(x.at, c).compareTo(distanceKm(y.at, c)));
        return Page2('Airports', [
          const SizedBox(height: 8),
          BigButton('Find an airport', () => go(const FindScreen()),
              quiet: true, icon: Icons.search_rounded),
          if (favs.isNotEmpty) const Heading('Your airports'),
          for (final a in favs) AirportRow(a),
          const Heading('Near the middle of the map'),
          for (final a in near.take(15))
            AirportRow(a, note: distText(distanceKm(a.at, c))),
        ], back: false);
      });
}

/// Keeps track of followed flights and planes, and raises the alerts.
class Watcher extends ChangeNotifier {
  final Map<String, Aircraft> found = {};
  final Map<String, bool> _wasFlying = {};
  final Map<String, DateTime> _other = {};
  final List<String> said = [];
  String _handed = '';

  // --- Coming flights ---

  final Map<String, Favourite> _tripFavs = {};
  final Map<String, TripNews> news = {};
  final Set<String> _toldTrip = {};
  DateTime _tripAt = DateTime(2000), _spotAt = DateTime(2000);

  /// A coming flight, watched like any followed flight once its day is here.
  Favourite asFav(Trip t) => _tripFavs[t.key + t.arr + t.who + '${t.alert}'] ??=
      Favourite(FavKind.flight, t.callsign, who: t.who, alert: t.alert, arr: t.arr);

  Future<void> _trips(DateTime now) async {
    if (now.difference(_tripAt).inSeconds < 75) return;
    _tripAt = now;
    // Stamped in the passport from the landing on; moved out of the way once
    // the whole journey it belongs to is over.
    store.archive((t) => journeyOf(t).every((x) => phaseOf(x, now) == Phase.over));
    for (final (t, _) in together(store.trips)) {
      final d = departure(t);
      if (d == null || !activeTrip(t, now)) continue;
      if (now.isAfter(d.add(const Duration(hours: 6))) || of(asFav(t))?.onGround == false) {
        news.remove(t.key);
        continue;
      }
      final n = news[t.key] = await lookForPlane(t, inboundFor(t).toSet());
      final s = n.own != null
          ? '${offline.flightLabel(t.callsign)}: ${n.text(t)}'
          : n.inbound?.onGround == true
              ? n.text(t)
              : n.late != null ? tr('{0}: {1}. The plane that probably flies it is still on its way.', [offline.flightLabel(t.callsign), n.lateText]) : '';
      final what = n.own != null ? 'here' : n.late != null ? 'late' : 'in';
      if (s.isNotEmpty && t.alert && _toldTrip.add('${t.key}$what')) {
        said.add(s);
        say(s);
        if (!(Platform.isAndroid && store.watching)) Native.notify('KJT PilgrimWings', s);
      }
      notifyListeners();
    }
  }

  /// The moments Android should wake up for: a reminder the evening before,
  /// and six hours before departure to start looking for the aircraft.
  void _plan(DateTime now) {
    final l = <Map<String, dynamic>>[];
    if (store.watching) {
      for (final p in store.people) {
        final end = DateTime.tryParse(p.until);
        if (end == null) continue;
        for (final m in const [12, 9, 6]) {
          final day = addMonths(end, -m), at = DateTime(day.year, day.month, day.day, 10);
          if (at.isBefore(now)) continue;
          l.add({
            'at': at.millisecondsSinceEpoch,
            'title': p.kind == 'me' ? tr('Your passport ends in {0} months', [m]) : tr('The passport of {0} ends in {1} months', [p.name, m]),
            'body': tr('Many countries want six months more than your trip. Renew it in time.')
          });
        }
      }
      for (final r in store.rails) {
        final d = railLeaves(r);
        if (d == null) continue;
        for (final (at, soon) in [(DateTime(phoneTime(d).year, phoneTime(d).month, phoneTime(d).day - 1, 18), false), (d.subtract(const Duration(minutes: 60)), true)]) {
          if (at.isBefore(now)) continue;
          l.add({
            'at': at.millisecondsSinceEpoch,
            'title': soon ? tr('Your train leaves in an hour') : tr('Tomorrow: {0} to {1}', [railName(r), r.to]),
            'body': tr('Leaves {0} at {1}', [r.from, r.dep])
          });
        }
      }
      for (final (t, all) in together(store.trips)) {
        final d = departure(t);
        if (d == null || !t.alert || d.isBefore(now)) continue;
        final eve = DateTime(phoneTime(d).year, phoneTime(d).month, phoneTime(d).day - 1, 18);
        final n = offline.flightLabel(t.callsign), to = offline.airport(t.to)?.place ?? t.to;
        if (eve.isAfter(now)) {
          l.add({
            'at': eve.millisecondsSinceEpoch,
            'title': tr('Tomorrow: {0} to {1}', [n, to]),
            'body': '${tr('Leaves {0} at {1}', [offline.airport(t.from)?.place ?? t.from, t.dep])}${whoText(all).isEmpty ? '' : ' (${whoText(all)})'}'
          });
        }
        // Found on the ground, one's place is found much faster in the air.
        final board = d.subtract(const Duration(minutes: 25));
        if (all.any((x) => x.who.isEmpty) && board.isAfter(now)) {
          l.add({
            'at': board.millisecondsSinceEpoch,
            'title': tr('Soon on board: {0}', [n]),
            'body': tr('Open the map in PilgrimWings and switch on your location before take-off. Then it is found much faster in the air.')
          });
        }
        final start = d.subtract(const Duration(hours: 6));
        if (start.isAfter(now)) {
          l.add({'at': start.millisecondsSinceEpoch, 'item': _tripItem(t, d)});
        }
      }
    }
    for (final t in store.trips) {
      if (t.wake > 0 && t.wakeAt * 1000 > now.millisecondsSinceEpoch) {
        l.add({
          'at': t.wakeAt * 1000,
          'wake': {'title': tr('Wake up'), 'body': tr('Good morning! You land in about {0}.', [leftText(Duration(minutes: t.wake))]), 'sound': store.wakeSound}
        });
      }
    }
    // The flight itself, to be seen at any time. It needs no internet.
    if (store.background && store.notice > 0) {
      for (final (t, all) in together(store.trips)) {
        final d = departure(t), a = offline.airport(t.from);
        if (d == null || a == null || !t.alert || t.dep.isEmpty) continue;
        final until = d.add(const Duration(minutes: 20));
        if (until.isBefore(now)) continue;
        l.add({'at': d.subtract(Duration(days: store.notice)).millisecondsSinceEpoch, 'card': flightCard(t, whoText(all), a, d, until, news[t.key]?.lateText ?? '')});
      }
    }
    final s = '$l';
    if (s == _planned) return;
    _planned = s;
    Native.plan(l, store.backup);
  }

  /// What the notification of a flight says, on the clock of its airport.
  static Map<String, dynamic> flightCard(Trip t, String who, Airport a, DateTime d, DateTime until, String late) {
    String at(DateTime x) => clock(zoneTime(a, x) ?? x);
    final to = offline.airport(t.to)?.place ?? t.to, day = DateTime.parse(t.day);
    final gate = t.gate.isEmpty ? '' : tr('Gate {0}', [t.gate]), seat = t.seat.isEmpty ? '' : tr('Seat {0}', [t.seat]);
    final port = tr('Be at {0}', [a.shortName]);
    return {
      'id': t.key,
      'when': d.millisecondsSinceEpoch,
      'until': until.millisecondsSinceEpoch,
      'title': '${offline.flightLabel(t.callsign)}: ${tr('{0} to {1}', [a.place, to])}',
      'body': [shortDay(day), at(d), gate, late].where((x) => x.isNotEmpty).join(', '),
      'more': [
        '${shortDay(day)}, ${at(d)}${who.isEmpty ? '' : ' ($who)'}',
        [gate, seat].where((x) => x.isNotEmpty).join(', '),
        late,
        if (t.home != null) '${tr('Leave home')}: ${at(d.subtract(Duration(minutes: leadMinutes(t) + roadMinutes(t)!)))}',
        '$port: ${at(d.subtract(Duration(minutes: leadMinutes(t))))}',
      ].where((x) => x.isNotEmpty).join('\n'),
    };
  }

  /// Null until the first time: a card from before may still be there.
  String? _planned;

  Map<String, dynamic> _tripItem(Trip t, DateTime d) {
    final a = offline.airport(t.from), b = offline.airport(t.to);
    return {
      'what': 'callsign',
      'id': t.callsign,
      'name': t.who.isNotEmpty ? t.who : offline.flightLabel(t.callsign),
      if (b != null) ...{'place': b.place, 'lat': b.lat, 'lon': b.lon},
      if (a != null) ...{
        'dep': d.millisecondsSinceEpoch,
        'fromPlace': a.place,
        'fromLat': a.lat,
        'fromLon': a.lon,
        'inbound': inboundFor(t),
      }
    };
  }

  // --- Aircraft to point out near an airport ---

  final Map<String, DateTime> _spotted = {};

  static bool spotMatch(String want, Aircraft a) => switch (want) {
        'military' => a.military,
        'emergency' => a.emergency != null,
        _ => a.type.startsWith(want)
      };

  Future<void> _spots(DateTime now) async {
    if (now.difference(_spotAt).inSeconds < 90) return;
    _spotAt = now;
    _spotted.removeWhere((_, t) => now.difference(t).inHours >= 3);
    for (final f in store.favs) {
      if (f.kind != FavKind.airport || f.spot.isEmpty) continue;
      final p = offline.airport(f.id);
      if (p == null) continue;
      for (final a in await live.around(p.at, 33)) {
        for (final w in f.spot) {
          if (!spotMatch(w, a) || _spotted.containsKey('${a.hex}$w')) continue;
          _spotted['${a.hex}$w'] = now;
          final what = w == 'military'
              ? tr('A military aircraft ({0})', [offline.typeName(a.type)])
              : w == 'emergency'
                  ? tr('{0} with an emergency signal', [a.callsign.isEmpty ? a.reg : offline.flightLabel(a.callsign)])
                  : 'A ${offline.typeName(a.type)}${offline.airlineOf(a.callsign) == null ? '' : ' of ${offline.airlineOf(a.callsign)!.name}'}';
          final s = tr('{0} is near {1}', [what, p.place]);
          said.add(s);
          say(s);
          Native.notify('KJT PilgrimWings', s);
        }
      }
    }
  }

  /// Gives Android the flights with an alert, whenever that list changes.
  void hand() {
    if (!Platform.isAndroid || store.state != StoreState.ready) return;
    final today = DateTime.now();
    _plan(today);
    final l = <Map<String, dynamic>>[];
    // Whoever sits in the plane need not be told that it flies.
    final inside = {for (final t in store.trips) if (t.who.isEmpty && airOf(t, today) == Air.air) t.callsign};
    if (store.watching) {
      for (final (t, _) in together(store.trips)) {
        if (inside.contains(t.callsign)) continue;
        final d = departure(t);
        if (d != null && t.alert && activeTrip(t, today)) l.add(_tripItem(t, d));
      }
      for (final f in store.favs) {
        if (!f.alert || f.kind == FavKind.airport || inside.contains(f.id) || l.any((x) => x['id'] == f.id)) continue;
        final a = of(f), r = a == null ? null : live.routeOf(a);
        final flight = f.kind == FavKind.flight;
        l.add({
          'what': flight ? 'callsign' : 'reg',
          'id': f.id,
          'name': f.who.isNotEmpty ? f.who : flight ? offline.flightLabel(f.id) : f.id,
          if (r != null && r.sure) ...{'place': r.to.place, 'lat': r.to.lat, 'lon': r.to.lon}
        });
      }
    }
    final now = '$l${store.backup}';
    if (now == _handed) return;
    if (l.isEmpty && _handed.isEmpty) return;
    _handed = now;
    Native.watch(l, store.backup);
  }

  /// The app is in front again: the notification of the flight is put back, also
  /// after somebody has just allowed notifications.
  void again() {
    _planned = null;
    hand();
  }

  final Set<String> checked = {};
  Timer? _t;
  int _i = 0;
  bool _busy = false;

  void start() {
    live.useBackup = store.backup;
    live.useWeather = store.weather;
    recall(DateTime.now());
    _t ??= Timer.periodic(const Duration(seconds: 10), (_) => step());
    store.addListener(hand);
    hand();
  }

  void stop() {
    store.removeListener(hand);
    _t?.cancel();
    _t = null;
  }

  Future<void> step() async {
    live.useBackup = store.backup;
    live.useWeather = store.weather;
    hand();
    if (Platform.isAndroid && store.state == StoreState.ready) MyWay.take(await Native.wayTake(), DateTime.now());
    if (_busy || store.state != StoreState.ready) return;
    final now = DateTime.now();
    findMine(now);
    wakes(now);
    final l = [
      for (final f in store.favs) if (f.kind != FavKind.airport) f,
      for (final (t, _) in together(store.trips))
        if (activeTrip(t, now) && store.fav(FavKind.flight, t.callsign) == null) asFav(t)
    ];
    if (l.isEmpty) {
      _busy = true;
      try {
        await _trips(now);
        await _spots(now);
      } finally {
        _busy = false;
      }
      return;
    }
    // Flights with an alert are asked about first and more often.
    final eager = [for (final f in l) if (f.alert) f];
    final from = eager.isNotEmpty && _i.isEven ? eager : l;
    final f = from[(_i ~/ 2) % from.length];
    _i++;
    _busy = true;
    try {
      final hex = guessed['${f.kind.name}:${f.id}'];
      final a = hex != null
          ? await live.byHex(hex)
          : f.kind == FavKind.flight
              ? await live.byCallsign(f.id)
              : await live.byReg(f.id);
      take(f, a);
      if (a == null && hex == null) await _byRadio(f, now);
      await _trips(now);
      await _spots(now);
    } finally {
      _busy = false;
    }
  }

  void take(Favourite f, Aircraft? a) {
    final k = '${f.kind.name}:${f.id}';
    if (live.problem == null) checked.add(k);
    if (a == null) {
      // Over the sea and in many countries nobody hears a plane. One that was up
      // is up until it must have landed.
      final old = found[k], now = DateTime.now();
      if (old != null && now.difference(old.seen).inMinutes > 5 && !stillUp(old, now)) {
        found.remove(k);
        store.lastSeen.remove(k);
      }
      notifyListeners();
      return;
    }
    found[k] = a;
    final flying = !a.onGround, was = _wasFlying[k];
    if (was == null) {
      _wasFlying[k] = flying;
    } else if (was != flying) {
      // One wrong signal is not enough: two in a row are.
      if (_other[k] == a.seen) {
        // The same message again says nothing new.
      } else if (_other.containsKey(k)) {
        _other.remove(k);
        _wasFlying[k] = flying;
        if (f.alert) {
          final name = f.who.isNotEmpty
              ? f.who
              : f.kind == FavKind.flight ? offline.flightLabel(f.id) : f.id;
          final s = flying ? tr('{0} has taken off', [name]) : tr('{0} has landed', [name]);
          said.add(s);
          say(s);
          // On Android the background watcher sends the notification itself.
          if (!(Platform.isAndroid && store.watching)) Native.notify('KJT PilgrimWings', s);
        }
      } else {
        _other[k] = a.seen;
      }
    } else {
      _other.remove(k);
    }
    heard(a, DateTime.now());
    _keep(k, a);
    notifyListeners();
  }

  /// Silent, but by its speed and its way it cannot have landed yet.
  static bool stillUp(Aircraft a, DateTime now) {
    final quiet = now.difference(a.seen), v = (a.speedKt ?? 0) * 1.852;
    if (a.onGround || v < 150 || quiet.inHours >= 18) return false;
    final r = live.routeOf(a);
    // It slows down before it lands: some minutes more.
    if (r != null && r.sure) return quiet.inMinutes < distanceKm(a.at, r.to.at) / v * 60 + 12;
    return quiet.inMinutes < 90;
  }

  /// Silent for longer than a moment.
  static bool quiet(Aircraft a, DateTime now) => !a.onGround && now.difference(a.seen).inMinutes >= 5;

  /// The planes of flights found by their way and not by their number.
  final Map<String, String> guessed = {};
  bool isGuess(Favourite f) => guessed.containsKey('${f.kind.name}:${f.id}');

  /// The plane found for this flight, although it calls itself something else.
  bool isPlane(Trip t, Aircraft a) => guessed['${FavKind.flight.name}:${t.callsign}'] == a.hex;
  final Set<String> _not = {};

  /// One's own plane under another number: among the planes that are loaded
  /// already, the only one of the same airline that is close to where it should
  /// be and flies the same way. Nobody is asked for it.
  /// Moves "Wake me" with the landing. On Android the phone itself rings.
  void wakes(DateTime now) {
    for (final t in [...store.trips]) {
      if (t.wake == 0) continue;
      final (x, rang) = wakeOf(t, now);
      if (!identical(x, t)) store.setTrip(x);
      if (rang && !Platform.isAndroid) {
        final s = tr('Good morning! You land in about {0}.', [leftText(Duration(minutes: t.wake))]);
        said.add(s);
        say(s);
        Native.notify('KJT PilgrimWings', s);
      }
    }
  }

  void findMine(DateTime now) {
    for (final t in store.trips) {
      if (t.who.isNotEmpty || t.callsign.length < 4 || airOf(t, now) != Air.air) continue;
      final f = asFav(t), old = of(f), a = offline.airport(t.from), b = offline.airport(t.to), h = placeOf(t, now);
      if (old != null && !quiet(old, now) || a == null || b == null || h == null) continue;
      final sure = t.fixAt > 0 ? now.difference(DateTime.fromMillisecondsSinceEpoch(t.fixAt * 1000)).inMinutes.abs() : 999;
      // On a long way the estimate can be hundreds of kilometres off.
      final m = pickMine(live.planes.values.where((p) => !_not.contains(p.hex)), t.callsign, a, b, h.at, math.min((distanceKm(a.at, b.at) * .06).clamp(300.0, 650.0), 80 + 2.0 * sure), now);
      if (m == null) continue;
      guess(f, m);
      heard(m, now);
    }
  }

  final Map<String, DateTime> _asked = {};

  /// A flight in the air that nobody hears by its number: all names this airline
  /// uses on this way, in one question.
  Future<void> _byRadio(Favourite f, DateTime now) async {
    if (f.kind != FavKind.flight || live.problem != null) return;
    final t = store.trips.where((t) => t.callsign == f.id && airOf(t, now) == Air.air).firstOrNull;
    final a = offline.airport(t?.from ?? ''), b = offline.airport(t?.to ?? '');
    if (t == null || a == null || b == null || now.difference(_asked[f.id] ?? DateTime(2000)).inMinutes.abs() < 6) return;
    _asked[f.id] = now;
    final l = await live.byCallsigns(radioNames(f.id, a, b)), h = placeOf(t, now);
    if (h == null) return;
    final m = pickMine(l.where((p) => !_not.contains(p.hex)), f.id, a, b, h.at, (distanceKm(a.at, b.at) * .1).clamp(400.0, 1000.0), now);
    if (m == null) return;
    guess(f, m);
    heard(m, now);
  }

  /// The satellites know better: the plane that was taken for one's own is
  /// somewhere else.
  void doubt(LatLon me, DateTime now) {
    for (final t in store.trips) {
      final k = '${FavKind.flight.name}:${t.callsign}', a = found[k];
      if (t.who.isNotEmpty || a == null || guessed[k] != a.hex || quiet(a, now) || distanceKm(a.atTime(now), me) < 100) continue;
      _not.add(a.hex);
      store.onRadio.remove(t.callsign);
      guessed.remove(k);
      found.remove(k);
      store.lastSeen.remove(k);
      notifyListeners();
    }
  }

  void guess(Favourite f, Aircraft a) {
    final k = '${f.kind.name}:${f.id}';
    guessed[k] = a.hex;
    if (f.kind == FavKind.flight && a.callsign.isNotEmpty && a.callsign != f.id) {
      if (store.onRadio.length > 60) store.onRadio.remove(store.onRadio.keys.first);
      store.onRadio[f.id] = a.callsign;
    }
    found[k] = a;
    checked.add(k);
    _keep(k, a);
    notifyListeners();
  }

  /// The last sign of a plane is kept on this device, so that the app still
  /// knows it after it was closed.
  void _keep(String k, Aircraft a) {
    if (a.onGround) {
      guessed.remove(k);
      if (store.lastSeen.remove(k) != null) store.save();
      return;
    }
    final o = store.lastSeen[k], at = a.seen.millisecondsSinceEpoch;
    if (o is Map && at - (o['at'] as num? ?? 0) < 120000) return;
    store.lastSeen[k] = {
      'x': a.hex, 'c': a.callsign, 'r': a.reg, 't': a.type, 'g': a.category, 'p': [a.lat, a.lon],
      'h': a.altFt, 'v': a.speedKt, 'd': a.track, 'at': at, if (guessed.containsKey(k)) 'q': 1, //
    };
    store.save();
  }

  /// After the start: the planes that are still up, from their last sign.
  void recall(DateTime now) {
    for (final e in store.lastSeen.entries.toList()) {
      try {
        final j = e.value as Map, p = j['p'] as List;
        final a = Aircraft('${j['x']}')
          ..callsign = '${j['c']}'
          ..reg = '${j['r']}'
          ..type = '${j['t']}'
          ..category = '${j['g']}'
          ..lat = (p[0] as num).toDouble()
          ..lon = (p[1] as num).toDouble()
          ..altFt = (j['h'] as num?)?.round()
          ..speedKt = (j['v'] as num?)?.toDouble()
          ..track = (j['d'] as num?)?.toDouble()
          ..seen = DateTime.fromMillisecondsSinceEpoch((j['at'] as num).toInt());
        if (now.difference(a.seen).inMinutes < 5 || stillUp(a, now)) {
          found.putIfAbsent(e.key, () => a);
          if (j['q'] == 1) guessed[e.key] = a.hex;
          _wasFlying.putIfAbsent(e.key, () => true);
          continue;
        }
      } catch (_) {
        // A sign that cannot be read is no sign.
      }
      store.lastSeen.remove(e.key);
    }
  }

  Aircraft? of(Favourite f) => found['${f.kind.name}:${f.id}'];
  bool looked(Favourite f) => checked.contains('${f.kind.name}:${f.id}');
}

final watcher = Watcher();

class FavouritesScreen extends StatefulWidget {
  const FavouritesScreen({super.key});
  @override
  State<FavouritesScreen> createState() => _FavouritesScreenState();
}

class _FavouritesScreenState extends State<FavouritesScreen> {
  String? tag;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([store, watcher, live]),
      builder: (context, _) {
        final used = {for (final f in store.favs) ...f.tags};
        if (tag != null && !used.contains(tag)) tag = null;
        bool ok(Favourite f) => tag == null || f.tags.contains(tag);
        List<Favourite> of(FavKind k) =>
            [for (final f in store.favs) if (f.kind == k && ok(f)) f];
        final now = DateTime.now();
        // The flights of the trips stand here by themselves, and only once.
        final own = [for (final t in store.trips) if (t.who.isEmpty && !const {Phase.before, Phase.over}.contains(phaseOf(t, now))) t]
          ..sort((a, b) => departure(a)!.compareTo(departure(b)!));
        final theirs = {for (final t in store.trips) if (t.who.isNotEmpty && !own.any((o) => o.callsign == t.callsign && o.day == t.day && o.from == t.from) && !const {Phase.before, Phase.over}.contains(phaseOf(t, now))) '${t.callsign} ${t.who}': t}.values.toList();
        final once = {for (final t in own) t.callsign, for (final t in theirs) t.callsign};
        final all = [for (final f in of(FavKind.flight)) if (!once.contains(f.id)) f], planes = of(FavKind.plane);
        final loved = [for (final f in all) if (f.who.isNotEmpty) f], flights = [for (final f in all) if (f.who.isEmpty) f];
        final ports = of(FavKind.airport);
        return Page2('Favourites', [
          if (used.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  Chip2('All', tag == null, () => setState(() => tag = null)),
                  for (final t in used)
                    Chip2(t, tag == t, () => setState(() => tag = t)),
                ])),
          if (tag == null && own.isNotEmpty) ...[
            Heading(own.length == 1 ? 'My flight' : 'My flights'),
            for (final t in own) MyFlightCard(t),
          ],
          if (store.favs.isEmpty && own.isEmpty && theirs.isEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 24),
                child: Text(
                    tr('Tap a plane on the map and choose Follow. Flights, aircraft and airports you follow are kept here, only on this phone.'),
                    style: txt(17, c: pal.muted))),
          if (loved.isNotEmpty || tag == null && theirs.isNotEmpty) const Heading('Family and friends'),
          if (tag == null) for (final t in theirs) _fav(context, watcher.asFav(t), trip: t),
          for (final f in loved) _fav(context, f),
          if (flights.isNotEmpty) Heading(once.isEmpty && loved.isEmpty ? 'Flights' : 'Other flights'),
          for (final f in flights) _fav(context, f),
          if (planes.isNotEmpty) const Heading('Planes'),
          for (final f in planes) _fav(context, f),
          if (ports.isNotEmpty) const Heading('Airports'),
          for (final f in ports)
            if (offline.airport(f.id) case final a?)
              AirportRow(a, note: f.tags.isEmpty ? null : f.tags.first),
        ],
            back: false,
            action: SquareButton(
                Icons.add_rounded, tr('Add a favourite'), () => go(const FindScreen()),
                on: true));
      });

  Widget _fav(BuildContext context, Favourite f, {Trip? trip}) {
    final a = watcher.of(f);
    final r = a == null ? null : live.routeOf(a);
    final now = DateTime.now(), silent = a != null && Watcher.quiet(a, now);
    final where = a == null ? null : silent ? hereOf(a, r, now).at : a.atTime(now);
    final left = a == null ? null : r?.timeLeft(a, where!);
    final line = f.kind == FavKind.flight ? offline.airlineOf(f.id) : null;
    final title = f.kind == FavKind.flight
        ? '${line?.name ?? ''} ${offline.flightLabel(f.id)}'.trim()
        : f.id;
    final pickup = a == null ? '' : pickupText(f, a, DateTime.now());
    final status = a == null
        ? trip != null
            ? switch (airOf(trip, DateTime.now())) {
                Air.landed => tr('Arrived in {0}', [offline.airport(trip.to)?.place ?? trip.to]),
                Air.air => tr('In the air by the timetable'),
                _ => tripWhen(trip),
              }
            : live.problem != null ? tr('No internet, so nobody can say')
            : watcher.looked(f) ? tr('No signal now: on the ground or out of reach') : tr('Checking')
        : a.onGround ? tr('On the ground')
        : Watcher.quiet(a, DateTime.now()) ? tr('In the air, last heard {0} ago', [leftText(DateTime.now().difference(a.seen))])
        : left == null ? tr('In the air') : tr('Lands in about {0}', [leftText(left)]);
    return Dismissible(
        key: ValueKey('${f.kind.name}${f.id}${f.who}'),
        // The flight of a trip belongs to the trip.
        direction: trip != null ? DismissDirection.none : DismissDirection.endToStart,
        background: Container(
            alignment: Alignment.centerRight,
            child: Text(tr('Remove'), style: txt(16, w: 700))),
        onDismissed: (_) {
          final at = store.favs.indexOf(f);
          store.change(() => store.favs.remove(f));
          sayUndo(tr('Removed'), () => store.change(() => store.favs.insert(at.clamp(0, store.favs.length), f)));
        },
        child: InkWell(
            onTap: () => a != null ? go(FlightScreen(a)) : trip != null ? go(TimelineScreen(trip.key)) : _edit(context, f),
            onLongPress: trip != null ? null : () => _edit(context, f),
            child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: pal.line))),
                child: Column(children: [
                  Row(children: [
                    PlaneIcon(offline.shapeFor(a?.type ?? '', a?.category ?? 'A3'),
                        size: 34, color: a == null ? pal.edge : pal.accent),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(f.who.isNotEmpty ? f.who : title, style: txt(17, w: 700)),
                          if (f.who.isNotEmpty) Text(title, style: txt(14, c: pal.muted)),
                          if (watcher.isGuess(f) && a != null) Text(tr('Probably this flight: same airline, same way'), style: txt(14, c: pal.muted)),
                          Text([status, ...f.tags].join(', '),
                              style: txt(14, c: a == null ? pal.muted : pal.accent, w: 600)),
                        ])),
                    if (f.alert)
                      Icon(Icons.notifications_active_rounded, size: 20, color: pal.muted),
                  ]),
                  if (a != null && r != null)
                    Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: RouteLine(r, r.progress(where!),
                            offline.shapeFor(a.type, a.category),
                            size: 26)),
                  if (f.arr.isNotEmpty && a != null && r != null && left != null)
                    Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(lateText(r.to, f.arr, DateTime.now().add(left)),
                                style: txt(15, w: 700, c: pal.accent)))),
                  if (pickup.isNotEmpty) PickupNote(pickup),
                  Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: Wrap(children: [
                        TextButton.icon(
                            onPressed: () => locate(f, trip: trip),
                            icon: Icon(Icons.travel_explore_rounded, size: 20, color: pal.accent),
                            label: Text(tr('Where is it?'), style: txt(15, w: 700, c: pal.accent))),
                        if (trip == null && f.kind == FavKind.flight && f.who.isEmpty && !flyingNow(now))
                          TextButton.icon(
                              onPressed: () => _mine(f, a),
                              icon: Icon(Icons.airline_seat_recline_normal_rounded, size: 20, color: pal.accent),
                              label: Text(tr('Are you on this flight?'), style: txt(15, w: 700, c: pal.accent))),
                      ])),
                ]))));
  }

  /// Into the trips with it. What nobody knows is asked on the page.
  Future<void> _mine(Favourite f, Aircraft? a) async {
    final t = tripFrom(f.id, a, DateTime.now());
    if (t == null || t.dep.isEmpty) return go(TripEdit(draft: t ?? Trip(f.id, dayKey(DateTime.now()), '', f.arr, '', '')));
    final n = await saveChecked(context, [t]);
    if (n != null) say(tr('Now in your trips'));
  }

  void _edit(BuildContext context, Favourite f) => showModalBottomSheet<void>(
      context: context,
      backgroundColor: pal.surface,
      showDragHandle: true,
      builder: (_) => ListenableBuilder(
          listenable: store,
          builder: (_, __) => SafeArea(
              child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(f.kind == FavKind.flight ? offline.flightLabel(f.id) : f.id,
                            style: txt(22, w: 700)),
                        const Heading('Your tags'),
                        TagPicker(f),
                        const SizedBox(height: 8),
                        JourneySettings(f),
                      ])))));
}
