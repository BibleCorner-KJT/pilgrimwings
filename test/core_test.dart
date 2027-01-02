// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:safe_travels/screens/credits.dart';
import 'package:safe_travels/screens/aloft.dart';
import 'package:safe_travels/screens/official.dart';
import 'package:safe_travels/ride.dart';
import 'package:safe_travels/traveller.dart';
import 'package:safe_travels/rail.dart';
import 'package:safe_travels/radio.dart';
import 'package:safe_travels/net.dart';
import 'package:safe_travels/chess_ai.dart';
import 'package:safe_travels/morris.dart';
import 'package:safe_travels/sudoku.dart';
import 'package:safe_travels/solitaire.dart';
import 'package:safe_travels/wordgrid.dart';
import 'package:safe_travels/screens/words.dart';
import 'package:safe_travels/screens/journey.dart';
import 'package:safe_travels/address.dart';
import 'package:safe_travels/metro.dart';
import 'package:safe_travels/cockpit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_travels/airline_colors.dart';
import 'package:safe_travels/app.dart';
import 'package:safe_travels/chess.dart';
import 'package:safe_travels/cities.dart';
import 'package:safe_travels/clash.dart';
import 'package:safe_travels/road.dart';
import 'package:safe_travels/streets.dart';
import 'package:safe_travels/town.dart';
import 'package:safe_travels/facts.dart';
import 'package:safe_travels/screens/board.dart';
import 'package:safe_travels/screens/spot.dart';
import 'package:safe_travels/screens/way.dart';
import 'package:safe_travels/cover.dart';
import 'package:safe_travels/feasts.dart';
import 'package:safe_travels/geo.dart';
import 'package:safe_travels/mine.dart';
import 'package:safe_travels/ground.dart';
import 'package:safe_travels/pilgrim.dart';
import 'package:safe_travels/screens/passport.dart';
import 'package:safe_travels/screens/timeline.dart';
import 'package:safe_travels/scan.dart';
import 'package:safe_travels/ticket.dart';
import 'package:safe_travels/mixer.dart';
import 'package:safe_travels/sound.dart';
import 'package:safe_travels/version.dart';
import 'package:safe_travels/i18n.dart';
import 'package:safe_travels/islands.dart';
import 'package:safe_travels/journey.dart';
import 'package:safe_travels/people.dart';
import 'package:safe_travels/share_trip.dart';
import 'package:safe_travels/shell.dart';
import 'package:safe_travels/screens/seats.dart';
import 'package:safe_travels/seat_plans.dart';
import 'package:safe_travels/live.dart';
import 'package:safe_travels/looks.dart';
import 'package:safe_travels/map_view.dart';
import 'package:safe_travels/official.dart';
import 'package:safe_travels/offline.dart';
import 'package:safe_travels/screens/airport.dart';
import 'package:safe_travels/screens/connect.dart';
import 'package:safe_travels/screens/family.dart';
import 'package:safe_travels/screens/history.dart';
import 'package:safe_travels/screens/onboard.dart';
import 'package:safe_travels/screens/lists.dart';
import 'package:safe_travels/screens/trips.dart';
import 'package:safe_travels/wings.dart';
import 'package:safe_travels/world.dart';
import 'package:flutter/material.dart' hide Step;
import 'package:safe_travels/names.dart';
import 'package:safe_travels/sky.dart';
import 'package:safe_travels/sync.dart';
import 'package:safe_travels/update.dart';
import 'package:safe_travels/tower.dart';
import 'package:safe_travels/voyage.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:safe_travels/store.dart';
import 'package:safe_travels/churches.dart';
import 'package:safe_travels/rivers.dart';
import 'package:safe_travels/screens/locate.dart';
import 'package:safe_travels/planet.dart' show Planet;
import 'package:safe_travels/replay.dart';
import 'package:safe_travels/way.dart' show MyWay;
import 'package:safe_travels/globe.dart';
import 'package:safe_travels/ruler.dart';
import 'package:safe_travels/screens/menu.dart';

void main() {
  test('the licence texts and the list are the same in the app and the README', () {
    final readme = File('README.md').readAsStringSync();
    expect(readme, contains('$licenceText\n\n$othersText\n'));
    for (final (title, works) in others) {
      expect(readme, contains('**$title**'));
      for (final (work, licence) in works) {
        expect(readme, contains('- $work — $licence\n'));
      }
    }
    for (final l in ['es', 'fr', 'it', 'de', 'ar', 'el']) {
      final words = jsonDecode(File('assets/lang/$l.json').readAsStringSync()) as Map;
      for (final s in [licenceText, othersText]) {
        expect(words[s], isNotNull, reason: '$l: $s');
        expect(readme, contains('${words[s]}'));
      }
    }
  });
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    tzdata.initializeTimeZones();
    offline = await Offline.load();
    world = await World.load();
    store = Store(testDir: Directory.systemTemp);
    live = Live(offline, paused: true);
  });

  test('distances and map positions', () {
    final ath = offline.airport('ATH')!, lhr = offline.airport('LHR')!;
    expect(distanceKm(ath.at, lhr.at), closeTo(2424, 15));
    final back = unproject(project(45.5, -73.7));
    expect(back.lat, closeTo(45.5, 1e-6));
    expect(back.lon, closeTo(-73.7, 1e-6));
    final d = destination(const LatLon(0, 0), 90, 111.19);
    expect(d.lon, closeTo(1, .01));
  });

  test('a route over the Pacific does not jump across the map', () {
    final p = greatCircle(offline.airport('NRT')!.at, offline.airport('LAX')!.at);
    for (var i = 1; i < p.length; i++) {
      expect((p[i].dx - p[i - 1].dx).abs(), lessThan(.1));
    }
  });

  test('flight numbers go both ways', () {
    expect(offline.flightLabel('AEE602'), 'A3 602');
    expect(offline.flightLabel('BAW9KL'), 'BAW9KL');
    expect(offline.callsignsFor('A3 602'), contains('AEE602'));
    expect(offline.callsignsFor('ac872'), contains('ACA872'));
  });

  test('airport search ignores accents and finds codes', () {
    expect(offline.searchAirports('montreal').map((a) => a.iata), contains('YUL'));
    expect(offline.searchAirports('ath').first.iata, 'ATH');
  });

  test('aircraft get their own outline', () {
    expect(offline.shapes.length, greaterThan(120));
    expect(offline.shapeFor('B77W', 'A5').id, 'b77w');
    expect(offline.shapeFor('A388', 'A5').id, 'a380');
    expect(offline.shapeFor('AT76', 'A2').id, 'at72');
    expect(offline.shapeFor('ZZZZ', 'A7').id, 'helicopter');
    expect(offline.kindOf('R44', 'A7'), 'heli');
    for (final s in offline.shapes.values) {
      expect(s.path.getBounds().longestSide, greaterThan(10), reason: s.id);
    }
  });

  const body = '{"ac":[{"hex":"4691e1","flight":"AEE602  ","r":"SX-NEB","t":"A20N",'
      '"alt_baro":37000,"gs":452.1,"track":308,"baro_rate":0,"squawk":"2041",'
      '"category":"A3","lat":45.0,"lon":13.0,"seen_pos":1.5},'
      '{"hex":"abc","alt_baro":"ground","lat":51.47,"lon":-0.45,"seen_pos":0},'
      '{"hex":"nopos"}]}';

  test('live data is read, and records without a position are skipped', () {
    final l = live.ingest(body);
    expect(l.length, 2);
    expect(l.first.callsign, 'AEE602');
    expect(l.first.altFt, 37000);
    expect(l.last.onGround, isTrue);
  });

  test('routes: right leg, and nothing when the plane is nowhere near', () {
    final a = live.ingest(body).first;
    final r = live.routeOf(a)!;
    expect(r.from.iata, 'ATH');
    expect(r.progress(a.at), inInclusiveRange(.3, .7));
    expect(r.timeLeft(a, a.at)!.inMinutes, inInclusiveRange(70, 130));
    expect(pickLeg([offline.airport('YUL')!, offline.airport('YVR')!], a.at), isNull);
  });

  test('the built-in route list', () {
    expect(offline.routes.find('BAW117'), ['EGLL', 'KJFK']);
    expect(offline.routes.find('AEE602').length, greaterThan(1));
    expect(offline.routes.find('ZZZ1'), isEmpty);
    expect(offline.routes.find('BAW99999'), isEmpty);
    final from = offline.routes.from('CYUL');
    expect(from.length, greaterThan(50));
    expect(from.map((e) => e.$1), contains('CYYZ'));
  });

  test('no gaps on a wide screen, anywhere on earth, with few questions', () {
    for (final (mid, most) in const [(LatLon(45, 10), 14), (LatLon(-33, 178), 14), (LatLon(62, -150), 14), (LatLon(2, 0), 14)]) {
      final c = Cover([for (final a in offline.airports) if (a.size == 3) a.at]);
      final want = c.screen(mid, 700, 900), asked = <LatLon>[];
      for (int? k; (k = c.best(want, 1000, 90000, mid: mid, far: 1140)) != null;) {
        asked.add(c.at(k!));
        c.done(asked.last, 250, 9, 1000);
        expect(asked.length, lessThan(40));
      }
      expect(asked.length, lessThanOrEqualTo(most));
      expect(c.missing(want, 1000, 90000), 0);
      for (final n in [-700.0, -400.0, 0.0, 450.0, 700.0]) {
        for (final e in [-500.0, -300.0, 0.0, 350.0, 500.0]) {
          final p = destination(destination(mid, 0, n), 90, e);
          final near = asked.map((x) => distanceKm(x, p) / 1.852).reduce((a, b) => a < b ? a : b);
          expect(near, lessThan(252), reason: '${mid.lat} $n $e');
        }
      }
      // Moving on asks only for what is new.
      final moved = c.screen(LatLon(mid.lat, wrapLon(mid.lon + 2)), 700, 900);
      expect(c.missing(moved, 1000, 90000), lessThan(.45));
      expect(c.missing(moved, 100000, 90000), greaterThan(.9));
    }
  });

  test('the busiest sky is asked for first, and quiet sea waits longer', () {
    final c = Cover([for (final a in offline.airports) if (a.size == 3) a.at]);
    final want = c.screen(const LatLon(48, -20), 3000, 1500);
    expect(c.at(c.best(want, 0, 90000)!).lon, greaterThan(-10));
    c.done(const LatLon(40, -40), 250, 0, 0);
    final k = c.nearest(const LatLon(40, -40));
    expect(distanceKm(c.at(k), const LatLon(40, -40)), lessThan(170));
    expect(c.missing(Int32List.fromList([k]), 200000, 90000), 0);
    expect(c.missing(Int32List.fromList([k]), 280000, 90000), 1);
    for (final p in const [LatLon(0, 180), LatLon(51, -179.9), LatLon(-78, 0), LatLon(82, 10)]) {
      expect(distanceKm(c.at(c.nearest(p)), p), lessThan(170));
      expect(c.within(p, 400), contains(c.nearest(p)));
    }
  });

  test('departures say when the flight left, not how far it is', () {
    expect(leftAgo(5, 180), 'Just left');
    expect(leftAgo(100, 380), 'left 13 min ago');
    expect(leftAgo(2000, 450), 'left 2 h 30 min ago');
    expect(flightTime(2424), '3 h 30 min');
  });

  test('sky view: lines up with what the person points at', () {
    final l = [('sun', Vec.at(200, 30)), ('plane', Vec.at(120, 42)), ('low', Vec.at(118, 9))];
    final (n, turn) = lineUp(Vec.at(188, 31), l)!;
    expect(n, 'sun');
    expect(turn, closeTo(12, .01));
    expect(lineUp(Vec.at(2, 41), [('p', Vec.at(355, 42))])!.$2, closeTo(-7, .01));
    expect(lineUp(Vec.at(188, 60), l), isNull);
    // After the turn the phone looks exactly there.
    final flat = [1.0, 0, 0, 0, 0, -1, 0, 1, 0].map((x) => x.toDouble()).toList();
    final g = Gaze.phone(flat, 0), h = Gaze.phone(flat, 12);
    expect((h.ahead.azimuth - g.ahead.azimuth + 360) % 360, closeTo(12, .01));
    // Trembling is calmed, a real turn is followed.
    expect(Gaze.to(0, 20).steady(Gaze.to(.4, 20)).ahead.azimuth, lessThan(.1));
    expect(Gaze.to(0, 20).steady(Gaze.to(30, 20)).ahead.azimuth, greaterThan(15));
    // From a mountain a low plane stands lower.
    const me = LatLon(34, 36);
    final p = destination(me, 90, 5);
    expect(towards(me, 2000, p, 3000).height, closeTo(11.3, .3));
    expect(towards(me, 0, p, 3000).height, closeTo(30.9, .3));
    expect(guessedM(450), 10000);
  });

  test('an answer that was kept on the way does not put planes behind', () {
    final sent = DateTime.utc(2026, 12, 26, 12, 0, 10);
    expect(Live.kept('{"now": ${DateTime.utc(2026, 12, 26, 12, 0, 4).millisecondsSinceEpoch}, "ac":[]}', sent).inSeconds, 6);
    expect(Live.kept('{"ac":[],"now":${DateTime.utc(2026, 12, 26, 12, 0, 4).millisecondsSinceEpoch ~/ 1000}.5}', sent).inSeconds, 6);
    expect(Live.kept('{"ac":[]}', sent), Duration.zero);
    expect(Live.kept('{"now":1000000000}', sent), Duration.zero);
  });

  test('planes stay a while where the map has not looked again', () {
    final l = Live(offline, paused: true);
    l.ingest(jsonEncode({'ac': [
      {'hex': 'a00001', 'lat': 45.0, 'lon': 10.0, 'gs': 450, 'track': 90, 'alt_baro': 35000, 'alt_geom': 36000, 'seen_pos': 200},
      {'hex': 'a00002', 'lat': 45.0, 'lon': 10.0, 'gs': 150, 'track': 90, 'alt_baro': 3000, 'seen_pos': 260},
      {'hex': 'a00003', 'lat': 45.0, 'lon': 10.0, 'gs': 450, 'track': 90, 'alt_baro': 35000, 'seen_pos': 20},
    ]}));
    expect(l.planes['a00001']!.geomFt, 36000);
    l.tidy(DateTime.now());
    expect(l.planes.keys, ['a00001', 'a00003']);
  });

  test('airline colours stay visible on a dark and a light map', () {
    for (final cs in ['DLH12', 'RYR12', 'UAL12', 'FIN12', 'NKS12', 'VLG12']) {
      expect(planeColor(cs, onDark: true)!.computeLuminance(), greaterThan(.29));
      expect(planeColor(cs, onDark: false)!.computeLuminance(), lessThan(.21));
    }
    expect(planeColor('N123AB', onDark: true), isNull);
    // No pink anywhere: nothing between purple and red, and no pale reds.
    for (final a in colouredAirlines) {
      final h = HSLColor.fromColor(planeColor('${a}12', onDark: true)!);
      if (h.saturation < .15) continue;
      expect(h.hue > 285 && h.hue < 352, isFalse, reason: a);
      if (h.hue >= 352 || h.hue < 12) expect(h.lightness, lessThan(.62), reason: a);
    }
  });

  test('groups of planes', () {
    String k(String cs, String t, [String cat = '', bool mil = false]) =>
        offline.classOf(cs, t, cat, mil);
    expect(k('ACA12', 'B789'), 'airliner');
    expect(k('JZA12', 'DH8D'), 'airliner');
    expect(k('FDX12', 'B763'), 'cargo');
    expect(k('NJE4AB', 'GLF6'), 'private');
    expect(k('CGABC', 'C172'), 'small');
    expect(k('CGABC', 'PC12'), 'small');
    expect(k('CGABC', 'R44'), 'heli');
    expect(k('RCH1', 'C17', 'A5', true), 'military');
    // Small planes no longer share one outline.
    expect({for (final t in ['C172', 'P28A', 'BE35', 'DA40', 'PC12', 'PA34', 'DHC6', 'C208']) offline.shapeFor(t, '').id}.length, 8);
    for (final c in planeClasses.values) {
      expect(offline.shapes[c.$2], isNotNull);
    }
    store.theme = 'dark';
    expect({for (final c in planeClasses.keys) classColor(c)}.length, 6);
  });

  test('countries, flags and airport maps', () {
    expect(world.country('LB'), 'Lebanon');
    expect(world.countryOfAirline(offline.airlines['MEA']), 'LB');
    expect(world.countryOfAirline(offline.airlines['QFA']), 'AU');
    for (final a in offline.airports) {
      expect(world.country(a.country).length, greaterThan(2), reason: a.country);
    }
    expect(world.mapped, contains('CYUL'));
    for (final h in world.hubs) {
      expect(offline.airport(h), isNotNull, reason: h);
    }
  });

  test('gates: found as people type them', () {
    final m = AirMap([
      ['t', 'Terminal 1', [[0, 0], [0, .002], [.001, .002], [.001, 0]]],
      ['t', 'Terminal 2', [[0, .01], [0, .012], [.001, .012], [.001, .01]]],
      ['g', 'B23', [[.0005, .001]]], ['g', 'A07', [[.0005, .0015]]],
      ['g', '4', [[.0005, .0005]]], ['g', '4', [[.0005, .011]]],
      ['s', 'wc', [[.0005, .0011]], '', '1'], ['s', 'wc', [[.0005, .0019]], '', ''],
      ['s', 'pray', [[.0005, .0112]], 'Chapel', '2'], ['s', 'unknown', [[0, 0]], '', ''],
    ]);
    expect(findGates(m, 'gate b 23').single.$1, 'B23');
    expect(findGates(m, 'a7').single.$1, 'A07');
    expect(findGates(m, '23').single.$1, 'B23');
    expect(findGates(m, 'B').single.$1, 'B23');
    expect(findGates(m, '4').length, 2);
    expect(findGates(m, 'Z9'), isEmpty);
    expect(findGates(m, ''), isEmpty);
    expect([for (final g in findGates(m, '4')) m.terminalAt(g.$2)], ['Terminal 1', 'Terminal 2']);
    final a = offline.airports.firstWhere((x) => x.lat.abs() < .6);
    final b23 = findGates(m, 'B23').single.$2, close = closestPlaces(a, m, b23);
    expect(m.places.length, 3);
    expect([for (final (p, _) in close) p.kind], ['wc', 'pray']);
    expect(close.first.$2, closeTo(11, 2));
    expect(walkBetween(a, m, b23, close.first.$1.pos), 1);
    expect(walkBetween(a, m, b23, close.last.$1.pos), greaterThan(20));
  });

  test('every airport map can be read, and has gates inside the airport', () async {
    var gates = 0, places = 0;
    for (final c in ['EGLL', 'LFPG', 'CYUL', 'OLBA', 'KJFK', 'EDDF', 'OMDB', 'LGAV']) {
      final a = offline.airport(c)!, m = (await world.readMap(c))!;
      gates += m.gates.length;
      places += m.places.length;
      for (final (n, at) in m.gates) {
        expect(groundMetres(a, a.pos, at), lessThan(9000), reason: '$c $n');
        expect(findGates(m, n), isNotEmpty, reason: '$c $n');
      }
    }
    expect(gates, greaterThan(300));
    expect(places, greaterThan(100));
    expect(world.mapsFrom, isNotNull);
  });

  test('changing planes', () {
    const a = Trip('BAW304', '2026-12-29', '08:00', '10:20', 'EGLL', 'LFPG');
    const b = Trip('MEA210', '2026-12-29', '11:55', '17:30', 'LFPG', 'OLBA');
    const mum = Trip('MEA210', '2026-12-29', '11:55', '17:30', 'LFPG', 'OLBA', who: 'Mum');
    expect(arrival(a)!.toUtc(), DateTime.utc(2026, 12, 29, 9, 20));
    expect(connectionsOf([b, a]).single, (a, b));
    expect(connectionsOf([a, mum]), isEmpty);
    // 95 minutes, less 10 to leave the plane and 15 before the door closes.
    final c = Change.of(a, b, DateTime.utc(2026, 12, 29, 7));
    expect(c.time!.inMinutes, 70);
    expect(c.isLive, isFalse);
    expect(changeAdvice(70, 12), startsWith('Comfortable'));
    expect(changeAdvice(30, 12), startsWith('Enough'));
    expect(changeAdvice(14, 12), startsWith('Very tight'));
    expect(changeAdvice(10, 12), startsWith('Too short'));
    expect(changeAdvice(-3, null), contains('Tell the crew'));
    const night = Trip('AAL1', '2026-12-29', '22:00', '11:15', 'KJFK', 'LFPG');
    expect(arrival(night)!.toUtc(), DateTime.utc(2026, 12, 30, 10, 15));
  });

  test('a late plane: only a real delay is worth a warning', () {
    final dep = DateTime(2026, 12, 29, 12);
    expect(lateBy(dep, DateTime(2026, 12, 29, 11)), isNull);
    expect(lateBy(dep, DateTime(2026, 12, 29, 11, 25)), isNull);
    expect(lateBy(dep, DateTime(2026, 12, 29, 12, 2))!.inMinutes, 50);
    expect(lateBy(dep, DateTime(2026, 12, 29, 11, 25), large: true)!.inMinutes, 45);
  });

  test('on board: the way, the land below and the right window', () {
    final a = offline.airport('LHR')!, b = offline.airport('BEY')!;
    final start = alongRoute(a, b, Duration.zero), end = alongRoute(a, b, const Duration(hours: 9));
    expect(distanceKm(start.at, a.at), lessThan(1));
    expect(distanceKm(end.at, b.at), lessThan(1));
    final mid = alongRoute(a, b, airTime(distanceKm(a.at, b.at)) ~/ 2);
    expect(distanceKm(mid.at, a.at), closeTo(distanceKm(mid.at, b.at), 60));
    expect(belowText(offline.airport('CDG')!.at), contains('France'));
    expect(belowText(const LatLon(-40, -120)), 'Over the sea or empty land');
    // South of Paris and flying east, the Eiffel Tower is on the left.
    final l = outside(const Here(LatLon(48.5, 2.29), track: 90));
    expect(l.firstWhere((e) => e.name == 'Eiffel Tower').side, Side.left);
    final r = outside(const Here(LatLon(48.5, 2.29), track: 270));
    expect(r.firstWhere((e) => e.name == 'Eiffel Tower').side, Side.right);
  });

  test('the plane of somebody else: live, then carried on along the way', () {
    final a = offline.airport('CDG')!, b = offline.airport('BEY')!, now = DateTime(2026, 12, 28, 12);
    final p = Aircraft('x')..lat = 45..lon = 15..altFt = 36000..speedKt = 480..track = 120..seen = now.subtract(const Duration(seconds: 5));
    final r = FlightRoute(a, b);
    expect(hereOf(p, r, now).measured, isTrue);
    p.seen = now.subtract(const Duration(minutes: 30));
    final h = hereOf(p, r, now);
    expect(h.measured, isFalse);
    expect(distanceKm(h.at, const LatLon(45, 15)), closeTo(480 * 1.852 / 2, 8));
    expect(distanceKm(h.at, b.at), lessThan(distanceKm(p.at, b.at)));
    // It never flies on beyond its destination.
    p.seen = now.subtract(const Duration(hours: 9));
    expect(hereOf(p, r, now).at.lat, closeTo(b.lat, .01));
    expect(seatSide('14A'), Side.left);
    expect(seatSide('14K'), Side.right);
    expect(seatSide('14C'), isNull);
    expect(seatSide('14D', planFor('A21N', 'MEA202')), Side.right);
  });

  test('every airport leads to its own page and to a board', () async {
    final m = await Boards.sites();
    for (final e in m.entries) {
      expect(offline.airport('${e.key}'), isNotNull);
      expect(Uri.parse('${e.value}').host, isNotEmpty);
    }
    expect('${m['OLBA']}', contains('beirutairport'));
    expect(Boards.board(offline.airport('BEY')!, true), endsWith('/departures/BEY'));
  });

  test('special planes say why', () {
    Aircraft plane(String type, {String cs = '', String reg = '', bool mil = false, String sq = ''}) =>
        Aircraft('x')..type = type..callsign = cs..reg = reg..military = mil..squawk = sq;
    expect(specialOf(plane('A388', cs: 'UAE1'))!.$1, Special.giant);
    expect(specialOf(plane('DC3'))!.$1, Special.old);
    expect(specialOf(plane('A3ST', cs: 'BGA1'))!.$1, Special.rare);
    expect(specialOf(plane('B789', reg: 'VH-ZND'))!.$1, Special.paint);
    expect(specialOf(plane('C17', cs: 'RCH4', mil: true))!.$1, Special.military);
    expect(specialOf(plane('B752', cs: 'AF2', mil: true))!.$1, Special.state);
    expect(specialOf(plane('A320', sq: '7700'))!.$1, Special.emergency);
    expect(specialOf(plane('A320', cs: 'SAMBA1')), isNull);
    expect(specialOf(plane('A320', cs: 'AFR22')), isNull);
  });

  test('facts: every picture on the map and every step has its words, in every language', () async {
    for (final l in languages.keys) {
      final f = await Facts.of(l);
      for (final s in world.landmarks) {
        expect(f.landmark(s.land).$2, isNotEmpty);
      }
      for (final s in world.emblems) {
        expect(f.emblem(s.emblem), isNotEmpty);
        expect(spotName(s, f), isNotEmpty, reason: '$l ${s.name}');
        expect(world.codeOf(s.name), isNotEmpty, reason: s.name);
      }
      for (final s in world.wildlife) {
        expect(f.animal(world.iconName(s.icon)), isNotEmpty);
        expect(spotName(s, f), isNotEmpty);
      }
      for (final w in ['pack', 'night', 'pass', 'home', 'port', 'desk', 'board', 'close', 'late', 'off', 'up', 'change', 'land', 'bags']) {
        expect(f.way(w).length, 2, reason: '$l $w');
        expect(f.wayPrayer(w), isNotEmpty);
        for (final x in f.way(w)) {
          expect([x.line, x.ref, x.verse, x.thought].every((s) => s.length > 5), isTrue, reason: '$l $w ${x.ref}');
        }
      }
      expect(f.prayer('for'), contains('{0}'));
      expect(f.plane('A21N'), isNotEmpty);
      expect(f.plane('B38M'), isNotEmpty);
      expect(f.airline('MEA202'), isNotEmpty);
      expect(f.cool.length, 20);
      expect(f.cool.every((c) => c.$1.isNotEmpty && c.$2.isNotEmpty), isTrue);
    }
    // The facts name what the picture shows.
    final en = await Facts.of('en');
    expect(en.emblem(world.emblems.firstWhere((s) => s.name == 'Syria').emblem), contains('Damask rose'));
    expect(en.emblem(world.emblems.firstWhere((s) => s.name == 'Czech Republic').emblem), contains('Czech'));
    expect(en.landmark(world.landmarks.firstWhere((s) => s.name == 'Prague Castle').land).$2, contains('castle'));
  });

  test('Pascha, and a church on the Sunday of a trip', () {
    expect([for (final y in [2024, 2025, 2026, 2027]) pascha(y)],
        [DateTime(2024, 5, 5), DateTime(2025, 4, 20), DateTime(2026, 4, 12), DateTime(2027, 5, 2)]);
    final was = store.trips;
    store.trips = const [Trip('MEA202', '2027-04-29', '13:45', '20:35', 'EGLL', 'OLBA')];
    expect(churchText(store.trips), contains('Pascha'));
    store.trips = const [
      Trip('MEA202', '2027-02-08', '13:45', '20:35', 'EGLL', 'OLBA'), Trip('MEA201', '2027-02-10', '08:00', '', 'OLBA', 'EGLL')
    ];
    expect(churchText([store.trips.first]), isEmpty);
    store.trips = was;
  });

  testWidgets('two fingers zoom a map, also inside a page that scrolls', (t) async {
    store.theme = 'dark';
    final cam = MapCamera(const LatLon(45, 10), 5), list = ScrollController();
    var opened = 0;
    await t.pumpWidget(MaterialApp(
        home: ListView(controller: list, children: [
      SizedBox(height: 300, child: MapView(cam, onlySelected: true, onEmpty: () => opened++)),
      const SizedBox(height: 2000),
    ])));
    final a = await t.startGesture(const Offset(300, 150));
    final b = await t.startGesture(const Offset(400, 150));
    for (var i = 0; i < 5; i++) {
      await a.moveBy(const Offset(-10, -6));
      await b.moveBy(const Offset(10, 6));
      await t.pump(const Duration(milliseconds: 16));
    }
    expect(cam.zoom, closeTo(6.06, .03));
    expect(list.offset, 0);
    await a.up();
    await b.up();
    await t.pump(const Duration(milliseconds: 500));
    expect(opened, 0);
    await t.tapAt(const Offset(500, 200));
    await t.pump(const Duration(milliseconds: 500));
    expect(opened, 1);
  });

  test('history: finished flights move over, stay after a restart, and are not synced', () async {
    final d = Directory.systemTemp.createTempSync('past');
    final s = Store(testDir: d);
    await s.start();
    const old = Trip('MEA201', '2026-01-04', '08:00', '11:00', 'OLBA', 'EGLL');
    const next = Trip('MEA202', '2099-01-04', '13:00', '20:00', 'EGLL', 'OLBA', gate: 'B36');
    s.change(() => s.trips = [old, next]);
    s.archive((t) => t.day.compareTo('2026-06-01') < 0);
    expect(s.trips.single.key, next.key);
    expect(s.past.single.key, old.key);
    expect(s.syncDoc().keys.where((k) => k.startsWith('t:')).single, 't:${next.key}');
    s.setTrip(next.withGates(gate: 'C1'));
    s.change(() => s.past.add(const Trip('', '1999-05-01', '', '', 'LFPG', 'KJFK')));
    await s.save();
    final again = Store(testDir: d);
    await again.start();
    expect(again.trips.single.gate, 'C1');
    expect(again.past.length, 2);
    final f = Flown.of(again.past);
    expect((f.flights, f.airports.length, f.countries.length), (2, 4, 4));
    expect(f.km, closeTo(3470 + 5830, 120));
    // Entries of a newer version of the app survive, and another device that
    // tidied up first does not cost this one its history.
    s.change(() => s.trips.add(const Trip('AFR1', '2026-02-02', '08:00', '', 'LFPG', 'KJFK')));
    s.takeSync({'x:new': 1}, {'x:new': 1});
    expect(s.syncDoc()['x:new'], 1);
    expect([for (final t in s.past) t.callsign], contains('AFR1'));
  });

  test('the plane networks are never asked more than they allow', () {
    final lol = PlaneNetwork('adsb.lol', (a, b, c) => '', (a, b) => ''), fi = PlaneNetwork('adsb.fi', (a, b, c) => '', (a, b) => '');
    var now = DateTime.now();
    var quick = 0, slow = 0;
    for (var i = 0; i < 40; i++) {
      now = now.add(const Duration(milliseconds: 250));
      if (lol.may(now, urgent: true)) { lol.spend(now); quick++; }
      if (fi.may(now, urgent: true)) { fi.spend(now); slow++; }
    }
    expect(quick, inInclusiveRange(10, 12));
    expect(slow, inInclusiveRange(8, 10));
    // What is already on the map never costs the limited network anything.
    expect(lol.may(now.add(const Duration(seconds: 90)), urgent: false), isFalse);
    expect(lol.may(now.add(const Duration(seconds: 90)), urgent: false, alone: true), isTrue);
    expect(lol.may(now.add(const Duration(seconds: 100)), urgent: true), isTrue);
    // The last ones of the day are kept.
    lol..left = 40..day = now.add(const Duration(hours: 3));
    expect(lol.may(now.add(const Duration(seconds: 110)), urgent: true), isFalse);
    lol.left = 400;
    lol.failed(TooMany(30));
    expect(lol.may(DateTime.now().add(const Duration(seconds: 28)), urgent: true), isFalse);
    expect(lol.may(DateTime.now().add(const Duration(seconds: 36)), urgent: true), isTrue);
  });

  test('one bad moment never stops the planes for long', () {
    PlaneNetwork net(String n) => PlaneNetwork(n, (a, b, c) => '', (a, b) => '');
    final fi = net('adsb.fi'), sent = DateTime.now().subtract(const Duration(seconds: 3));
    // Six questions were out when the line went dead: together one fault.
    for (var i = 0; i < 6; i++) {
      fi.failed(const SocketException('gone'), sent.add(Duration(milliseconds: 400 * i)));
    }
    expect(fi.may(DateTime.now().add(const Duration(milliseconds: 1300)), urgent: false), isTrue);
    // Even a long fault pauses for eight seconds at most.
    for (var i = 0; i < 9; i++) {
      fi.failed(const SocketException('gone'));
    }
    expect(fi.may(DateTime.now().add(const Duration(milliseconds: 8500)), urgent: false), isTrue);
    // The first answer ends the pause at once.
    fi.fine();
    expect(fi.may(DateTime.now(), urgent: false), isTrue);
    // While one is quiet the limited one helps, a few times and then slowly.
    final lol = net('adsb.lol');
    var now = DateTime.now(), n = 0;
    for (var i = 0; i < 600; i++) {
      now = now.add(const Duration(seconds: 1));
      if (lol.may(now, urgent: false, stuck: true)) { lol.spend(now); n++; }
    }
    expect(n, inInclusiveRange(10, 18));
  });

  test('planes glide to their new place and never jump', () {
    final a = Aircraft('abc'), t = DateTime.now();
    Map<String, dynamic> at(double lat) => {'lat': lat, 'lon': 10.0, 'gs': 450, 'track': 0, 'alt_baro': 36000, 'seen_pos': 0};
    a.update(at(50), t.subtract(const Duration(seconds: 10)));
    final before = a.atTime(DateTime.now());
    a.update(at(50.03), DateTime.now());
    expect(distanceKm(before, a.atTime(DateTime.now())), lessThan(.2));
    expect(distanceKm(a.atTime(DateTime.now().add(const Duration(seconds: 3))), destination(const LatLon(50.03, 10), 0, 450 * 1.852 * 3 / 3600)), lessThan(.2));
  });

  test('every wing leads forward, and fits its plane', () {
    for (final e in wingsByType.entries) {
      final w = e.value;
      expect(offline.types.containsKey(e.key) || offline.shapes.isNotEmpty, true);
      expect(w.front(1), lessThanOrEqualTo(0), reason: e.key);
      expect(w.root, greaterThanOrEqualTo(w.end), reason: e.key);
      expect(w.engines.every((m) => m > w.body && m < w.span / 2), true, reason: e.key);
    }
    expect(wingOf('B38M').tip, Tip.split);
    expect(wingOf('A20N').tip, Tip.shark);
    expect(wingOf('B789').tip, Tip.raked);
    expect(wingOf('B744').engines.length, 2);
    for (final k in wingChoice) {
      expect(wingsByType.containsKey(k) || k == 'EC35', true, reason: k);
      expect(offline.typeName(k), isNot(k), reason: k);
    }
  });

  test('the light of the compass', () {
    expect(needleState(sure: 3), (Needle.good, false));
    expect(needleState(sure: 1), (Needle.unsure, false));
    expect(needleState(sure: 0), (Needle.wrong, false));
    expect(needleState(sure: 3, off: 20), (Needle.unsure, false));
    expect(needleState(sure: 3, off: 40), (Needle.wrong, false));
    expect(needleState(sure: 3, pull: 2.5), (Needle.wrong, true));
    expect(needleState(sure: 3, pull: 1.5), (Needle.unsure, true));
    expect(needleState(sure: 1, off: 20, lined: true), (Needle.good, false));
    expect(needleState(sure: 3, pull: 2.5, lined: true).$1, Needle.wrong);
  });

  test('capitals have a star, and islands their name', () {
    final caps = [for (final q in offline.places) if (q.capital) q.name];
    expect(caps, containsAll(['Beirut', 'London', 'Ottawa', 'Athens', 'Canberra', 'Cairo']));
    expect(caps, isNot(contains('New York')));
    expect(caps.length, greaterThan(190));
    final gps = offline.airport('GPS')!;
    expect(BasePainter.nameOnMap(gps, 6), 'Galápagos');
    expect(BasePainter.nameOnMap(gps, 10), 'Galápagos  GPS');
    expect(BasePainter.nameOnMap(offline.airport('LHR')!, 6), 'LHR');
    expect(BasePainter.capitalOf(offline.airport('BEY')!)?.name, 'Beirut');
    for (final k in islands.keys) {
      expect(offline.airport(k), isNotNull, reason: k);
    }
  });

  test('one version number everywhere', () {
    expect(File('pubspec.yaml').readAsStringSync(), contains('version: $appVersion+'));
    expect(File('flatpak/today.knowingjesus.SafeTravels.metainfo.xml').readAsStringSync(),
        contains('<releases><release version="$appVersion"'));
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      expect(f.readAsStringSync().contains(RegExp(r'SafeTravels/\d')), isFalse, reason: f.path);
    }
  });

  final buying = DateTime(2026, 12, 23);
  final codes = jsonDecode(File('test/tickets/codes.json').readAsStringSync()) as Map;

  test('boarding pass: one flight, two flights, and nonsense', () {
    final a = readPass(codes['one'], buying).single;
    expect((a.callsign, a.day, a.from, a.to, a.seat, a.dep), ('MEA202', '2026-12-28', 'EGLL', 'OLBA', '14A', ''));
    final b = readPass(codes['two'], buying);
    expect([for (final t in b) '${t.callsign} ${t.from} ${t.to} ${t.seat}'], ['BAW304 EGLL LFPG 7C', 'MEA210 LFPG OLBA 22F']);
    expect(readPass('https://example.org/a-link-that-is-long-enough-to-look-like-something-else', buying), isEmpty);
    expect(readPass('M1', buying), isEmpty);
    expect(readPass('${codes['one']}'.substring(0, 58), buying).length, 1);
    // Bought in December for January, and in January for the leap day.
    expect(dayKey(passDay(5, buying)!), '2027-01-05');
    expect(dayKey(passDay(60, DateTime(2028, 1, 10))!), '2028-02-29');
    expect(passDay(0, buying), isNull);
    expect(jsonEncode(b.first.toJson()), isNot(contains('HADDAD')));
    expect(b.first.ref, 'ABC123');
  });

  test('ticket text: several ways to write it', () {
    String one(String s) => [for (final t in readTicketText(s, buying)) '${t.callsign} ${t.day} ${t.from}-${t.to} ${t.dep}-${t.arr}'].join('; ');
    expect(one('Flight ME 202 28 Dec 2026 London LHR to Beirut BEY Boarding 13:00 Departure 13:45 Arrival 20:35'),
        'MEA202 2026-12-28 EGLL-OLBA 13:45-20:35');
    expect(one('Vol ME0202 du 28 décembre 2026, Londres LHR 13h45 - Beyrouth BEY 20h35'),
        'MEA202 2026-12-28 EGLL-OLBA 13:45-20:35');
    expect(one('ME202 | LHR-BEY | 2026-12-28 | 1:45 PM | 8:35 PM'), 'MEA202 2026-12-28 EGLL-OLBA 13:45-20:35');
    expect(one('Thank you for your order of 12 Dec 2026. AT 20 euros, ON 14 items. Call us at 15:00.'), '');
    expect(one(''), '');
  });

  test('a holiday booking: only cities, an unknown number, and a night flight back', () {
    String one(String s) => [for (final t in readTicketText(s, buying)) '${t.callsign} ${t.day} ${t.from}-${t.to} ${t.dep}-${t.arr}'].join('; ');
    // As a travel agency prints it; the people and numbers are made up.
    const page = 'NOTIFICATION OF REQUEST BOOKING 1234567-8 12-SEP-2015 ANNA KHOURY 1 EXAMPLE MONTREAL, QC, Canada '
        '26SEP2015 - 3OCT2015 VARADERO PACKAGE 1-2 ADT DBL price per person 400.00 CAD 800.00 CAD Itinerary / Itinéraire VARADERO PACKAGE '
        '26-SEP-2015-\n26-SEP-2015\n1-2 AC1820 Flight from Montreal to Varadero, ECONOMY CLASS, Dep: 16:05, Arr: 19:55\n'
        '26-SEP-2015-\n3-OCT-2015\n1-2 Some Hotel, Standard Oceanview - AI SUPERSAVER BW:Feb 28/15 - onward TW May 01/15 - Oct 31/15 '
        'Cuba Departure Tax Not Included .\n3-OCT-2015-\n4-OCT-2015\n1-2 AC1819 Flight from Varadero to Montreal, ECONOMY CLASS, Dep: 20:55, Arr: 00:35';
    expect(one(page), 'ACA1820 2015-09-26 CYUL-MUVR 16:05-19:55; ACA1819 2015-10-03 MUVR-CYUL 20:55-00:35');
    // And when neither number is known.
    expect(one(page.replaceAll('AC1820', 'AC9871').replaceAll('AC1819', 'AC9872')),
        'ACA9871 2015-09-26 CYUL-MUVR 16:05-19:55; ACA9872 2015-10-03 MUVR-CYUL 20:55-00:35');
    expect(one('Vol AC 9873 de Montréal à Paris, 3 mai 2027, 21:10 - 10:30'), 'ACA9873 2027-05-03 CYUL-LFPG 21:10-10:30');
    // An electronic ticket as airlines print it, with made-up people.
    const receipt = 'KHOURY/ANNA MRS 17JUL GVA IST\n"Some Voyages Sa " to: OFFICE 06.07.2012 10:10\nELECTRONIC TICKET\nPASSENGER ITINERARY RECEIPT\n'
        'SOME VOYAGES SA DATE: 06 JUL 2012\nROUTE DE EXEMPLE 150 AGENT: 1906\nCASE POSTALE 2100 NAME: KHOURY/ANNA MRS\n1211 GENEVA 2\nIATA : 812 46793\n'
        'ISSUING AIRLINE : TURKISH AIRLINES\nTICKET NUMBER : ETKT 235 1234567890\nBOOKING REF : AMADEUS: 45ABCD, AIRLINE: TK/SCABCQ\n'
        'FROM /TO FLIGHT CL DATE DEP FARE BASIS NVB\nNVA BAG ST\nGENEVA TK 1920 B 17JUL 1830 BNOW/FC12\n30K OK\nTERMINAL:M\nISTANBUL ARRIVAL TIME: 2235\n'
        'TERMINAL:I\nISTANBUL TK 828 B 18JUL 0040 BNOW/FC12\n30K OK\nTERMINAL:I\nBEIRUT ARRIVAL TIME: 0225\nAT CHECK-IN, PLEASE SHOW A PICTURE IDENTIFICATION\n'
        'FARE CALCULATION :GVA TK X/IST TK BEY M/IT END\nTAX : CHF 93.00YR 21.35CH\n6.50TR\nTOTAL : CHF IT IT';
    expect(one(receipt), 'THY1920 2012-07-17 LSGG-LTBA 18:30-22:35; THY828 2012-07-18 LTBA-OLBA 00:40-02:25');
    expect({for (final t in readTicketText(receipt, buying)) t.ref}, {'SCABCQ'});
    expect(readNames(const [], receipt), ['Anna Khoury']);
    expect(readNames(const [], receipt.replaceAll('KHOURY/ANNA MRS', '')), isEmpty);
    // The same two flights today, one with an unknown number and a time that looks like a year.
    expect(one(receipt.replaceAll('2012', '2026').replaceAll('JUL 1830', 'JUL 2030').replaceAll('TK 828', 'TK 9828')),
        'THY1920 2026-07-17 LSGG-LTFM 20:30-22:35; THY9828 2026-07-18 LTFM-OLBA 00:40-02:25');
    expect(readNames(const [], 'Passengers / Passagers\n001 KHOURY / ANNA / MRS 002 HADDAD / GEORGE / MR\nPurchase Details'), ['Anna Khoury', 'George Haddad']);
    expect(readNames(const [], 'Passenger\nCASE POSTALE 2100\nStation Road 15\nAnna Khoury'), ['Anna Khoury']);
    // A booking site: a list of people, headings in capitals, and only "Sat" for the second flight.
    const site = 'YOUR RESERVATION HAS BEEN BOOKED SUCCESSFULLY! Print\nQatar Airways Record Locator: 6ABCVW\nBooking Reference Number:\n001-002-003\n'
        'Date of transaction: May 31, 2015\nQatar Airways Baggage Policy\nINTINERARY\nTraveller(s)\nAnna Khoury (DOB - 01/21/1980)\nRosa Maria Haddad (DOB - 07/30/1950)\n'
        'IMPORTANT INFORMATION\nIt is required for each passenger to bring their itinerary and passport or government issued photo ID for airport check-in and\nsecurity.\n'
        'SEATING PREFERENCES\nPAYMENT & BILLING INFORMATION\nAnna Khoury Rosa Maria Haddad\nYUL ▻▻ DOH Any Any\nDOH ▻▻ BEY Any Any\n'
        'Departure: Fri, Jul 31, 2015 · 1 Stop Total flight time: 19h 20m\nQatar Airways\nFlight 764\n'
        'Take-Off Fri 9:50pm YUL Montreal, Canada 12 h 5 m Landing Sat 4:55pm DOH Doha, Qatar\n· Economy · Boeing 777-300ER\nLayover - 3h 40m\nQatar Airways\nFlight 418\n'
        'Take-Off Sat 8:35pm DOH Doha, Qatar 3 h 35 m Landing Sun 12:10am BEY Beirut, Lebanon\n· Economy · Airbus A320-100/200\nCard Number Card Type Exp. Date\n'
        'Visa - ************0000 visa November (11) - 2017\n1 of 2 2015-05-31, 23:44\nORIGINAL INVOICE INFORMATION\nInsurance - Trip Cancellation [ NO ]\n2 of 2 2015-05-31, 23:44';
    expect(one(site), 'QTR764 2015-07-31 CYUL-OTHH 21:50-16:55; QTR418 2015-08-01 OTHH-OLBA 20:35-00:10');
    expect({for (final t in readTicketText(site, buying)) t.ref}, {'6ABCVW'});
    expect(readNames(const [], site), ['Anna Khoury', 'Rosa Maria Haddad']);
    expect(readNames(const [], 'Traveller(s)\nSEATING PREFERENCES\nSpecial Assistance\nImportant Information'), isEmpty);
    expect(readNames(const [], 'PASSENGERS\nANNA KHOURY\nGEORGE HADDAD\nSEATING PREFERENCES'), ['Anna Khoury', 'George Haddad']);
    // Words that are no cities make no flight.
    expect(one('AC 9874 from Monday to Friday, 3 May 2027'), '');
  });

  test('tickets in the forms of many airlines and agencies', () {
    final l = File('test/tickets/forms.txt').readAsStringSync().split('\n#### ').skip(1).toList();
    expect(l.length, 46);
    for (final part in l) {
      final i = part.indexOf('\n'), j = part.indexOf('\n==>\n'), s = part.substring(i + 1, j);
      expect([
        for (final t in readTicketText(s, DateTime(2026, 12, 26))) '${t.callsign} ${t.day} ${t.from}-${t.to} ${t.dep}-${t.arr} ${t.ref}'.trim(),
        'names: ${readNames(const [], s).join(', ')}'.trim(),
      ].join('\n'), part.substring(j + 5).trim(), reason: part.substring(0, i));
    }
  });

  test('tickets as files: PDF, photo, screenshot, wallet and email', () async {
    Future<List<String>> read(String f) async => [
          for (final t in await readTicketFile(File('test/tickets/$f').readAsBytesSync(), now: buying))
            '${t.callsign} ${t.day} ${t.from}-${t.to} ${t.dep}-${t.arr} ${t.seat}'
        ];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/path_provider'), (_) async => Directory.systemTemp.path);
    expect(await read('pass.pdf'), ['MEA202 2026-12-28 EGLL-OLBA 13:45-20:35 14A']);
    // Four pages as a booking site makes them, without any barcode.
    expect(await read('expedia.pdf'), ['BAW304 2026-12-28 EGLL-LFPG 08:00-10:20 ', 'MEA210 2026-12-28 LFPG-OLBA 12:05-17:30 ']);
    expect([for (final t in await readTicketFile(File('test/tickets/expedia.pdf').readAsBytesSync(), now: buying)) t.ref], ['K7XQ2M', 'ZP4R8T']);
    expect(await read('booking.pdf'), ['BAW304 2026-12-28 EGLL-LFPG 08:00-10:20 ', 'MEA210 2026-12-28 LFPG-OLBA 12:05-17:30 ']);
    expect(await read('wallet.pkpass'), ['MEA202 2026-12-28 EGLL-OLBA 13:45- 14A']);
    expect(await read('screenshot.png'), ['MEA202 2026-12-28 EGLL-OLBA - 14A']);
    expect(await read('photo.jpg'), ['BAW304 2026-12-28 EGLL-LFPG - 7C', 'MEA210 2026-12-28 LFPG-OLBA - 22F']);
    // Printed words need the reader of the system; the build has it.
    if (Process.runSync('sh', ['-c', 'command -v tesseract']).exitCode == 0) {
      const two = ['EWG2742 2019-09-14 EDDT-LSZH 10:25-11:50 ', 'EWG2751 2019-09-16 LSZH-EDDT 20:35-21:55 '];
      expect(await read('crumpled.jpg'), two);
    }
  }, timeout: const Timeout(Duration(minutes: 4)));

  test('a photo is cleaned: light, tilt and dark bars', () {
    const w = 1200, h = 800;
    final d = Uint8List(w * h);
    // Rows of small blocks as letters on paper that gets darker, tilted by 3
    // degrees; one row stands white on a dark bar.
    final k = math.tan(3 * math.pi / 180);
    bool ink(int x, int y) {
      final v = y - x * k, r = (v / 40).floor();
      return r > 1 && r < 18 && v - r * 40 > 14 && v - r * 40 < 26 && x > 60 && x < w - 60 && x % 14 < 8 && x % 90 < 70;
    }

    for (var y = 0; y < h; y++) {
      for (var x = 0; x < w; x++) {
        final paper = 230 - x * 120 ~/ w, bar = ((y - x * k) / 40).floor() == 8;
        d[y * w + x] = bar ? (ink(x, y) ? 220 : 50) : (ink(x, y) ? paper - 70 : paper);
      }
    }
    final (cw, ch, c) = cleanGrey((w, h, d));
    int row(int y) => [for (var x = 0; x < cw; x++) c[y * cw + x]].where((v) => v < 128).length;
    final rows = [for (var y = 0; y < ch; y++) row(y)];
    // Straight again: rows full of ink with clean paper between them.
    var full = 0;
    for (var y = 1; y < ch; y++) {
      if (rows[y] > 250 && rows[y - 1] <= 250) full++;
    }
    expect(full, 16);
    expect(rows.where((n) => n == 0).length, greaterThan(16 * 15));
  });

  test('made-up papers with the mistakes that photos bring, read twice', () {
    final l = jsonDecode(File('test/tickets/photos.json').readAsStringSync()) as List;
    expect([
      for (final p in l)
        [for (final t in joinReadings([for (final s in p as List) '$s'], DateTime(2026, 12, 26)).$1) '${t.callsign} ${t.day} ${t.from}-${t.to} ${t.dep}-${t.arr} ${t.ref}'].join('; ')
    ], [
      'EWG2742 2020-09-12 EDDT-LSZH 10:25-11:50 K7XQ2M; EWG2751 2020-09-14 LSZH-EDDT 20:35-21:55 K7XQ2M',
      'EWG2742 2020-09-12 EDDT-LSZH 10:25-11:50 K7XQ2M; EWG2751 2020-09-14 LSZH-EDDT 20:35-21:55 K7XQ2M',
      'PAL4126 2020-10-21 RPLL-RPMD 16:20-18:05 ZP4R8T; PAL4127 2020-11-03 RPMD-RPLL 19:30-21:15 ZP4R8T',
      'SIA8913 2020-10-09 WADD-WSSS 14:20-17:05 ',
    ]);
  });

  test('two readings of one paper check each other', () {
    final at = DateTime(2026, 12, 26);
    const a = 'Booking reference: SSSTQ8 Flight ME 202 Mon 28 Dec 2026 London (LHR) 13:45 Beirut (BEY)';
    const b = 'Booking reference: 5S5TQ8 Flight ME 202 Mon 28 Dec 2026 London (LHR) 13:45 Beirut (BEY) 20:35';
    String one(List<String> l) => [for (final t in joinReadings(l, at).$1) '${t.callsign} ${t.day} ${t.from}-${t.to} ${t.dep}-${t.arr} ${t.ref}'].join('; ');
    expect(one([a, b]), 'MEA202 2026-12-28 EGLL-OLBA 13:45-20:35 ');
    expect(one([b, b]), 'MEA202 2026-12-28 EGLL-OLBA 13:45-20:35 5S5TQ8');
    // What a phone read in the bad photo: one letter too many in the first,
    // half of the page missing in the second.
    const c = 'Flight 1. Berlin - Tegel to Zurich j\nBerlin - Tegel (TXl) es, ; . Zurich (ZRH) .\nEFW 2742 Tegel International Airport Zurich International Airport\n'
        'Low Fare Sat 14 Sep 2019 Sat 14 Sep 2019\n1025 hrs (10:25AM) 1150 hrs (11:50AM)\n“light 2. Zurich to Berlin - Tegel j\nZurich (ZRH) . Berlin - Tegel (TXl)\n'
        'EW 2751 Zurich International Airport Tegel International Airport\nLow Fare Mon 16 Sep 2019 MO Inst OWAOTO ste ;\n2035 hrs (8.35PM) 2155 hrs (9:55PM) a';
    const d = 'Flight 1: Berlin - Tegel to Zurich\nBerlin - Tegel (TXl)\nEW 2742 Tegel International Airport\nLow Fare Sat 14 Sep 2019\n1025 hrs (10:25AM)\nZurich (ZRH)\n'
        'Zurich Internati\nSat 14 Sep 2019\nFlight 2: Zurich to Berlin - Te.\ngel\nZurich (ZRH)\nEW 2751 Zurich International\nLow Fare Mon 16 Sep 2019';
    expect(one([c, d]), 'EWG2742 2019-09-14 EDDT-LSZH 10:25-11:50 ; EWG2751 2019-09-16 LSZH-EDDT 20:35-21:55 ');
    expect(one(['nothing', b]), 'MEA202 2026-12-28 EGLL-OLBA 13:45-20:35 5S5TQ8');
    expect(one(const []), '');
  });

  test('phases of a journey, and which one comes first', () {
    const t = Trip('MEA202', '2026-12-28', '13:45', '20:35', 'EGLL', 'OLBA');
    DateTime at(int d, int h, [int m = 0]) => DateTime.utc(2026, 12, d, h, m);
    expect(phaseOf(t, at(20, 12)), Phase.before);
    expect(phaseOf(t, at(27, 20)), Phase.soon);
    expect(phaseOf(t, at(28, 11)), Phase.airport);
    // One's own plane stays on the ground until it is known to have left.
    expect((phaseOf(t, at(28, 16)), airOf(t, at(28, 16))), (Phase.airport, Air.ask));
    expect(phaseOf(t.copy(who: 'Mum'), at(28, 16)), Phase.air);
    expect(phaseOf(t.copy(off: at(28, 14).millisecondsSinceEpoch ~/ 1000), at(28, 16)), Phase.air);
    expect(phaseOf(t, at(28, 19)), Phase.arrived);
    expect(phaseOf(t, at(29, 5)), Phase.over);
    final s = store.trips;
    addTearDown(() => store.trips = s);
    const mum = Trip('BAW304', '2026-12-27', '08:00', '10:20', 'EGLL', 'LFPG', who: 'Mum');
    store.trips = [mum, t];
    expect(nextTrip(at(20, 12))!.key, t.key);
    expect(nextTrip(at(27, 9))!.key, mum.key);
  });

  test('timeline of a whole journey runs in order', () {
    const a = Trip('BAW304', '2026-12-28', '08:00', '10:20', 'EGLL', 'LFPG', home: 40);
    const b = Trip('MEA210', '2026-12-28', '12:05', '17:30', 'LFPG', 'OLBA', seat: '22F');
    final s = store.trips;
    addTearDown(() => store.trips = s);
    store.trips = const [b, a];
    expect([for (final t in journeyOf(b)) t.key], [a.key, b.key]);
    final m = momentsOf(journeyOf(a), DateTime.utc(2026, 12, 27));
    for (var i = 1; i < m.length; i++) {
      expect(m[i].at.isBefore(m[i - 1].at), isFalse, reason: m[i].title);
    }
    expect(m.first.title, 'Leave home');
    expect(m.first.at.toUtc(), DateTime.utc(2026, 12, 28, 4));
    expect([for (final x in m) x.title], containsAll(['Change planes', 'ME 210 leaves Paris', 'Arrive in Beirut']));
  });

  test('passport stamps', () {
    const l = [
      Trip('', '2019-09-02', '', '', 'EGLL', 'LGAV'), Trip('', '2019-09-12', '', '', 'LGAV', 'EGLL'),
      Trip('', '2024-05-02', '', '', 'EGLL', 'LGTS'), Trip('', '2020-01-02', '', '', 'EGLL', 'OLBA', who: 'Dad'),
    ];
    final s = stampsOf(l.where((t) => t.who.isEmpty));
    expect([for (final x in s) '${x.country} ${x.airport} ${x.times}'], ['GR ATH 2', 'GB LHR 1']);
  });

  test('holy places and journeys', () {
    expect(pilgrim.places.length, greaterThan(120));
    expect(pilgrim.ways.length, 8);
    expect(pilgrim.near(offline.airport('SKG')!.at, 120).map((x) => x.$1.name), contains('Mount Athos'));
    expect({for (var d = 0; d < 60; d++) pilgrim.ofDay(DateTime(2026, 1, 1 + d)).name}.length, 60);
    for (final h in pilgrim.places) {
      expect(Holy.kinds.containsKey(h.kind), isTrue);
    }
  });

  test('how complete an airport map is', () async {
    Future<int> n(String c) async => mapLevel(offline.airport(c)!, await world.readMap(c)).$1;
    expect(await n('LFPG'), 3);
    expect(mapLevel(offline.airport('LFPG')!, null).$1, 0);
  });

  test('day and night', () {
    // Midsummer noon in Greenwich: the sun is over the tropic, near longitude 0.
    final s = sunAt(DateTime.utc(2026, 6, 21, 12));
    expect(s.lat, closeTo(23.4, .2));
    expect(s.lon, closeTo(0, 1.5));
    expect(sunHeight(const LatLon(45.5, -73.6), DateTime.utc(2026, 12, 22, 17)), greaterThan(15));
    expect(sunHeight(const LatLon(45.5, -73.6), DateTime.utc(2026, 12, 22, 4)), lessThan(-20));
  });

  test('flights between two cities', () {
    final l = offline.routes.between('EGLL', 'OLBA');
    expect(l.any((c) => c.startsWith('MEA')), isTrue);
    expect(l.any((c) => c.startsWith('RYR')), isFalse);
    for (final c in l.take(20)) {
      final s = offline.routes.find(c);
      expect(s.indexOf('OLBA'), greaterThan(-1), reason: c);
    }
  });

  test('ticket times', () {
    final bey = offline.airport('BEY')!;
    final at = airportMoment(bey, '2026-12-29', '20:35')!;
    expect(at.toUtc(), DateTime.utc(2026, 12, 29, 18, 35));
    expect(lateText(bey, '20:35', at.add(const Duration(minutes: 22))), startsWith('About 30 min late'));
    expect(lateText(bey, '20:35', at.subtract(const Duration(minutes: 28))), startsWith('About 20 min early'));
    expect(lateText(bey, '20:35', at.subtract(const Duration(minutes: 7))), startsWith('About on time'));
    // Just after midnight still belongs to the evening before.
    expect(ticketTime(bey, '23:50', airportMoment(bey, '2026-12-30', '00:20')!)!.day, 29);
  });

  test('a coming flight: saved, watched on its day, its plane guessed only away from home', () {
    const t = Trip('MEA202', '2026-12-29', '13:45', '20:35', 'EGLL', 'OLBA', who: 'Mum');
    expect(Trip.fromJson(t.toJson())!.toJson(), t.toJson());
    final d = departure(t)!;
    expect(d.toUtc(), DateTime.utc(2026, 12, 29, 13, 45));
    expect(activeTrip(t, d.subtract(const Duration(hours: 7))), isFalse);
    expect(activeTrip(t, d.subtract(const Duration(hours: 5))), isTrue);
    final inbound = inboundFor(t);
    expect(inbound, isNotEmpty);
    expect(inbound.every((c) => c.startsWith('MEA')), isTrue);
    const home = Trip('MEA201', '2026-12-29', '08:00', '', 'OLBA', 'EGLL');
    expect(inboundFor(home), isEmpty);
  });

  test('timeline runs in order and says what was seen', () {
    final a = live.ingest(body).first;
    final r = FlightRoute(offline.airport('ATH')!, offline.airport('LHR')!);
    final now = DateTime.now();
    var s = timeline(r, a, a.at, now);
    expect(s.map((e) => e.label).last, 'Lands');
    for (var i = 1; i < s.length; i++) {
      expect(s[i].at.isBefore(s[i - 1].at), isFalse);
    }
    expect(s[1].seen, isFalse);
    a.tookOff = now.subtract(const Duration(minutes: 95));
    s = timeline(r, a, a.at, now);
    expect(s[1].seen, isTrue);
    expect(s[1].time, isNot(contains('about')));
    expect(shareText(a), isNot(contains('Mum')));
    expect(shareText(a, who: 'Mum'), startsWith('Mum is on'));
  });

  test('aircraft to point out', () {
    final a = Aircraft('x')..type = 'A388';
    expect(Watcher.spotMatch('A388', a), isTrue);
    expect(Watcher.spotMatch('B74', a), isFalse);
    a.squawk = '7700';
    expect(Watcher.spotMatch('emergency', a), isTrue);
  });

  testWidgets('one-handed zoom: tap, touch again and slide', (t) async {
    store.theme = 'dark';
    final cam = MapCamera(const LatLon(45, 10), 6);
    var taps = 0;
    await t.pumpWidget(MaterialApp(home: MapView(cam, onlySelected: true, onEmpty: () => taps++)));
    const at = Offset(300, 300);
    await t.tapAt(at);
    await t.pump(const Duration(milliseconds: 60));
    final g = await t.startGesture(at);
    await g.moveBy(const Offset(0, 40));
    await g.moveBy(const Offset(0, 70));
    expect(cam.zoom, closeTo(7, .02));
    await g.moveBy(const Offset(0, -220));
    expect(cam.zoom, closeTo(5, .02));
    await g.up();
    await t.pump(const Duration(milliseconds: 500));
    expect(taps, 1);
    // A normal drag still moves the map and leaves the zoom alone.
    final z = cam.zoom, before = cam.mid;
    await t.dragFrom(at, const Offset(90, 0));
    expect(cam.zoom, closeTo(z, .001));
    expect(cam.mid.dx, isNot(closeTo(before.dx, 1e-6)));
    await t.pump(const Duration(seconds: 1));
    // Two quick taps zoom in one step.
    await t.tapAt(at);
    await t.pump(const Duration(milliseconds: 60));
    await t.tapAt(at);
    expect(cam.zoom, closeTo(z + 1, .001));
    await t.pumpWidget(const SizedBox());
  });

  test('weather report', () {
    final w = Weather.parse('[{"icaoId":"LGAV","temp":13,"wdir":10,"wspd":14,'
        '"visib":"6+","altim":1021,"clouds":[{"cover":"CAVOK"}],"rawOb":"LGAV X"}]')!;
    expect(w.windKmh, closeTo(25.9, .1));
    expect(w.sky, 'clear');
    expect(w.visibility, '10 km or more');
    expect(Weather.parse('[{"wdir":"VRB","wspd":3}]')!.windDir, isNull);
  });

  group('private data', () {
    late Directory d;
    setUp(() => d = Directory.systemTemp.createTempSync('st'));
    tearDown(() => d.deleteSync(recursive: true));

    test('is encrypted, survives a restart and a password', () async {
      final s = Store(testDir: d);
      await s.start();
      s.toggle(FavKind.flight, 'AEE602');
      s.fav(FavKind.flight, 'AEE602')!.tags.add('Family');
      await s.save();
      final raw = File('${d.path}/data.json').readAsStringSync();
      expect(raw, isNot(contains('AEE602')));

      final again = Store(testDir: d);
      await again.start();
      expect(again.favs.single.tags, {'Family'});

      await again.setPassword('correct horse');
      final locked = Store(testDir: d);
      await locked.start();
      expect(locked.state, StoreState.locked);
      expect(locked.favs, isEmpty);
      expect(await locked.unlock('wrong one'), isFalse);
      expect(await locked.unlock('correct horse'), isTrue);
      expect(locked.favs.single.id, 'AEE602');
    }, timeout: const Timeout(Duration(minutes: 3)));

      test('a PIN: tied to this device, slower after wrong tries, and locked again', () async {
      final s = Store(testDir: d);
      await s.start();
      s.toggle(FavKind.flight, 'AEE602');
      await s.setPassword('4711', pin: true);
      final a = Store(testDir: d);
      await a.start();
      expect([a.state, a.lockKind], [StoreState.locked, 'pin']);
      for (var i = 0; i < 5; i++) {
        expect(await a.unlock('000$i'), isFalse);
      }
      // Now even the right one has to wait, also after a restart.
      expect(await a.waitLeft(), greaterThan(const Duration(seconds: 20)));
      expect(await a.unlock('4711'), isFalse);
      File('${d.path}/tries.json').deleteSync();
      expect(await a.unlock('4711'), isTrue);
      expect(a.favs.single.id, 'AEE602');
      a.toggle(FavKind.airport, 'CYUL');
      await a.lock();
      expect(a.state, StoreState.locked);
      a.favs = [];
      await a.save();
      expect(await a.unlock('4711'), isTrue);
      expect(a.favs.length, 2);
      // The files alone, without the key of the device, stay closed.
      File('${d.path}/device.key').writeAsBytesSync(List.filled(32, 7));
      final b = Store(testDir: d);
      await b.start();
      expect(await b.unlock('4711'), isFalse);
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('a damaged file is reported and kept', () async {
      File('${d.path}/data.json').writeAsStringSync('{"broken');
      final s = Store(testDir: d);
      await s.start();
      expect(s.state, StoreState.damaged);
      s.favs.add(Favourite(FavKind.plane, 'X'));
      await s.save();
      expect(File('${d.path}/data.json').readAsStringSync(), '{"broken');
      await s.startFresh();
      expect(d.listSync().where((f) => f.path.contains('data-old')).length, 1);
    });

    test('backup merges and refuses a wrong password', () async {
      final s = Store(testDir: d);
      await s.start();
      s.toggle(FavKind.airport, 'CYUL');
      final b = await s.makeBackup('secret1');
      s.toggle(FavKind.airport, 'CYUL');
      s.toggle(FavKind.plane, 'C-GITS');
      await expectLater(s.mergeBackup(b, 'nope12'), throwsA(isA<WrongPassword>()));
      expect(await s.mergeBackup(b, 'secret1'), 1);
      expect(s.favs.length, 2);
      await s.save();
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('a backup brings back the packing list, the passport and the doors, or nothing', () async {
      final a = Store(testDir: await Directory.systemTemp.createTemp()), b = Store(testDir: await Directory.systemTemp.createTemp());
      await a.start();
      await b.start();
      a.change(() {
        a.packing = ['Icon', 'Shoes'];
        a.packed = {'Icon'};
        a.passport = 2;
        a.doors = {'OLBA': {'n': 'Hotel', 'a': [33.9, 35.5]}};
        a.lastSeen = {'flight:X': {'at': 1}};
        a.backup = false;
      });
      b.packing = ['Book'];
      final f = await a.makeBackup('secret1');
      expect(await Vault.openBackup(f, 'secret1'), isNot(contains('"seen"')));
      await b.mergeBackup(f, 'secret1');
      expect(b.packing.toSet(), {'Book', 'Icon', 'Shoes'});
      expect(b.packed, {'Icon'});
      expect((b.passport, b.doors.length, b.backup), (2, 1, true));
      // A broken one leaves everything as it was.
      final j = jsonDecode(await Vault.openBackup(f, 'secret1')) as Map<String, dynamic>;
      j['packing'] = ['Broken'];
      j['past'] = [5];
      j['people'] = 'none';
      j['trips'] = [{'c': 5}];
      try {
        await b.mergeBackup(await Vault.backup(jsonEncode(j), 'secret1'), 'secret1');
      } catch (_) {
        expect(b.packing, isNot(contains('Broken')));
      }
      await a.save();
      await b.save();
    }, timeout: const Timeout(Duration(minutes: 4)));
  });

  test('the second network stays as one leaves it, and an old mistake is asked about once', () async {
    Store again(String s) => Store()..readBack(s);
    final a = Store();
    expect((a.backup, a.askNetwork), (true, false));
    var s = again(a.written);
    expect((s.backup, s.askNetwork), (true, false));
    s.backup = false;
    s = again(s.written);
    expect((s.backup, s.askNetwork), (false, false));
    // A file of 0.22.0 and before: always written as off.
    final j = jsonDecode(a.written) as Map
      ..remove('network')
      ..['backup'] = false;
    s = again(jsonEncode(j));
    expect((s.backup, s.askNetwork), (false, true));
    s = again(s.written);
    expect(s.askNetwork, isTrue);
    s.backup = true;
    s.askNetwork = false;
    s = again(s.written);
    expect((s.backup, s.askNetwork), (true, false));
  });

  Aircraft up(String cs, LatLon at, double track, {int ago = 0, String hex = 'abc001'}) => Aircraft(hex)
    ..update({'flight': cs, 't': 'A333', 'lat': at.lat, 'lon': at.lon, 'track': track, 'gs': 470, 'alt_baro': 36000, 'category': 'A5', 'seen_pos': ago}, DateTime.now());

  test('a followed plane that falls silent is still in the air until it must have landed', () {
    final lhr = offline.airport('EGLL')!, bey = offline.airport('OLBA')!, w = Watcher(), f = Favourite(FavKind.flight, 'MEA202');
    final p = destination(lhr.at, bearing(lhr.at, bey.at), 1000), now = DateTime.now();
    w.take(f, up('MEA202', p, bearing(p, bey.at), ago: 40 * 60));
    w.take(f, null);
    expect(w.of(f), isNotNull);
    expect(Watcher.quiet(w.of(f)!, now), isTrue);
    // The same after the app was closed.
    final again = Watcher()..recall(now);
    expect(again.of(f)?.callsign, 'MEA202');
    // Five hours of silence: it has landed.
    w.take(f, null);
    final late = Watcher()..recall(now.add(const Duration(hours: 5)));
    expect(late.of(f), isNull);
    // On the ground nothing is kept.
    expect(Watcher.stillUp(Aircraft('1')..onGround = true, now), isFalse);
    store.lastSeen = {};
  });

  test('a flight under another number is found by its airline and its way', () {
    final lhr = offline.airport('EGLL')!, bey = offline.airport('OLBA')!, p = unproject(greatCircle(lhr.at, bey.at, steps: 10)[5]);
    expect(couldBe(up('MEA9ZZ', p, bearing(p, bey.at)), 'MEA202', lhr, bey), isTrue);
    expect(couldBe(up('MEA9ZZ', p, bearing(p, lhr.at)), 'MEA202', lhr, bey), isFalse);
    expect(couldBe(up('BAW9ZZ', p, bearing(p, bey.at)), 'MEA202', lhr, bey), isFalse);
    expect(couldBe(up('MEA9ZZ', const LatLon(60, 25), 120), 'MEA202', lhr, bey), isFalse);
    final l = lookAlong(lhr, bey, likely: p);
    expect(l.first, p);
    expect(l.length, inInclusiveRange(4, 6));
    expect(lookAlong(offline.airport('NRT')!, offline.airport('JFK')!).length, lessThanOrEqualTo(6));
  });

  test('the light says whether the place is found', () {
    final now = DateTime.now();
    MyFix.here = null;
    expect(MyFix.light(now).$2, contains('not found'));
    MyFix.sats = (7, 2);
    expect(MyFix.light(now).$2, 'GPS: 7 satellites heard, 2 of them well. Four are needed');
    MyFix.sats = null;
    MyFix.set(const Here(LatLon(1, 2)), [1, 2, 3, 4, 5, 1, 18]);
    expect(MyFix.light(now).$2, 'GPS: your place is found, exact to 20 m');
    MyFix.set(const Here(LatLon(1, 2)), [1, 2, 3, 4, 5, 1, 400]);
    expect(MyFix.light(now).$2, startsWith('GPS: weak'));
    MyFix.set(const Here(LatLon(1, 2)), [1, 2, 3, 4, 5, 90, 10]);
    expect(MyFix.light(now).$2, contains(' s ago'));
    MyFix.here = null;
  });

  test('in the air there is nothing to prepare, and the picture has the real times', () {
    const t = Trip('MEA202', '2026-12-29', '13:45', '20:35', 'EGLL', 'OLBA');
    final d = DateTime.utc(2026, 12, 29, 13, 45);
    expect(underway(const [t], d.subtract(const Duration(hours: 5))), isFalse);
    final up = t.copy(off: d.millisecondsSinceEpoch ~/ 1000 + 3600);
    expect(underway([up], d.add(const Duration(hours: 2))), isTrue);
    expect(bandTimes(t, t), ('13:45', '20:35'));
    expect(bandTimes(up, up).$1, '14:45');
    expect(bandTimes(up, up).$2, isNot('20:35'));
  });

  test('a cancelled flight is nowhere, and the new one takes over what was ready', () {
    final day = DateTime.now().add(const Duration(days: 1)).toIso8601String().substring(0, 10);
    final a = Trip('MEA202', day, '13:45', '20:35', 'EGLL', 'OLBA', ref: 'ABC123'), b = a.copy(who: 'Anna');
    store.trips = [a, b];
    store.packed = {'${a.key}|Icon', 'other|Book'};
    store.callOff([a, b]);
    expect(store.trips, isEmpty);
    expect(store.past.any((t) => t.key == a.key), isFalse);
    expect(store.called.length, 2);
    final again = Store()..readBack(store.written);
    expect(again.called.length, 2);
    final n = Trip('BAW1', day, '18:00', '', 'EGLL', 'OLBA');
    store.replaced([a, b], n);
    expect(store.called, isEmpty);
    expect(store.packed, {'${n.key}|Icon', 'other|Book'});
    store.packed = {};
  });

  test('headwind now does not make the whole flight an hour late', () {
    // 7000 of 10400 km to go, slowed by the wind to 760 km/h for a while.
    final slow = minutesLeft(7000, 10400, 760), old = 6800 / 760 * 60 + 28;
    expect(slow, lessThan(old - 25));
    expect(slow, greaterThan(minutesLeft(7000, 10400, 900)));
    // Read from the screen of a real plane: 6086 km to go at 796 km/h, 7 h 22 min.
    const baltic = LatLon(54.6, 14), montreal = LatLon(45.47, -73.74);
    final west = usualWind(baltic, montreal), east = usualWind(montreal, baltic);
    expect(minutesLeft(6086, 10440, 796, west), closeTo(442, 8));
    // The high winds blow from west to east: against them there, with them back.
    expect(west, inInclusiveRange(-45, -8));
    expect(east, inInclusiveRange(8, 45));
    expect(minutesLeft(6086, 10440, null, west), greaterThan(minutesLeft(6086, 10440, null, east) + 8));
    // Close to the equator, and straight to the south, hardly any.
    expect(usualWind(const LatLon(1, 104), const LatLon(-1, 37)).abs(), lessThan(1));
    expect(usualWind(const LatLon(50, 10), const LatLon(35, 10)).abs(), lessThan(2));
    // Close to the goal only the measured speed counts.
    expect(minutesLeft(700, 10400, 760), closeTo(500 / 760 * 60 + 28, 1));
    expect(minutesLeft(150, 10400, 500), closeTo(21.75, .1));
    // The mean of some minutes, not one gust.
    Pace.clear();
    final now = DateTime.now();
    Pace.add(900, now);
    expect(Pace.add(800, now.add(const Duration(minutes: 1))), 850);
    expect(Pace.add(700, now.add(const Duration(minutes: 40))), 700);
    Pace.clear();
    // The timetable has a say far away, and none when it cannot be right.
    final a = offline.airport('EGLL')!, b = offline.airport('OLBA')!, t0 = DateTime.utc(2026, 12, 29, 15);
    final p = unproject(greatCircle(a.at, b.at, steps: 10)[2]);
    const t = Trip('MEA202', '2026-12-29', '13:45', '20:35', 'EGLL', 'OLBA'), wrong = Trip('MEA202', '2026-12-29', '13:45', '23:55', 'EGLL', 'OLBA'), none = Trip('MEA202', '2026-12-29', '13:45', '', 'EGLL', 'OLBA');
    expect(foreseen(wrong, p, 800, t0), foreseen(none, p, 800, t0));
    expect(foreseen(t, p, 800, t0)!.difference(foreseen(none, p, 800, t0)!).inMinutes.abs(), lessThan(25));
  });

  test('a landing time typed by hand stays, early or late', () {
    final b = offline.airport('OLBA')!, dep = DateTime.utc(2026, 12, 29, 13, 45);
    const plan = Trip('MEA202', '2026-12-29', '13:45', '20:35', 'EGLL', 'OLBA');
    final now = dep.add(const Duration(hours: 2)), planned = landingOf(plan)!;
    // 21:10 there is 35 minutes late.
    final at = clockNear(b, 21, 10, planned)!, t = sayLand(plan, at, now);
    expect(landingOf(t)!.difference(planned).inMinutes, 35);
    expect(Trip.fromJson(t.toJson())!.said, isTrue);
    // Seen in the air: the typed time stays.
    final half = unproject(greatCircle(offline.airport('EGLL')!.at, b.at, steps: 10)[4]);
    expect(landingOf(learn(t, Air.air, half, now, kmh: 850)), landingOf(t));
    // Earlier than planned works too, and a time that is over means landed.
    expect(landingOf(sayLand(plan, planned.subtract(const Duration(minutes: 20)), now))!.isBefore(planned), isTrue);
    expect(sayLand(plan, planned, planned.add(const Duration(minutes: 5))).landed, greaterThan(0));
    // Just after midnight belongs to the next day.
    expect(clockNear(b, 0, 10, DateTime.utc(2026, 12, 29, 21, 30))!.isAfter(DateTime.utc(2026, 12, 29, 21, 30)), isTrue);
  });

  test('the globe: there and back, the far side is hidden, and close up it is the flat map', () {
    const size = Size(390, 800);
    for (final (la, lo) in const [(0.0, 0.0), (45.0, 20.0), (-60.0, 170.0), (70.0, -100.0)]) {
      for (final z in const [2.2, 3.5, 4.8, 5.4, 5.9]) {
        final mid = project(la, lo), w = 256 * math.pow(2, z).toDouble(), r = Round(mid, w, z, size);
        expect((r.toScreen(mid) - size.center(Offset.zero)).distance, lessThan(.01));
        for (final d in const [Offset(60, 40), Offset(-90, 100), Offset(20, -110)]) {
          final s = size.center(Offset.zero) + d, q = r.fromScreen(s);
          // The flat map ends close to the poles.
          if (unproject(q).lat.abs() > 84) continue;
          expect((r.toScreen(q) - s).distance, lessThan(1.5), reason: '$la $lo $z $d');
        }
        if (z < 5) expect(Round.hidden(r.toScreen(project(-la, lo + 180))), isTrue);
        expect(r.mesh.box.isEmpty, isFalse);
        expect(r.mesh.at.length, lessThan(65535));
      }
    }
    final cam = MapCamera(const LatLon(48, 10), 5.999)..globe = true;
    final p = project(49.5, 12.5), a = cam.toScreen(p);
    cam.globe = false;
    expect((cam.toScreen(p) - a).distance, lessThan(1.5));
    // North is up in the middle and leans at the side.
    final r = Round(project(40, 0), 1024, 2, size);
    expect(r.lean(project(40, 0)).abs(), lessThan(.5));
    expect(r.lean(project(40, 50)).abs(), greaterThan(10));
    // Dragging to the right shows what lies in the west.
    final c = MapCamera(const LatLon(20, 10), 2.4)..globe = true;
    c.spin(const Offset(50, 0));
    expect(c.centre.lon, lessThan(5));
    c.show(const LatLon(-33, 151));
    expect(c.centre.lon, closeTo(151, .01));
  });

  test('the ruler measures the shortest way and takes the city under the finger', () {
    const mtl = LatLon(45.5, -73.57), jer = LatLon(31.78, 35.22);
    expect(rulerLegs(const [(mtl, ''), (jer, '')]).single, closeTo(8780, 60));
    expect(rulerLegs(const [(mtl, '')]), isEmpty);
    final cam = MapCamera(mtl, 7), at = cam.toScreen(project(45.52, -73.6));
    final m = rulerMark(unproject(cam.fromScreen(at)), (q) => (cam.toScreen(q) - at).distance, (a) => a.size == 3);
    expect(m.$2, contains('Montr'));
    expect(rulerMark(const LatLon(40, -40), (_) => 900, (_) => true).$2, isEmpty);
    expect(kmText(8.44), '8.4 km');
  });

  test('every page is in the menu once, and few lines are at the top', () {
    final all = [for (final x in menu) ...[x, ...x.inside]];
    expect(menu.length, lessThanOrEqualTo(9));
    expect({for (final x in all) x.name}.length, all.length);
    for (final x in all) {
      expect(x.on != null || x.hub.isNotEmpty, isTrue, reason: x.name);
    }
  });

  test('one is on one flight, together with those on the same plane', () {
    final now = DateTime.now().toUtc(), d = now.subtract(const Duration(hours: 2)), z = zoneTime(offline.airport('EGLL')!, d)!;
    String two(int n) => '$n'.padLeft(2, '0');
    final day = '${z.year}-${two(z.month)}-${two(z.day)}', t = Trip('MEA202', day, '${two(z.hour)}:${two(z.minute)}', '', 'EGLL', 'OLBA');
    store.trips = [t, Trip(t.callsign, day, t.dep, '', 'EGLL', 'OLBA', who: 'Anna'), Trip('BAW1', day, t.dep, '', 'EGLL', 'OLBA', who: 'Mum')];
    expect(withMe(t), ['Anna']);
    // In the air: what is left and what is flown make the whole way.
    store.trips = [t.copy(off: d.millisecondsSinceEpoch ~/ 1000 + 900), ...store.trips.skip(1)];
    final n = AloftNow.of(now)!;
    expect(n.toGo + n.flown, closeTo(distanceKm(offline.airport('EGLL')!.at, offline.airport('OLBA')!.at), 40));
    expect((n.real, n.kmh! > 300 && n.kmh! < 1000), (false, true));
    MyFix.set(Here(n.here.at, kmh: 905));
    expect((AloftNow.of(now)!.real, AloftNow.of(now)!.kmh), (true, 905));
    MyFix.here = null;
    expect(flyingNow(now), isTrue);
    store.trips = [];
    expect(flyingNow(now), isFalse);
  });

  test('two houses side by side both stay, the same place is shown once', () {
    final all = pilgrim.shown({'pilgrim', 'catholic'});
    expect(all.where((h) => h.name.contains('Harissa')).length, 2);
    for (final e in Pilgrim.same.entries) {
      expect(pilgrim.places.where((h) => h.name == e.key).length, 1, reason: e.key);
      expect(pilgrim.catholic.where((h) => h.name == e.value).length, 1, reason: e.value);
      expect(all.where((h) => h.name == e.key || h.name == e.value).length, 1);
      expect(pilgrim.other(pilgrim.places.firstWhere((h) => h.name == e.key))?.name, e.value);
    }
  });

  test('the seven councils, each at its place', () {
    expect([for (final c in Council.all) c.year], [325, 381, 431, 451, 553, 680, 787]);
    for (final c in Council.all) {
      expect(pilgrim.places.where((h) => h.name == c.place && h.sorts.contains('council')).length, 1, reason: c.place);
    }
    expect(pilgrim.shown({'pilgrim'}, {'council'}).map((h) => h.name), contains('Ephesus'));
    expect(pilgrim.shown({'pilgrim'}, {'bible'}).map((h) => h.name), contains('Ephesus'));
  });

  test('a feast is counted from the day one arrives', () {
    // Leaves on the evening of the 13th and lands on the 14th.
    const t = Trip('MEA1', '2027-08-13', '22:00', '03:00', 'EGLL', 'OLBA');
    final land = zoneTime(offline.airport('OLBA')!, landingOf(t)!)!;
    expect(land.day, 14);
  });

  test('the great rivers are there, in every language', () async {
    final l = await Rivers.load();
    for (final (l2, names) in const [('en', ['Tigris', 'Euphrates', 'Nile', 'Danube', 'Amazon', 'Rhine']), ('el', ['Τίγρης', 'Ευφράτης', 'Νείλος'])]) {
      useLanguage(l2);
      expect({for (final r in l) r.name}, containsAll(names));
    }
    useLanguage('en');
    expect(l.every((r) => r.from >= 2.6), isTrue);
    for (final (l2, names) in const [('en', ['Sea of Galilee', 'Dead Sea', 'Lake Victoria', 'Lake Baikal', 'Lake Superior', 'Lake Van']), ('fr', ['Lac Léman', 'Lac de Tibériade', 'Lac Supérieur']), ('de', ['Bodensee', 'See Genezareth'])]) {
      useLanguage(l2);
      expect({for (final x in Lake.all) x.name}, containsAll(names));
    }
    useLanguage('en');
    for (final x in Lake.all) {
      final p = unproject(x.pos);
      expect(p.lat.abs() < 80 && p.lon.abs() <= 180, isTrue);
    }
  });

  test('the church directory: close ones first, nothing personal in it', () async {
    final mtl = offline.airport('CYUL')!, l = await Churches.near(mtl.at, km: 60);
    expect(l.length, greaterThan(5));
    for (var i = 1; i < l.length; i++) {
      expect(l[i].$2, greaterThanOrEqualTo(l[i - 1].$2));
    }
    for (final a in ['OLBA', 'LGAV', 'EGLL', 'UUEE', 'YSSY']) {
      final x = await Churches.near(offline.airport(a)!.at);
      expect(x, isNotEmpty, reason: a);
      for (final (c, _) in x) {
        expect('${c.name}${c.street}${c.times}${c.web}'.contains(RegExp(r'\w@\w')), isFalse, reason: c.name);
      }
    }
    expect(await Churches.near(const LatLon(-48, -123)), isEmpty);
    // Across the date line without a jump.
    await Churches.near(const LatLon(-17, 179.9));
  });

  group('several devices', () {
    // Behaves like the website: it keeps one closed box and its number.
    late Map<String, (String, int, String)> site;
    late List<Map<String, String>> sent;
    Future<(int, Map<String, dynamic>)> web(Map<String, String> f) async {
      sent.add(f);
      Map<String, dynamic> yes(int rev, [String d = '']) =>
          {'success': true, 'data': {'rev': rev, 'data': d}};
      final b = site[f['id']];
      final mine = b != null && b.$1 == f['token'];
      if (f['op'] == 'get') return (200, mine ? yes(b.$2, b.$3) : yes(0));
      if (f['op'] == 'del') {
        site.remove(f['id']);
        return (200, yes(0));
      }
      if ((b?.$2 ?? 0) != int.parse(f['rev']!)) return (409, <String, dynamic>{});
      site[f['id']!] = (f['token']!, (b?.$2 ?? 0) + 1, f['data']!);
      return (200, yes((b?.$2 ?? 0) + 1));
    }

    Future<Syncer> device() async {
      final d = Directory.systemTemp.createTempSync('sy');
      final s = Store(testDir: d);
      addTearDown(() async {
        await s.save();
        d.deleteSync(recursive: true);
      });
      await s.start();
      final y = Syncer(s, ask: web);
      addTearDown(y.turnOff);
      return y;
    }

    setUp(() {
      site = {};
      sent = [];
    });

    test('two devices end up the same, and removals are not undone', () async {
      final a = await device(), b = await device();
      a.store.favs = [Favourite(FavKind.flight, 'MEA202', who: 'Mum', tags: {'Family'}), Favourite(FavKind.airport, 'CYUL')];
      b.store.favs = [Favourite(FavKind.plane, 'C-GITS')];
      await a.turnOn(SyncKey.make(), fresh: true);
      await b.turnOn(SyncKey.read(a.key!.shown.toLowerCase())!, fresh: false);
      expect(b.store.favs.length, 3);
      await a.run();
      Set<String> ids(Syncer s) => {for (final f in s.store.favs) f.id};
      expect(ids(a), {'MEA202', 'CYUL', 'C-GITS'});
      // One removes, the other edits something else at the same time.
      a.store.favs.removeWhere((f) => f.id == 'CYUL');
      b.store.fav(FavKind.flight, 'MEA202')!.arr = '20:35';
      b.store.trips.add(const Trip('MEA201', '2026-12-29', '08:00', '', 'OLBA', 'EGLL'));
      await a.run();
      await b.run();
      await a.run();
      expect(ids(a), {'MEA202', 'C-GITS'});
      expect(ids(b), ids(a));
      expect(a.store.fav(FavKind.flight, 'MEA202')!.arr, '20:35');
      expect(a.store.fav(FavKind.flight, 'MEA202')!.who, 'Mum');
      expect(a.store.trips.single.callsign, 'MEA201');
    });

    test('the website never gets the key or anything readable', () async {
      final a = await device();
      a.store.favs = [Favourite(FavKind.flight, 'MEA202', who: 'Mum')];
      await a.turnOn(SyncKey.make(), fresh: true);
      final all = jsonEncode(sent);
      for (final s in ['MEA202', 'Mum', 'Family', a.key!.raw, a.key!.shown]) {
        expect(all, isNot(contains(s)));
      }
      final p = sent.firstWhere((f) => f['op'] == 'put')['data']!;
      expect(RegExp(r'^[A-Za-z0-9+/=.]+$').hasMatch(p), isTrue);
      await a.store.save();
      // The key is not in a backup, and not readable on the device either.
      final back = await Vault.openBackup(await a.store.makeBackup('secret1'), 'secret1');
      expect(back, isNot(contains(a.key!.raw)));
    }, timeout: const Timeout(Duration(minutes: 3)));

    test('past flights, travellers and passports come along too', () async {
      final a = await device(), b = await device();
      a.store.past = [const Trip('MEA202', '2026-01-02', '08:00', '', 'EGLL', 'OLBA', who: 'Anna')];
      a.store.people = [const Traveller('Me', 'me'), const Traveller('Anna', 'wife', number: 'LR1234567', until: '2031-04-30')];
      a.store.visited = {'x1'};
      a.store.packing = ['Icon'];
      a.store.packed = {'Icon'};
      b.store.past = [const Trip('ACA1', '2025-01-02', '08:00', '', 'CYYZ', 'RJTT')];
      await a.turnOn(SyncKey.make(), fresh: true);
      expect(jsonEncode(sent), isNot(contains('LR1234567')));
      await b.turnOn(a.key!, fresh: false);
      await a.run();
      for (final s in [a.store, b.store]) {
        expect({for (final t in s.past) t.callsign}, {'MEA202', 'ACA1'});
        expect(s.people.firstWhere((p) => p.name == 'Anna').number, 'LR1234567');
        expect(s.visited, {'x1'});
        expect(s.packed, {'Icon'});
      }
      // A finished flight moves on both, once; a traveller removed is gone.
      b.store.people.removeWhere((p) => p.name == 'Anna');
      const t = Trip('MEA210', '2026-02-03', '12:05', '17:30', 'LFPG', 'OLBA');
      a.store.trips = [t];
      await a.run();
      await b.run();
      a.store.trips = [];
      a.store.past = [...a.store.past, t];
      await a.run();
      await b.run();
      expect(b.store.trips, isEmpty);
      expect(b.store.past.where((x) => x.callsign == 'MEA210').length, 1);
      expect(a.store.people.any((p) => p.name == 'Anna'), isFalse);
      // An empty new device never empties the others.
      final c = await device();
      await c.turnOn(a.key!, fresh: false);
      await a.run();
      expect(a.store.past.length, 3);
      expect(c.store.past.length, 3);
    });

    test('many years of flights still fit', () async {
      final a = await device(), b = await device();
      a.store.past = [
        for (var i = 0; i < 2000; i++)
          Trip('MEA${100 + i % 800}', '20${10 + i ~/ 365}-0${1 + i % 9}-${10 + i % 19}', '12:05', '17:30', 'LFPG', 'OLBA', who: 'P${i % 5}')
      ];
      await a.turnOn(SyncKey.make(), fresh: true);
      expect(site.values.single.$3.length, lessThan(300000));
      await b.turnOn(a.key!, fresh: false);
      expect(b.store.past.length, {for (final t in a.store.past) t.key}.length);
    });

    test('what an older version only carried along is taken in', () async {
      final a = await device();
      const t = Trip('MEA202', '2026-01-02', '08:00', '', 'EGLL', 'OLBA');
      a.store.syncOther = {'h:${t.key}': t.toJson(), 'z:new': 1};
      a.store.syncKey = SyncKey.make().raw;
      a.store.syncBase = {...a.store.syncOther};
      await a.store.save();
      final s = Store(testDir: a.store.testFolder);
      await s.start();
      expect(s.past.single.callsign, 'MEA202');
      expect(s.syncOther.keys, ['z:new']);
    });

    test('wrong keys, a spoiled copy and a quiet website change nothing', () async {
      final a = await device();
      a.store.favs = [Favourite(FavKind.airport, 'CYUL')];
      expect(SyncKey.read('ST-1234'), isNull);
      await expectLater(a.turnOn(SyncKey.make(), fresh: false), throwsA(isA<SyncProblem>()));
      expect(a.on, isFalse);
      await a.turnOn(SyncKey.make(), fresh: true);
      final id = site.keys.single, b = site[id]!;
      site[id] = (b.$1, b.$2 + 1, 'QUJDREVGR0hJSktM.QUJD.QUJDREVGR0hJSktMTU5PUA==');
      await a.run();
      expect(a.problem, isNotEmpty);
      expect(a.store.favs.single.id, 'CYUL');
      final c = await device();
      c.ask = (_) async => throw const SocketException('off');
      await expectLater(c.turnOn(SyncKey.make(), fresh: true), throwsA(isA<SyncProblem>()));
      expect(c.on, isFalse);
    });

    test('deleting the copy stops every device, and no flight is lost', () async {
      final a = await device(), b = await device();
      a.store.favs = [Favourite(FavKind.airport, 'CYUL')];
      await a.turnOn(SyncKey.make(), fresh: true);
      await b.turnOn(a.key!, fresh: false);
      await a.erase();
      expect(a.on, isFalse);
      await b.run();
      expect(b.on, isFalse);
      expect(b.store.syncEnded, isTrue);
      expect(site, isEmpty);
      expect(b.store.favs.single.id, 'CYUL');
    });

    test('saving at the same moment loses nothing', () async {
      final a = await device(), b = await device();
      await a.turnOn(SyncKey.make(), fresh: true);
      await b.turnOn(a.key!, fresh: false);
      a.store.favs.add(Favourite(FavKind.airport, 'CYUL'));
      b.store.favs.add(Favourite(FavKind.airport, 'OLBA'));
      await Future.wait([a.run(), b.run()]);
      await a.run();
      await b.run();
      expect({for (final f in a.store.favs) f.id}, {'CYUL', 'OLBA'});
      expect({for (final f in b.store.favs) f.id}, {'CYUL', 'OLBA'});
    });
  });

  test('out-and-back flights: the leg follows the direction of travel', () {
    final doh = offline.airport('DOH')!, jed = offline.airport('JED')!;
    final mid = unproject(greatCircle(doh.at, jed.at)[24]);
    final stops = [doh, jed, doh];
    expect(pickLeg(stops, mid, bearing(mid, jed.at))!.to.iata, 'JED');
    expect(pickLeg(stops, mid, bearing(mid, doh.at))!.to.iata, 'DOH');
    // Heading the other way on a one-way route is shown as uncertain.
    expect(pickLeg([doh, jed], mid, bearing(mid, doh.at))!.sure, isFalse);
    expect(pickLeg([doh, jed], mid, bearing(mid, jed.at))!.sure, isTrue);
  });

  test('every airport has a clock that exists', () {
    tzdata.initializeTimeZones();
    for (final a in offline.airports) {
      expect(zoneTime(a, DateTime(2026, 7, 1)), isNotNull, reason: '${a.icao} ${a.tz}');
    }
    final t = DateTime.utc(2026, 7, 1, 12);
    expect(zoneTime(offline.airport('DOH')!, t)!.hour, 15);
    expect(zoneTime(offline.airport('LHR')!, t)!.hour, 13);
    expect(zoneTime(offline.airport('LHR')!, DateTime.utc(2026, 12, 1, 12))!.hour, 12);
  });

  test('landing times are an honest range', () {
    final a = live.ingest(body).first;
    final r = FlightRoute(offline.airport('ATH')!, offline.airport('LHR')!);
    final now = DateTime(2026, 7, 1, 12, 2), l = r.landing(a, a.at, now)!;
    expect(l.$2.difference(l.$1).inMinutes, inInclusiveRange(10, 20));
    expect(l.$1.minute % 5, 0);
    final mid = now.add(r.timeLeft(a, a.at)!);
    expect(mid.isAfter(l.$1) && mid.isBefore(l.$2), isTrue);
    expect(leaveHomeAt(DateTime(2026, 1, 1, 19, 20), 40, 60), DateTime(2026, 1, 1, 19, 0));
  });

  test('updates: only a higher number counts', () {
    expect(Updater.newer('0.2.1', '0.2.0'), isTrue);
    expect(Updater.newer('0.10.0', '0.9.9'), isTrue);
    expect(Updater.newer('0.2.0', '0.2.0'), isFalse);
    expect(Updater.newer('0.1.9', '0.2.0'), isFalse);
  });

  test('a landing needs two signals, and a lost signal is never a landing', () {
    store = Store(testDir: Directory.systemTemp);
    final w = Watcher(), f = Favourite(FavKind.plane, 'SX-NEB', alert: true, who: 'Mum');
    final a = Aircraft('x1');
    void at(bool ground, int s) {
      a.onGround = ground;
      a.seen = DateTime.now().add(Duration(seconds: s));
      w.take(f, a);
    }

    at(false, 0);
    at(true, 10);
    w.take(f, a);
    at(false, 20);
    w.take(f, null);
    expect(w.said, isEmpty);
    at(true, 30);
    at(true, 40);
    at(true, 50);
    expect(w.said, ['Mum has landed']);
    final again = Favourite.fromJson(f.toJson())!;
    expect((again.who, again.drive, again.wait), ('Mum', null, 45));
  });

  test('booking sites: airline names, a reference and several pages', () {
    String one(String s) => [for (final t in readTicketText(s, buying)) '${t.callsign} ${t.day} ${t.from}-${t.to} ${t.dep}-${t.arr} ${t.ref}'].join('; ');
    // The order in which Expedia prints a trip.
    const expedia = 'Trip to Beirut Expedia itinerary: 72700000000000 Flight to London Dec 28, 2026 Air France '
        'Confirmation: K7XQ2M London to Paris 8:00 a.m. Departs Mon, Dec 28 London, England, United Kingdom (LHR-Heathrow) '
        '10:20 a.m. Arrives Mon, Dec 28 Paris, France (CDG-Roissy-Charles de Gaulle) Terminal 2E 1h 20m duration Air France 1681 Economy / Coach (Q) '
        'Paris to Beirut 12:05 p.m. Departs Mon, Dec 28 Paris, France (CDG-Roissy-Charles de Gaulle) '
        '5:30 p.m. Arrives Mon, Dec 28 Beirut, Lebanon (BEY-Rafic Hariri Intl.) 4h 25m duration Middle East Airlines 210 Economy '
        'Traveller info Ticket # 0570000000000 Taxes and fees CA \$165.16 Groß Gerau ﬁne print';
    expect(one(expedia), 'AFR1681 2026-12-28 EGLL-LFPG 08:00-10:20 K7XQ2M; MEA210 2026-12-28 LFPG-OLBA 12:05-17:30 K7XQ2M');
  });

  test('every page of the app speaks the language that was chosen', () async {
    await loadLanguages();
    useLanguage('de');
    expect(tr('Trips'), 'Reisen');
    expect(tr('{0} to {1}', ['A', 'B']), 'A nach B');
    expect(tripWhen(const Trip('', '2026-12-28', '08:00', '', 'EGLL', 'LFPG')), 'Mo. 28 Dez., 08:00');
    expect([for (final p in tabPages.values) p.$4], contains('Trips'));
    useLanguage('en');
    expect(tr('Trips'), 'Trips');
  });

  test('doubles and flights that cannot both be true', () {
    const a = Trip('MEA202', '2025-09-05', '13:45', '20:35', 'EGLL', 'OLBA', seat: '14A');
    // The same flight: once more, without a number, or under another airline.
    expect(clashOf(a, a), Clash.same);
    expect(clashOf(a, const Trip('', '2025-09-05', '', '', 'EGLL', 'OLBA')), Clash.same);
    expect(clashOf(a, const Trip('AFR9', '2025-09-05', '13:45', '', 'EGLL', 'OLBA')), Clash.same);
    // Somebody else may sit in it, and it goes every week.
    expect(clashOf(a, a.copy(who: 'Anna')), isNull);
    expect(clashOf(a, a.copy(day: '2025-09-12')), isNull);
    // In the air at the same time, also from another airport.
    expect(clashOf(a, const Trip('BAW304', '2025-09-05', '14:00', '16:20', 'EGLL', 'LFPG')), Clash.both);
    expect(clashOf(a, const Trip('AFR1', '2025-09-05', '15:00', '18:00', 'LFPG', 'LGAV')), Clash.both);
    expect(clashOf(a, const Trip('', '2025-09-05', '', '', 'EGLL', 'LFPG')), Clash.both);
    // A change of planes, and there and back on one day, are fine.
    const one = Trip('SXS807', '2025-09-05', '10:45', '12:30', 'OLBA', 'LTBJ'), two = Trip('SXS920', '2025-09-05', '15:20', '18:45', 'LTBJ', 'LEMD');
    expect(clashOf(one, two), isNull);
    expect(clashOf(const Trip('', '2025-09-05', '', '', 'OLBA', 'LTBJ'), const Trip('', '2025-09-05', '', '', 'LTBJ', 'LEMD')), isNull);
    expect(clashOf(const Trip('A', '2025-09-05', '08:00', '09:00', 'OLBA', 'LCLK'), const Trip('B', '2025-09-05', '18:00', '19:00', 'LCLK', 'OLBA')), isNull);
    // Reading a ticket again adds nothing and keeps what was typed.
    final again = fitIn([a.copy(seat: '', ref: 'K7XQ2M')], [a]);
    expect([again.doubles, again.add.length, again.add.single.seat, again.add.single.ref, again.drop.length, again.against.length], [1, 1, '14A', 'K7XQ2M', 1, 0]);
    expect(fitIn([one, two], [a]).against.length, 1);
    expect(clashes([one, two, a, a.copy(who: 'Anna')]).length, 1);
  });

  test('the year of an old trip', () {
    String days(String s) => [for (final t in readTicketText(s, buying)) t.day].join(' ');
    String trip(String head, String day) => '$head London to Beirut 1:45 p.m. Departs $day London (LHR-Heathrow) '
        '8:35 p.m. Arrives $day Beirut, Lebanon (BEY-Rafic Hariri Intl.) Middle East Airlines 202 Economy';
    // A change of planes with flight numbers that no list knows. Made up.
    final change = readTicketText('Flight to Rome Oct 4, 2024 SunExpress Confirmation: QX7PLM Expedia itinerary: 72700000000000 '
        'Larnaca to Rome 10:45 a.m. Departs Fri, Oct 4 Larnaca, Cyprus (LCA-Larnaca Intl.) 12:30 p.m. Arrives Fri, Oct 4 '
        'Izmir, Türkiye (ADB-Adnan Menderes) 1h 45m duration SunExpress 8071 Economy / Coach (Y) Layover: 2h 50m '
        '3:20 p.m. Departs Fri, Oct 4 Izmir, Türkiye (ADB-Adnan Menderes) 6:45 p.m. Arrives Fri, Oct 4 '
        'Rome, Italy (FCO-Fiumicino - Leonardo da Vinci Intl., all terminals) 4h 25m duration SunExpress 9201 Economy / Coach (Y) '
        'Total duration: 9h Payment details CA \$726.86 Stay in Rome Oct 4, 2024 - Oct 5, 2024 Check in Fri, Oct 4 3:00 PM', buying);
    expect([for (final t in change) '${t.callsign} ${t.day} ${t.from}-${t.to} ${t.dep}-${t.arr} ${t.ref}'],
        ['SXS8071 2024-10-04 LCLK-LTBJ 10:45-12:30 QX7PLM', 'SXS9201 2024-10-04 LTBJ-LIRF 15:20-18:45 QX7PLM']);
    // Printed today, the year only at the top, beside the payment, or nowhere.
    expect(days(trip('12/23/2026 Expedia Flight to Beirut Dec 28, 2023', 'Thu, Dec 28')), '2023-12-28');
    expect(days(trip('Expedia Booked on Oct 3, 2022', 'Wed, Dec 28')), '2022-12-28');
    expect(days(trip('Booked on Nov 20, 2021', 'Jan 3')), '2022-01-03');
    expect(days(trip('Expedia itinerary: 72700000000000', 'Tue, Mar 5')), '2024-03-05');
    expect(days(trip('Expedia', 'jeudi 28 déc.')), '2023-12-28');
    expect(days(trip('Expedia', 'Mon, Dec 28')), '2026-12-28');
    expect(days(trip('Expedia', 'Sun, Jan 3')), '2027-01-03');
    expect(days(trip('Date of birth: May 4, 1961 Expedia', 'Dec 28, 2019')), '2019-12-28');
    final before = store.past, coming = store.trips;
    store.past = [];
    store.trips = [];
    store.saveTrips(const [Trip('MEA202', '2020-12-28', '', '', 'EGLL', 'OLBA')]);
    expect([store.past.length, store.trips.length], [1, 0]);
    store.past = before;
    store.trips = coming;
    // A boarding pass that says when it was made.
    const p = 'M1DOE/JOHN            EK7XQ2M LHRBEYME 0202 362Y014A0012 147>5180  3362BME ';
    expect(readPass(p, buying).single.day, '2023-12-28');
  });

  test('words that were read from a photo', () {
    final t = readTicketText('Your booking is confirmed\nBooking reference: K7XQ2M\n\nMonday, 28 December 2026\nME 202\n\n13:45 London Heathrow (LHR)\n20:35 Beirut (BEY)\n\nMiddle East Airlines, Airbus A321neo\nSeat 14A, Economy\nBags: 1 x 23 kg included', buying).single;
    expect([t.callsign, t.day, t.dep, t.arr, t.seat, t.ref], ['MEA202', '2026-12-28', '13:45', '20:35', '14A', 'K7XQ2M']);
  });

  test('names on a ticket, however it is written', () async {
    expect(airlineName('KHOURY/ANNA MARIA MRS'), 'Anna Maria Khoury');
    expect(airlineName('HADDAD/GEORGEMR'), 'George Haddad');
    expect(airlineName('SAAB/AMR'), 'Amr Saab');
    expect(readNames(const [], 'Passenger name: KHOURY/ANNA MRS\nTicket 076 1234567890\nHADDAD/GEORGE MR'), ['Anna Khoury', 'George Haddad']);
    expect(readNames(const [], 'Traveler(s)\nGeorge Haddad\nAdult\nMaya Haddad\nChild\nMiddle East Airlines\nBeirut'), ['George Haddad', 'Maya Haddad']);
    expect(readNames(const [], 'Reisende: Karl Müller, Eva Müller'), ['Karl Müller', 'Eva Müller']);
    expect(readNames(const [], 'Dear Mr John Smith Adult 1\nBaggage 23 KG/50 LB, PDF/HTML'), ['John Smith']);
    expect(readNames(const [], 'New York to London Heathrow. British Airways. Price Summary Total'), isEmpty);
    expect(readNames([codes['one']], ''), hasLength(1));
    expect([fits('Marcus John', 'MJ'), fits('Marcus John', 'M.J.'), fits('Marcus John', 'Marcus'), fits('Marcus John', 'Marc'), fits('Marcus John', 'Anna')], [2, 2, 3, 1, 0]);
    expect(fits('Marcus John', 'Junior', const ['Marcus John']), 3);
    final mj = Traveller.fromJson(jsonDecode(jsonEncode(const Traveller('MJ', 'friend', until: '2031-01-01').onTicket('Marcus John').toJson())))!;
    expect([mj.name, mj.until, ...mj.tickets], ['MJ', '2031-01-01', 'Marcus John']);
    expect(shortName('Anna Khoury', const ['Mum']), 'Anna');
    expect(shortName('Anna Khoury', const ['anna']), 'Anna Khoury');
    final (l, n) = await readTicket(utf8.encode('Passenger: KHOURY/ANNA MRS\nFlight ME 202 28 Dec 2026 London LHR to Beirut BEY Departure 13:45 Arrival 20:35'), now: buying);
    expect([l.length, ...n], [1, 'Anna Khoury']);
    expect(jsonEncode(l.first.toJson()), isNot(contains('KHOURY')));
  });

  test('directions in the sky', () {
    const beirut = LatLon(33.89, 35.5);
    final over = towards(beirut, 0, beirut, 10000), east = towards(beirut, 0, destination(beirut, 90, 100), 10000);
    expect(over.height, closeTo(90, .1));
    expect(east.azimuth, closeTo(90, .5));
    // Ten kilometres high and a hundred away, a little less for the round earth.
    expect(east.height, closeTo(5.2, .15));
    final g = Gaze.to(90, 5);
    expect((g.spot(east, Offset.zero, 800)!).distance, lessThan(8));
    expect(g.spot(Vec.at(100, 5), Offset.zero, 800)!.dx, greaterThan(100));
    expect(g.spot(Vec.at(90, 15), Offset.zero, 800)!.dy, lessThan(-100));
    expect(g.spot(Vec.at(270, 0), Offset.zero, 800), isNull);
    // A phone held upright, its back to the north: right is east, top is up.
    final p = Gaze.phone(const [1, 0, 0, 0, 0, -1, 0, 1, 0], 0);
    expect(p.ahead.azimuth, closeTo(0, .01));
    expect(p.right.azimuth, closeTo(90, .01));
    expect(p.up.height, closeTo(90, .01));
    expect(Gaze.phone(const [1, 0, 0, 0, 0, -1, 0, 1, 0], 5).ahead.azimuth, closeTo(5, .01));
    // The North Star stands as high as the place lies north; new and full moon of January 2000.
    final t = DateTime.utc(2026, 12, 24, 20);
    expect(lightOver(beirut, starOver(2.53, 89.26, t)).height, closeTo(33.9, 1));
    expect(moonLit(DateTime.utc(2000, 1, 6, 18)), lessThan(.02));
    expect(moonLit(DateTime.utc(2000, 1, 21, 5)), greaterThan(.98));
  });

  test('feasts of the holy places fall on their days', () {
    expect(pascha(2027), DateTime(2027, 5, 2));
    expect(pascha(2026), DateTime(2026, 4, 12));
    Feast f(String n) => Feast.of(pilgrim.all.firstWhere((h) => h.name.startsWith(n)))!;
    expect(f('Bethlehem').next(DateTime(2026, 12, 29)), DateTime(2027, 1, 7));
    expect(f('Bethlehem').next(DateTime(2027, 1, 7, 18)), DateTime(2027, 1, 7));
    expect(f('Bethlehem').next(DateTime(2027, 1, 8)), DateTime(2028, 1, 7));
    expect(f('Saint Catherine').next(DateTime(2027, 1, 1)), DateTime(2027, 12, 8));
    expect(f('River Jordan').next(DateTime(2027, 1, 1)), DateTime(2027, 1, 19));
    expect(f('Tinos').next(DateTime(2027, 1, 1)), DateTime(2027, 8, 15));
    expect(f('Phanar').next(DateTime(2027, 1, 1)), DateTime(2027, 5, 3));
    expect(f('Phanar').next(DateTime(2026, 1, 1)), DateTime(2026, 4, 23));
    expect(f('Mount of Olives').next(DateTime(2027, 1, 1)), DateTime(2027, 6, 10));
    expect(Feast.all.length, 110);
    for (final l in languages.keys) {
      useLanguage(l);
      for (final f in Feast.all) {
        expect(f.name.length > 2, isTrue);
      }
      for (final w in pilgrim.paths) {
        expect(w.title.isNotEmpty && w.words.length > 40, isTrue, reason: '$l ${w.title}');
        for (var i = 0; i < w.stops.length; i++) {
          expect(w.stops[i].$1.isNotEmpty, isTrue);
        }
      }
    }
    useLanguage('en');
    expect(pilgrim.paths.length, 8);
    final near = feastsAround(DateTime(2027, 8, 1), home: false, trips: const [Trip('MEA1', '2027-08-13', '10:00', '12:00', 'LGAV', 'OLBA')]);
    expect(near.map((x) => x.$1.place.name), contains('Balamand'));
    expect(feastsAround(DateTime(2027, 8, 1), home: false, trips: const [Trip('MEA1', '2027-08-16', '10:00', '12:00', 'LGAV', 'OLBA')]).where((x) => x.$1.place.name == 'Balamand'), isEmpty);
  });

  test('how early at the airport: the flight, then all flights, then the usual', () {
    store.lead = 0;
    const abroad = Trip('MEA202', '2026-12-31', '13:45', '20:35', 'EGLL', 'OLBA'), inside = Trip('OAL1', '2026-12-31', '13:45', '14:35', 'LGAV', 'LGTS');
    expect((leadMinutes(abroad), leadMinutes(inside)), (180, 120));
    store.lead = 90;
    expect((leadMinutes(abroad), leadMinutes(abroad.copy(lead: 0)), leadMinutes(abroad.copy(lead: 240))), (90, 180, 240));
    store.lead = 0;
    expect(Trip.fromJson(abroad.copy(lead: 90).toJson())!.lead, 90);
    expect(Trip.fromJson(abroad.toJson())!.lead, isNull);
  });

  test('the notification of a flight says when, where and how early', () {
    store.lead = 0;
    const t = Trip('MEA202', '2026-12-31', '13:45', '20:35', 'EGLL', 'OLBA', gate: 'B12', seat: '14A', home: 45);
    final d = departure(t)!, c = Watcher.flightCard(t, '', offline.airport('EGLL')!, d, d.add(const Duration(minutes: 20)), '');
    expect(c['title'], 'ME 202: London to Beirut');
    expect(c['body'], 'Thu 31 Dec, 13:45, Gate B12');
    expect(c['more'], contains('10:45'));
    expect(c['more'], contains('Seat 14A'));
    expect(c['when'], d.millisecondsSinceEpoch);
    expect(jsonDecode(jsonEncode(c))['id'], t.key);
  });

  test('terminals: names on the map, on the ticket and with the trip', () async {
    expect((termOf('Terminal 2E - Hall K'), termOf('Heathrow Terminal 5B'), termOf('Main building')), ('2E', '5B', ''));
    expect((sameTerm('Terminal 2B', '2'), sameTerm('Terminal 2B', 'T2'), sameTerm('Terminal 2B', '2B'), sameTerm('Terminal 3', '2'), sameTerm('Terminal 3', '')), (true, true, true, false, false));
    expect(termsOf((await world.readMap('LFPG'))!), containsAll(['1', '3']));
    expect(termsOf((await world.readMap('EGLL'))!), containsAll(['3', '4', '5']));
    const t = Trip('MEA202', '2026-12-31', '13:45', '20:35', 'EGLL', 'OLBA', term: '4', termIn: '1');
    final u = Trip.fromJson(jsonDecode(jsonEncode(t.toJson())))!;
    expect((u.term, u.termIn, u.copy(gate: '7').term), ('4', '1', '4'));
    expect(passportBetween(t), isTrue);
    expect(passportBetween(const Trip('AFR1', '2026-12-31', '13:45', '', 'LFPG', 'EDDF')), isFalse);
    expect(passportBetween(const Trip('AFR1', '2026-12-31', '13:45', '', 'LFPG', 'LFMN')), isFalse);
  });

  test('my flight is found among the planes, that of yesterday is not', () {
    final now = DateTime.now().toUtc(), before = store.trips;
    Trip at(DateTime d) {
      final z = zoneTime(offline.airport('EGLL')!, d)!;
      return Trip('MEA202', dayKey(z), '${z.hour}'.padLeft(2, '0') + ':' + '${z.minute}'.padLeft(2, '0'), '', 'EGLL', 'OLBA');
    }
    final a = Aircraft('74807a')..update({'flight': 'MEA202', 'lat': 47.0, 'lon': 12.0, 'gs': 460, 'track': 110, 'alt_baro': 37000, 'seen_pos': 1}, DateTime.now());
    store.trips = [at(now.subtract(const Duration(hours: 1)))];
    expect(Mine.of(a), isNotNull);
    expect(Mine.label(store.trips.first), 'My flight ME 202');
    store.trips = [at(now.add(const Duration(hours: 4)))];
    expect(Mine.of(a), isNull);
    store.trips = [];
    expect(Mine.of(a), isNull);
    store.trips = before;
  });

  test('one\'s own plane is found under another number, and the last sure place counts', () {
    final from = offline.airport('OTHH')!, to = offline.airport('EGLL')!, now = DateTime.now();
    Aircraft plane(String hex, String cs, double lat, double lon, {int alt = 37000, double track = 310}) => Aircraft(hex)
      ..update({'flight': cs, 't': 'B77W', 'lat': lat, 'lon': lon, 'track': track, 'gs': 470, 'alt_baro': alt, 'category': 'A5'}, now);
    const near = LatLon(44.0, 26.0);
    final mine = plane('06a001', 'QTR94K', 44.5, 25.0), far = plane('06a002', 'QTR88L', 39.0, 36.5), next = plane('06a003', 'QTR77X', 43.6, 26.9);
    final back = plane('06a004', 'QTR66Y', 44.1, 26.1, track: 125), other = plane('06a005', 'MEA201', 44, 26), low = plane('06a006', 'QTR55Z', 44, 26, alt: 9000);
    Aircraft? pick(List<Aircraft> l, [double reach = 400]) => pickMine(l, 'QTR7', from, to, near, reach, now);
    expect(pick([far, back, other, low, mine])?.hex, '06a001');
    expect(pick([mine, next]), isNull, reason: 'two could be it');
    expect(pick([mine], 50), isNull, reason: 'too far from the last sure place');
    expect(pick([back, other, low]), isNull);
    // Where it was last seen counts, also north of the straight way.
    final z = zoneTime(from, now.subtract(const Duration(hours: 3)))!;
    String two(int n) => '$n'.padLeft(2, '0');
    int s(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;
    final t = Trip('QTR7', dayKey(z), '${two(z.hour)}:${two(z.minute)}', '', 'OTHH', 'EGLL', off: s(now) - 10000);
    const seen = LatLon(47.5, 30.0);
    final u = learn(t, Air.air, seen, now, kmh: 850);
    expect(distanceKm(placeOf(u, now)!.at, seen), lessThan(20));
    final later = placeOf(u, now.add(const Duration(minutes: 30)))!.at;
    expect(distanceKm(later, seen), inInclusiveRange(250, 550));
    expect(distanceKm(later, to.at), lessThan(distanceKm(seen, to.at) - 250));
    final v = Trip.fromJson(jsonDecode(jsonEncode(u.toJson())))!;
    expect((v.fix, v.fixAt), (u.fix, u.fixAt));
    expect(u.copy(landed: s(now)).fix, isNull, reason: 'forgotten after the landing');
    // On the map it gets the name, with "probably"; the satellites may say no.
    final trips = store.trips;
    store.trips = [u];
    watcher.guess(watcher.asFav(u), mine);
    expect(Mine.of(mine), isNotNull);
    expect(Mine.label(u, by: mine), endsWith('probably'));
    watcher.doubt(const LatLon(52, 5), now);
    expect(watcher.isPlane(u, mine), isFalse);
    // What it is called on the radio is remembered, and the list knows the names.
    expect(store.onRadio.containsKey('QTR7'), isFalse, reason: 'the satellites said no');
    final names = radioNames('QTR7', from, to);
    expect(names.length, greaterThan(2));
    expect(names, isNot(contains('QTR7')));
    expect(names.every((x) => x.startsWith('QTR')), isTrue);
    store.onRadio['QTR7'] = 'QTR77X';
    expect(radioNames('QTR7', from, to).first, 'QTR77X');
    expect(pick([mine, next])?.hex, '06a003', reason: 'called so the last time');
    final listed = plane('06a008', names.first, 46.0, 24.0);
    store.onRadio.clear();
    expect(pick([mine, next, listed])?.hex, '06a008', reason: 'listed for this way');
    // Without any sure place it finds the plane by itself, once.
    final g = LatLon(placeOf(t, now)!.at.lat + 1.2, placeOf(t, now)!.at.lon), own = plane('06a007', 'QTR22M', g.lat, g.lon, track: bearing(g, to.at));
    store.trips = [t];
    live.planes['06a007'] = own;
    watcher.findMine(now);
    expect(watcher.isPlane(t, own), isTrue, reason: '${airOf(t, now)}');
    expect(store.trips.first.fixAt, greaterThan(0));
    live.planes.remove('06a007');
    watcher.doubt(const LatLon(10, 60), now);
    store.trips = trips;
  });

  test('the way that was flown, and the moment to wake somebody', () {
    final now = DateTime.now(), a = offline.airport('OTHH')!, b = offline.airport('EGLL')!;
    final z = zoneTime(a, now.subtract(const Duration(hours: 3)))!;
    String two(int n) => '$n'.padLeft(2, '0');
    int s(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;
    final t = Trip('QTR7', dayKey(z), '${two(z.hour)}:${two(z.minute)}', '', 'OTHH', 'EGLL', off: s(now) - 10000, due: s(now) + 3 * 3600);
    final trips = store.trips;
    store.trips = [t];
    store.ways = {};
    DateTime m(int n) => now.subtract(Duration(minutes: 120 - n));
    LatLon p(double f) => unproject(greatCircle(a.at, b.at, steps: 1000)[(f * 1000).round()]);
    expect(MyWay.add(t, p(.2), m(0)), isTrue);
    expect(MyWay.add(t, p(.202), m(0)), isFalse, reason: 'once a minute');
    expect(MyWay.add(t, p(.9), m(5)), isFalse, reason: 'no plane jumps');
    expect(MyWay.add(t, p(.22), m(10)), isTrue);
    expect(MyWay.add(t, p(.24), m(20)), isTrue);
    // Then an hour over the sea, unheard.
    expect(MyWay.add(t, p(.38), m(80)), isTrue);
    expect(MyWay.add(t, p(.40), m(90)), isTrue);
    expect(MyWay.add(t.copy(who: 'Anna'), p(.5), m(119)), isFalse);
    final (sure, guess) = MyWay.lines(t, here: p(.46));
    expect((sure.length, guess.length), (2, 3), reason: 'from the airport, over the sea, and to here');
    // After the landing it leads to the goal, and it is kept with the past.
    expect(MyWay.lines(t.copy(landed: s(now))).$2.last.last.dx, closeTo(b.pos.dx, 1e-6));
    final back = jsonDecode(jsonEncode(store.ways)) as Map;
    expect((back[t.key] as List).length, 5);
    store.trips = [];
    const o = Trip('QTR9', '2026-01-02', '10:00', '', 'OTHH', 'EGLL');
    MyWay.add(o, p(.5), now);
    expect(store.ways.containsKey(t.key), isFalse, reason: 'deleted with the trip');
    store.ways = {};
    store.trips = trips;
    // Found with the screen off: only this flight, only real places in the air.
    store.trips = [t];
    store.ways = {};
    String kept(List<(String, double, int, double?)> l) => jsonEncode([for (final (k, f, n, v) in l) [k, [p(f).lat, p(f).lon, s(m(n)), v, null]]]);
    expect(MyWay.take(kept([(t.key, .30, 0, 850), (t.key, .33, 10, 860), ('other', .4, 20, 850), (t.key, .36, 20, 20)]), now), isTrue);
    expect(store.ways[t.key]!.length, 2);
    expect(store.trips.first.fixAt, s(m(10)), reason: 'the landing follows the newest place');
    expect(MyWay.take(kept([(t.key, .30, 0, 850)]), now), isFalse, reason: 'nothing twice');
    for (final bad in ['', '[]', '{}', '[[1]]', '[["x",[1]]]', '[["${t.key}",[999,0,1,900,null]]]']) {
      expect(MyWay.take(bad, now), isFalse);
    }
    store.ways = {};
    store.trips = trips;
    // Wake me: planned, moved with the landing, once only.
    final (w, no) = wakeOf(t.copy(wake: 60), now);
    expect((no, w.wakeAt), (false, s(landingOf(t)!) - 3600));
    expect(identical(wakeOf(w, now).$1, w), isTrue);
    final later = wakeOf(w.copy(due: w.due + 1200), now).$1;
    expect(later.wakeAt, w.wakeAt + 1200);
    final (done, rang) = wakeOf(later, now.add(const Duration(hours: 3)));
    expect((rang, done.wake, done.wakeAt), (true, 0, 0));
    expect(wakeOf(t.copy(wake: 60, due: s(now) + 1800), now).$1.wakeAt, greaterThan(s(now)), reason: 'at once, not never');
    expect(Trip.fromJson(jsonDecode(jsonEncode(w.toJson())))!.wakeAt, w.wakeAt);
    expect(w.copy(landed: s(now)).wake, 0);
    // The other devices learn neither the place nor the alarm.
    expect(w.copy(fix: (1, 2), fixAt: 5).toShare().keys, isNot(anyOf(contains('xp'), contains('wk'), contains('wt'))));
    // Between two places of the satellites the plane flies on.
    MyFix.set(const Here(LatLon(50, 10), kmh: 900, track: 270), [50, 10, 0, 0, 0, 60, 10]);
    expect(distanceKm(MyFix.fresh(DateTime.now())!.at, const LatLon(50, 10)), closeTo(15, 1));
    MyFix.here = null;
  });

  test('a flight plays again as it was', () {
    final a = offline.airport('OTHH')!, b = offline.airport('EGLL')!;
    const t = Trip('QTR1', '2026-12-28', '08:00', '', 'OTHH', 'EGLL', landed: 1);
    const extra = MapExtra([]);
    store.ways = {};
    expect(Replay.of(t, extra), isNull);
    store.ways = {t.key: [for (final (i, f) in const [.2, .4, .6, .8].indexed) if (between(a.at, b.at, f).at case final p) [p.lat, p.lon, 1798000000 + i * 4000]]};
    final r = Replay.of(t, extra)!;
    expect(r.places.length, 6, reason: 'with both airports');
    expect(distanceKm(r.now.at, a.at), lessThan(2));
    final km = <double>[], speeds = <double>[];
    for (r.part = 0; r.part < 1; r.part += .05) {
      km.add(r.km);
      speeds.add(r.now.kmh!);
      expect(r.flown.length, greaterThan(0));
    }
    expect(km, orderedEquals([...km]..sort()), reason: 'never backwards');
    expect(speeds.every((v) => v > 300 && v < 1200), isTrue);
    r.part = 1;
    expect(distanceKm(r.now.at, b.at), lessThan(2));
    expect(r.km, closeTo(distanceKm(a.at, b.at), 60));
    // Another line on the map, and it is over.
    replay.value = r;
    mapExtra.value = extra;
    expect(Replay.on, r);
    mapExtra.value = null;
    expect(Replay.on, isNull);
    store.ways = {};
  });

  test('a picture file made without the graphics chip', () async {
    const w = 37, h = 21;
    final px = Uint8List.fromList([for (var i = 0; i < w * h; i++) ...[i * 7 & 255, i * 3 & 255, i & 255, 255]]);
    for (final bgr in const [false, true]) {
      final c = await ui.instantiateImageCodec(pngOf((px, w, h, bgr))), img = (await c.getNextFrame()).image;
      expect((img.width, img.height), (w, h));
      final d = (await img.toByteData(format: ui.ImageByteFormat.rawRgba))!.buffer.asUint8List();
      expect(d, [for (var i = 0; i < px.length; i += 4) ...[px[i + (bgr ? 2 : 0)], px[i + 1], px[i + (bgr ? 0 : 2)], 255]]);
    }
  });

  test('Mac and Windows hear of a new version', () {
    final x = 'a1' * 32, l = '{"android":{"version":"9.0.0"},"mac":{"version":"0.30.0","sha256":"$x"},"windows":{"version":"0.31.0","sha256":"$x"}}';
    expect(Updater.inList(l, 'mac', '0.27.0'), ('0.30.0', x));
    expect(Updater.inList(l, 'windows', '0.27.0'), ('0.31.0', x));
    expect(Updater.inList(l, 'mac', '0.30.0'), isNull);
    for (final bad in ['{}', '[]', '{"mac":1}', '{"mac":{"version":"0.30.0"}}', '{"mac":{"version":"<b>9</b>","sha256":"$x"}}', '{"mac":{"version":"0.30.0","sha256":"no"}}', '{"android":{"version":"9.0.0"}}']) {
      expect(Updater.inList(bad, 'mac', '0.27.0'), isNull);
    }
  });

  test('how many fly worldwide is always known, about', () {
    final p = Planet(), at = DateTime.utc(2026, 12, 30, 17);
    expect(p.about(at), 10500, reason: 'before the first answer: what is usual');
    p.read({'planes': 7783, 'at': at.millisecondsSinceEpoch ~/ 1000 - 600, 'day': [for (var i = 0; i < 12; i++) i == 8 ? 0 : 6149]});
    expect(p.about(at), 7800);
    expect(p.about(at.add(const Duration(hours: 5))), 6100, reason: 'an old count gives way');
    expect(p.about(at.add(const Duration(hours: 24))), 7800, reason: 'no hole in the day');
  });

  test('the flight knows whether it flies', () {
    const t = Trip('MEA202', '2026-12-28', '13:45', '20:35', 'EGLL', 'OLBA');
    final a = offline.airport('EGLL')!.at, b = offline.airport('OLBA')!.at;
    DateTime at(int h, [int m = 0]) => DateTime.utc(2026, 12, 28, h, m);
    int s(DateTime d) => d.millisecondsSinceEpoch ~/ 1000;
    // At the gate, long after the planned time: never over the sea.
    expect(placeOf(t, at(15))!.ground, isTrue);
    expect(distanceKm(placeOf(t, at(15))!.at, a), lessThan(1));
    // "Not yet" at 14:30 moves everything.
    final w = t.copy(wait: s(at(14, 30)));
    expect((airOf(w, at(14, 40)), airOf(w, at(14, 55))), (Air.ground, Air.ask));
    expect(shiftOf(w), const Duration(minutes: 40));
    expect(landingOf(w)!.difference(landingOf(t)!), const Duration(minutes: 40));
    // One take-off time, on the clock of the airport it left from.
    const g = Trip('QTR1', '2026-12-28', '08:00', '', 'OTHH', 'EGLL');
    final flown = g.copy(off: s(at(5, 30)));
    expect(offText(flown), '08:30');
    expect(phoneTime(departure(g)!).millisecondsSinceEpoch, departure(g)!.millisecondsSinceEpoch);
    expect(phoneTime(departure(g)!).isUtc, isFalse);
    final steps = momentsOf([flown], at(6)), took = steps.firstWhere((x) => x.title.contains('took off'));
    expect((took.at.toUtc(), took.note), (at(5, 30), 'Planned 08:00'));
    final waits = momentsOf([g], at(5, 20)).firstWhere((x) => x.title.contains('leaves'));
    expect((waits.at.isAfter(at(5, 20)), waits.note), (true, 'Planned 08:00, not taken off yet'));
    // What the satellites say.
    expect(readPlace(t, a, kmh: 12), Air.ground);
    expect(readPlace(t, b, kmh: 0), Air.landed);
    const alps = LatLon(47.0, 12.0), sea = LatLon(34.0, 30.0);
    expect(readPlace(t, alps, kmh: 850, altM: 11000), Air.air);
    expect(readPlace(t, sea, kmh: 3), Air.ask, reason: 'standing still in the sea');
    expect(readPlace(t, const LatLon(60, -30), kmh: 850), Air.ask, reason: 'off the way');
    // From where the plane is, back to the take-off and on to the landing.
    final f = learn(w, Air.air, alps, at(16, 30), kmh: 850);
    expect(offOf(f)!.toUtc().isAfter(at(14, 50)) && offOf(f)!.toUtc().isBefore(at(15, 20)), isTrue, reason: '${offOf(f)}');
    expect(landingOf(f)!.toUtc().isAfter(at(18, 30)) && landingOf(f)!.toUtc().isBefore(at(20)), isTrue, reason: '${landingOf(f)}');
    expect(airOf(f, at(17)), Air.air);
    expect(distanceKm(placeOf(f, at(16, 30))!.at, alps), lessThan(400));
    expect(identical(learn(f, Air.air, alps, at(16, 31), kmh: 850), f), isTrue, reason: 'not written again and again');
    final l = learn(f, Air.landed, b, at(19, 10));
    expect((airOf(l, at(19, 20)), phaseOf(l, at(19, 20))), (Air.landed, Phase.arrived));
    // Back at the gate: the flight had not left after all.
    expect(learn(f, Air.ground, a, at(14, 58)).off, 0);
    // At home the evening before, the position says nothing about the flight.
    expect(identical(learn(t, Air.ground, a, at(9)), t), isTrue);
    expect(Trip.fromJson(jsonDecode(jsonEncode(f.toJson())))!.due, f.due);
    // A flight that nobody asked about is over in the end.
    expect(phaseOf(w, DateTime.utc(2026, 12, 29, 6)), Phase.over);
  });

  test('the kinds of holy places can be mixed', () {
    final one = pilgrim.shown({'pilgrim'}, {'monastery'}), two = pilgrim.shown({'pilgrim'}, {'monastery', 'bible'});
    expect({for (final h in one) h.kind}, {'monastery'});
    expect({for (final h in two) h.kind}, {'monastery', 'bible'});
    expect(two.length, greaterThan(one.length));
    expect(pilgrim.shown({}, {'monastery'}), isEmpty);
    expect(pilgrim.shown({'pilgrim', 'catholic'}, {'council'}).where((h) => h.latin).length, pilgrim.catholic.length);
    expect(pilgrim.shown({'pilgrim'}), pilgrim.places);
  });

  test('a helicopter has rotors and no wings, a small plane its own wing', () {
    expect(cockpitOf('EC35', heli: true).board, Board.heli);
    expect(cockpitOf('C172').board, isNot(Board.heli));
    expect(rotorOf('EC35').$2, 4);
    expect(rotorOf('R44').$2, 2);
    expect(wheeled.contains('S92'), isTrue);
    expect(wheeled.contains('R44'), isFalse);
  });

  test('a saved train journey and a door survive a restart', () {
    const r = Rail('TGV 9713', '2026-12-31', '04:20', '', 'Paris', 'Rome', 48.844, 2.374, 41.9, 12.5, way: 'paris|Paris|rome|Rome');
    expect(Rail.fromJson(jsonDecode(jsonEncode(r.toJson())))!.way, r.way);
    expect(const Rail('A', '', '', '', 'x', 'y', 0, 0, 1, 1).toJson().containsKey('j'), isFalse);
  });

  test('the Catholic places are a guest list with its own switch', () {
    expect(pilgrim.catholic.length, greaterThan(35));
    // Places that the Orthodox Church cannot accept are not in the app at all.
    for (final n in const ['Lourdes', 'Fatima', 'Paris, Rue du Bac', 'Medjugorje', 'La Salette', 'Akita']) {
      expect(pilgrim.all.any((h) => h.name == n), isFalse, reason: n);
    }
    // Those from before the parting are among the Orthodox ones.
    for (final n in const ['Zaragoza, Our Lady of the Pillar', 'Mont-Saint-Michel', 'Chartres, Cathedral', 'Rome, Saint Mary Major']) {
      expect(pilgrim.places.any((h) => h.name == n && !h.latin && h.kind == 'church'), isTrue, reason: n);
    }
    expect(Store().layers.contains('catholic'), isFalse);
    expect(pilgrim.shown({'pilgrim'}), pilgrim.places);
    expect(pilgrim.shown({'catholic'}), pilgrim.catholic);
    expect(pilgrim.shown({}), isEmpty);
    final both = pilgrim.shown({'pilgrim', 'catholic'});
    expect(both.where((h) => h.title.contains('ompostela')).single.latin, isTrue);
    expect(both.length, lessThan(pilgrim.all.length));
    expect(pilgrim.places.any((h) => h.latin), isFalse);
    expect({for (var d = 0; d < 366; d++) pilgrim.ofDay(DateTime(2026, 1, 1 + d)).latin}, {false});
    for (final l in languages.keys) {
      useLanguage(l);
      for (final h in pilgrim.catholic) {
        expect(h.title.isNotEmpty && h.words.length > 15, isTrue, reason: '$l ${h.name}');
        if (l != 'en') expect(h.words, isNot(h.text), reason: '$l ${h.name}');
        expect(world.countryNamed(h.country), isNotEmpty);
      }
      expect(pilgrim.walks.single.title.isNotEmpty && HolyWay.stop('Pamplona').isNotEmpty, isTrue);
    }
    useLanguage('en');
  });
  test('the holy places in every language', () {
    for (final l in languages.keys) {
      useLanguage(l);
      for (final h in pilgrim.places) {
        expect(h.title.isNotEmpty && h.words.length > 15, isTrue, reason: '$l ${h.name}');
        if (l != 'en') expect(h.words, isNot(h.text), reason: '$l ${h.name}');
      }
    }
    useLanguage('de');
    expect(passageText('Acts 27:39-28:10'), 'Apostelgeschichte 27,39-28,10');
    expect(passageText('Exodus 12-19, Joshua 3-4'), '2. Mose 12-19; Josua 3-4');
    expect(HolyWay.stop('Malta'), 'Malta');
    useLanguage('en');
    expect(passageText('Acts 27:39-28:10'), 'Acts 27:39-28:10');
  });

  test('a shared trip can be read again, without private things', () {
    const t = Trip('MEA210', '2026-12-28', '12:05', '17:30', 'LFPG', 'OLBA', who: 'Anna', seat: '14A', ref: 'K7XQ2M', gate: 'M28');
    final plainCode = readTripCode('Hello!\n${tripMessage([t])}\nbye').single;
    expect([plainCode.callsign, plainCode.day, plainCode.dep, plainCode.arr, plainCode.from, plainCode.to], ['MEA210', '2026-12-28', '12:05', '17:30', 'LFPG', 'OLBA']);
    expect([plainCode.who, plainCode.seat, plainCode.ref, plainCode.gate], ['', '', '', '']);
    expect(tripMessage([t]), isNot(contains('Anna')));
    expect(tripMessage([t]), isNot(contains('K7XQ2M')));
    final full = readTripCode(tripMessage([t], details: true)).single;
    expect([full.seat, full.ref, full.who], ['14A', 'K7XQ2M', '']);
    expect(readTripCode('SAFETRAVELS1.not-a-real-code'), isEmpty);
  });

  test('passports are checked in time', () {
    final now = DateTime(2026, 12, 23);
    expect(passportState('2026-12-01', now), PassportState.expired);
    expect(passportState('2027-06-22', now), PassportState.short);
    expect(passportState('2027-06-23', now), PassportState.renew);
    expect(passportState('2027-12-23', now), PassportState.good);
    expect(passportState('', now), PassportState.unknown);
    expect(addMonths(DateTime(2027, 8, 31), 6), DateTime(2028, 2, 29));
    expect(lastsFor('2028-01-10', '2027-08-01'), isFalse);
  });

  test('a flight is stamped as soon as it has landed', () {
    final z = DateTime.now().toUtc();
    String day(DateTime d) => d.toIso8601String().substring(0, 10);
    String at(DateTime d) => d.toIso8601String().substring(11, 16);
    final out = z.subtract(const Duration(hours: 7)), on = z.add(const Duration(hours: 5));
    final before = store.trips, past = store.past;
    store.trips = [
      Trip('BAW304', day(out), at(out), '', 'EGLL', 'LFPG'),
      Trip('BAW304', day(out), at(out), '', 'EGLL', 'LFPG', who: 'Anna'),
      Trip('MEA210', day(on), at(on), '', 'LFPG', 'OLBA'),
    ];
    store.past = [];
    expect([for (final t in flown(DateTime.now(), who: '')) t.callsign], ['BAW304']);
    expect(stampsOf(flown(DateTime.now(), who: 'Anna')).single.airport, 'CDG');
    expect(together(store.trips).first.$2.length, 2);
    expect(journeyOf(store.trips.last).length, 2);
    store.trips = before;
    store.past = past;
  });

  test('seats', () {
    final mea = planFor('A21N', 'MEA202')!, usual = planFor('A21N', 'DLH1')!;
    expect(mea.own, isTrue);
    expect(usual.own, isFalse);
    expect(planFor('B38M', 'ACA1')!.airline, 'ACA');
    expect(planFor('B38M', 'ROU1')!.own, isFalse);
    expect(planFor('B350'), isNull);
    expect(mea.find('14A')!.$1.kind('A'), SeatKind.window);
    expect(mea.find('14C')!.$1.kind('C'), SeatKind.aisle);
    expect(mea.find('14E')!.$1.kind('E'), SeatKind.middle);
    expect(mea.find('3E')!.$1.kind('E'), SeatKind.window);
    expect(mea.find('3C'), isNull);
    expect(mea.find('40A'), isNull);
    // Every class adds up to what the airline says it has.
    Map<String, int> n(String line, String type) {
      final out = <String, int>{};
      for (final s in planFor(type, line)!.sections) {
        out[s.cls] = (out[s.cls] ?? 0) + s.seats;
      }
      return out;
    }
    expect(n('MEA', 'A320'), {'J': 24, 'Y': 102});
    expect(n('MEA', 'A21N'), {'J': 28, 'Y': 132});
    expect(n('MEA', 'A332'), {'J': 44, 'Y': 200});
    expect(n('ACA', 'BCS3'), {'J': 12, 'Y': 125});
    expect(n('ACA', 'A320'), {'J': 12, 'Y': 156});
    expect(n('ACA', 'A321'), {'J': 16, 'Y': 180});
    expect(n('ACA', 'A21N'), {'J': 14, 'Y': 168});
    expect(n('ACA', 'B38M'), {'J': 16, 'Y': 153});
    expect(n('ACA', 'A333'), {'J': 32, 'P': 24, 'Y': 241});
    expect(n('ACA', 'B789'), {'J': 30, 'P': 21, 'Y': 247});
    expect(n('ACA', 'B77W'), {'J': 40, 'P': 24, 'Y': 336});
    for (final p in seatPlans) {
      final l = CabinLayout(p, 350);
      for (final s in p.sections) {
        expect(s.seats, lessThanOrEqualTo(s.drawn), reason: p.id);
        for (final x in s.exits) {
          expect(x >= s.from && x <= s.to, isTrue, reason: '${p.id} $x');
        }
      }
      // No seat stands on another one, and each can be touched.
      final r = l.seats.values.toList();
      for (var i = 1; i < r.length; i++) {
        expect(r[i].overlaps(r[i - 1]), isFalse, reason: p.id);
      }
      for (final e in l.seats.entries) {
        expect(l.seatAt(e.value.center), e.key);
        expect(e.value.left > l.left && e.value.right < l.left + l.inner, isTrue, reason: '${p.id} ${e.key}');
      }
      expect(p.parts.any((x) => x.door) && p.parts.any((x) => x.toilets > 0), isTrue, reason: p.id);
    }
  });

  test('every measurement has its own unit', () {
    store.units = {'speed': 'km/h', 'height': 'ft', 'distance': 'mi', 'temperature': '°C'};
    expect(speedText(450), '833 km/h');
    expect(altText(37000), '37,000 ft');
    expect(distText(1609.344), '1,000 mi');
    store.units = {...Store.metricUnits};
  });

  test('the languages know the same words and keep what is filled in', () async {
    await loadLanguages();
    final marks = RegExp(r'\{\d\}');
    final all = {for (final l in languages.keys) if (l != 'en') l: jsonDecode(File('assets/lang/$l.json').readAsStringSync()) as Map};
    for (final e in all.entries) {
      expect(e.value.keys.toSet().difference(all['es']!.keys.toSet()), isEmpty, reason: e.key);
      expect(all['es']!.keys.toSet().difference(e.value.keys.toSet()), isEmpty, reason: e.key);
      for (final w in e.value.entries) {
        expect({for (final m in marks.allMatches('${w.value}')) m[0]}, {for (final m in marks.allMatches('${w.key}')) m[0]}, reason: '${e.key}: ${w.key}');
      }
    }
  });

  test('chess knows every move', () {
    int count(Chess c, int depth) {
      if (depth == 0) return 1;
      var n = 0;
      for (final (f, t) in c.legal()) {
        for (final p in c.arrives(f, t) ? ['q', 'r', 'b', 'n'] : ['']) {
          final d = Chess.replay(c.moves);
          expect(d.play('${Chess.name(f)}${Chess.name(t)}$p'), true);
          n += count(d, depth - 1);
        }
      }
      return n;
    }

    // Numbers that every correct chess program agrees on.
    expect(count(Chess(), 1), 20);
    expect(count(Chess(), 2), 400);
    expect(count(Chess(), 3), 8902);
    final mate = Chess.replay('f2f3 e7e5 g2g4 d8h4'.split(' '));
    expect(mate.end, 'mate');
    final castle = Chess.replay('e2e4 e7e5 g1f3 b8c6 f1c4 f8c5 e1g1'.split(' '));
    expect((castle.b[62], castle.b[61], castle.moves.length), (6, 4, 7));
    final passing = Chess.replay('e2e4 a7a6 e4e5 d7d5 e5d6'.split(' '));
    expect((passing.b[Chess.square('d5')], passing.taken.length), (0, 1));
    final queen = Chess.replay('a2a4 b7b5 a4b5 a7a6 b5a6 g8f6 a6a7 f6g8 a7b8n'.split(' '));
    expect(queen.b[1], 2);
    expect(Chess.replay('g1f3 g8f6 f3g1 f6g8 g1f3 g8f6 f3g1 f6g8'.split(' ')).end, 'repeat');
    // The fastest known stalemate.
    expect(Chess.replay('e2e3 a7a5 d1h5 a8a6 h5a5 h7h5 h2h4 a6h6 a5c7 f7f6 c7d7 e8f7 d7b7 d8d3 b7b8 d3h7 b8c8 f7g6 c8e6'.split(' ')).end, 'stale');
    expect(Chess().play('e2e5'), false);
    expect(Chess().play('nonsense'), false);
  });

  test('the route service sees the area only', () {
    final u = Roads.question(const LatLon(33.98127, 35.61749), const LatLon(33.82093, 35.48839), 'car');
    expect('$u', 'https://routing.openstreetmap.de/routed-car/route/v1/driving/35.62,33.98;35.49,33.82?overview=false');
    expect(Roads.read('{"code":"Ok","routes":[{"duration":1481.5,"distance":31000}]}'), (25, 31.0));
    expect(Roads.read('{"code":"NoRoute"}'), null);
    expect(Store().roads, false);
  });

  test('towns are found without internet', () async {
    expect((await Roads.towns('joun')).first.country, 'LB');
    expect((await Roads.towns('beir')).first.name, 'Beirut');
    expect((await Roads.towns('بيروت')).first.name, 'Beirut');
    expect((await Roads.towns('Zurich')).first.country, 'CH');
    expect(await Roads.towns('x'), isEmpty);
  });

  test('control tower: every airfield can be won, and nothing leaves its place', () async {
    for (final (i, f0) in airfields.indexed) {
      expect(offline.airport(f0.airport), isNotNull, reason: f0.airport);
      for (final f in [f0, f0.wide]) {
        final sky = f == f0 ? const Rect.fromLTWH(-20, -40, 460, 860) : const Rect.fromLTWH(-40, -20, 860, 460);
        for (final s in f.strips) {
          expect(sky.deflate(20).contains(s.a) && sky.deflate(20).contains(s.b), true, reason: '${f.airport} strip');
        }
        for (var c = 0; c < 4; c++) {
          expect(f.mix[c] == 0 || f.strips.any((s) => s.takes(Craft.values[c])), true, reason: '${f.airport} ${Craft.values[c]}');
        }
        var won = 0, best = 0;
        for (var seed = 0; seed < 12; seed++) {
          final t = Tower(f, sky, seed);
          for (var k = 0; k < 30 * 600 && t.state == Shift.going; k++) {
            if (k % 20 == 0) t.helper();
            t.step(1 / 30);
          }
          if (t.state == Shift.won) won++;
          best = math.max(best, t.landed);
        }
        // ignore: avoid_print
        print('tower ${f.airport} ${f == f0 ? 'tall' : 'wide'}: won $won of 12, best $best of ${f.goal}');
        if (i < 3) expect(won, greaterThan(0), reason: f.airport);
      }
    }
    // Left alone, planes stay above the field, and two of them end the round without harm.
    final t = Tower(airfields.first, const Rect.fromLTWH(0, 0, 420, 780), 3);
    for (var k = 0; k < 30 * 900 && t.state == Shift.going; k++) {
      t.step(1 / 30);
      for (final m in t.movers) {
        expect(const Rect.fromLTWH(-60, -60, 540, 900).contains(m.pos), true);
      }
    }
    expect(t.state, Shift.close);
    expect(t.stars, 0);
    expect(t.onRunway, false);
    for (final c in Craft.values) {
      for (final x in c.shapes) {
        expect(offline.shapes[x], isNotNull, reason: x);
      }
    }
  });

  test('control tower: runways open, can be blocked, and planes can go around', () {
    const sky = Rect.fromLTWH(0, 0, 420, 780);
    final f = airfields.first, t = Tower(f, sky, 1);
    expect(t.isOpen(f.strips[0]), true);
    expect(t.isOpen(f.strips[1]), false);
    Mover plane(Strip s, bool b, double back) {
      final (a, e) = Tower.ends(s, b);
      final u = (e - a) / s.length;
      return Mover(Craft.jet, 0, 0, a - u * back, u.direction)..inside = true..way = [a]..to = s..fromB = b;
    }

    // Two planes that land on one runway from both ends.
    t.movers.addAll([plane(f.strips[0], false, 30), plane(f.strips[0], true, 32)]);
    for (var k = 0; k < 30 * 30 && t.state == Shift.going; k++) {
      t.step(1 / 30);
    }
    expect(t.state, Shift.close);
    expect(t.onRunway, true);
    expect(t.alarms, greaterThan(0));
    // The same, but one is sent around in time.
    final x = Tower(f, sky, 1), one = plane(f.strips[0], false, 20), two = plane(f.strips[0], true, 60);
    x.movers.addAll([one, two]);
    for (var k = 0; k < 30 * 8 && x.state == Shift.going; k++) {
      x.step(1 / 30);
      if (two.state == Flying.landing) x.begin(two);
    }
    expect(two.state, Flying.air);
    expect(x.landed, 1);
    // A plane that waits takes off when it is asked to, and not before.
    final g = airfields[1], y = Tower(g, sky, 2), m = Mover(Craft.jet, 0, 0, Offset.zero, 0);
    m..state = Flying.ready..height = 0..to = g.strips.first..pos = y.holdAt(g.strips.first, false);
    y.movers.add(m);
    y.step(1);
    expect(m.state, Flying.ready);
    // Asked while another plane lands there, it waits, and goes afterwards.
    final other = Mover(Craft.jet, 0, 0, g.strips.first.a, 0);
    other..state = Flying.landing..height = 0..along = 60..to = g.strips.first;
    y.movers.add(other);
    y.depart(m);
    expect(m.state, Flying.ready);
    expect(m.cleared, true);
    y.depart(m);
    for (var k = 0; k < 30 * 20 && m.state != Flying.gone; k++) {
      y.step(1 / 30);
    }
    expect(y.departed, 1);
  });

  test('places in airports: a name, a sign and a colour for each, and gates in order', () {
    expect(groundColours.keys.toSet(), groundKinds.keys.toSet());
    expect(groundColours.values.toSet().length, greaterThan(9));
    final l = ['B10', 'A2', 'B9', 'A10']..sort(gateOrder);
    expect(l, ['A2', 'A10', 'B9', 'B10']);
    var n = <String, int>{};
    for (final c in ['LFPG', 'EGLL', 'CYUL', 'OLBA']) {
      final m = AirMap(jsonDecode(utf8.decode(gzip.decode(File('assets/air/$c.gz').readAsBytesSync()))) as List);
      for (final p in m.places) {
        n[p.kind] = (n[p.kind] ?? 0) + 1;
      }
    }
    // ignore: avoid_print
    print('places $n');
    expect(n['wc'], greaterThan(20));
  });

  test('every way of Saint Paul can be sailed', () async {
    final sea = await Sea.load();
    expect(sea.legs.length, 19);
    for (final l in sea.legs) {
      expect(Sea.cities.containsKey(l.to), true, reason: l.to);
    }
    for (final l in sea.legs) {
      final v = Voyage(sea, l);
      expect(sea.isLand(l.a) || sea.isLand(l.b), false, reason: l.to);
      expect([for (final f in l.food) sea.isLand(f)], [false, false, false], reason: l.to);
      var i = 0;
      while (v.state == Sail.going && v.time < 240) {
        // A player who simply follows the sea, a little ahead of the ship.
        for (var k = i; k < math.min(i + 6, l.way.length); k++) {
          if ((l.way[k] - v.at).distance < math.max(7, l.length / 40)) i = k + 1;
        }
        final goal = i < l.way.length ? l.way[i] : l.b;
        v.want = (goal - v.at).direction;
        if (l.storm && v.time > 5) v.throwCargo();
        v.step(1 / 60);
      }
      printOnFailure('${l.from} ${l.to}: ${v.time.round()} s, hull ${v.hull}');
      expect(v.state, Sail.arrived, reason: '${l.from} to ${l.to}, ${v.time.round()} s, ${v.left.round()} left, hull ${v.hull}');
      expect(v.time, inInclusiveRange(12, 130), reason: '${l.from} to ${l.to}');
    }
  });

  test('a ship against the rocks', () async {
    final sea = await Sea.load(), v = Voyage(sea, sea.legs[0]);
    while (v.state == Sail.going && v.time < 90) {
      v.want = v.time.floor() % 6 < 4 ? 0 : 3.1;
      v.step(1 / 60);
      expect(sea.isLand(v.at), false);
    }
    expect(v.hull, lessThan(3));
  });

  test('official flight data', () {
    const body = '[{"departure":{"airport":{"icao":"OLBA"},"scheduledTime":{"utc":"2026-12-28 07:00Z"}}},'
        '{"departure":{"airport":{"icao":"EGLL","iata":"LHR"},"scheduledTime":{"utc":"2026-12-28 13:45Z","local":"2026-12-28 13:45+00:00"},'
        '"revisedTime":{"utc":"2026-12-28 14:20Z"},"terminal":"3","gate":"B32","quality":["Basic","Live"]},'
        '"arrival":{"airport":{"icao":"OLBA"},"scheduledTime":{"utc":"2026-12-28 18:35Z"},"baggageBelt":"<b>4</b>","terminal":"1"},'
        '"number":"ME 202","status":"Delayed"}]';
    final o = Official.read(body, 'EGLL', DateTime(2026))!;
    expect((o.late, o.gate, o.terminal, o.terminalIn), (const Duration(minutes: 35), 'B32', '3', '1'));
    expect(o.belt, '', reason: 'nothing but plain words is taken');
    expect(o.lands, DateTime.utc(2026, 12, 28, 18, 35));
    expect(Official.read(body, 'LFPG', DateTime(2026)), null);
    expect(Official.read('', 'EGLL', DateTime(2026)), null);
    expect('${Officials.question('MEA202', 'ME 202', '2026-12-28', 'market')}',
        'https://prod.api.market/api/v1/aedbx/aerodatabox/flights/number/ME202/2026-12-28?dateLocalRole=Departure&withAircraftImage=false&withLocation=false');
    expect(Officials.question('ABC12', 'ABC12', '2026-12-28', 'rapid').path, '/flights/callsign/ABC12/2026-12-28');
    expect(Store().dataKey, '');
  });

  test('the real app: one certificate everywhere, and a notice in every file', () {
    for (final f in ['TRADEMARK.md', 'SECURITY.md', '.github/workflows/build.yml']) {
      expect(File(f).readAsStringSync(), contains(realSigner), reason: f);
    }
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      expect(f.readAsStringSync(), startsWith('// SPDX-FileCopyrightText: 2026 The KJT team'), reason: f.path);
    }
    // Tools of others are fixed to one exact state, so that nobody can slip something in.
    for (final f in Directory('.github/workflows').listSync().whereType<File>()) {
      for (final m in RegExp(r'uses: (\S+)').allMatches(f.readAsStringSync())) {
        expect(m[1], matches(r'@[0-9a-f]{40}$'), reason: f.path);
      }
    }
  });

  test('photographs of cities', () {
    expect(Cities.all.length, greaterThan(200));
    for (final MapEntry(key: k, value: v) in Cities.all.entries) {
      expect(offline.airport(k)?.iata, k, reason: k);
      expect(File('assets/city/${v.$1}.webp').existsSync(), true, reason: k);
      expect(v.$2.isNotEmpty && v.$3.isNotEmpty && v.$4.startsWith('File:'), true, reason: k);
    }
    expect(Cities.photo(offline.airport('EGKK')), 'assets/city/LHR.webp');
    // Masks fail on some phones, so the app must not use them.
    for (final f in Directory('lib').listSync(recursive: true).whereType<File>()) {
      expect(f.readAsStringSync().contains('ShaderMask('), false, reason: f.path);
    }
  });

  test('every Scripture on the Prayers page is there in every language', () {
    final j = jsonDecode(File('assets/prayers.json').readAsStringSync()) as Map;
    final src = File('lib/screens/family.dart').readAsStringSync();
    final refs = RegExp(r"^      \('([A-Z][a-z]+ [0-9][^']*)', \[", multiLine: true).allMatches(src).map((m) => m[1]!).toList();
    expect(refs.length, 13);
    expect(File('assets/prayers.json').readAsStringSync().contains(RegExp('[\\u0080-\\u009f]')), isFalse);
    for (final l in j.entries) {
      for (final r in refs) {
        expect((l.value as Map)[r], isA<List>(), reason: '${l.key} $r');
      }
    }
  });

  test('every sound is there, and the mixer plays it to its end', () {
    for (final n in Sound.names) {
      final wav = File('assets/sound/$n.wav').readAsBytesSync();
      final b = Blend()..load(n, wav);
      b.play(n, 1, 1);
      expect(b.busy, isTrue, reason: n);
      final out = Int16List(Blend.block);
      var loud = 0, blocks = 0;
      while (b.busy && blocks < 900) {
        b.fill(out);
        blocks++;
        for (final v in out) {
          if (v.abs() > loud) loud = v.abs();
        }
      }
      expect(loud, greaterThan(3000), reason: n);
      expect(loud, lessThan(32767), reason: n);
      expect(blocks, lessThan(900), reason: n);
    }
  });

  test('a loop has no seam, and ends when it is asked to', () {
    final b = Blend()..load('sea', File('assets/sound/sea.wav').readAsBytesSync());
    b.loop('sea', 1);
    final out = Int16List(Blend.block);
    var before = 0, jump = 0;
    for (var k = 0; k < 1300; k++) {
      b.fill(out);
      for (final v in out) {
        if ((v - before).abs() > jump) jump = (v - before).abs();
        before = v;
      }
    }
    expect(b.busy, isTrue);
    expect(jump, lessThan(4000));
    b.loop('sea', 0);
    b.fill(out);
    expect(b.busy, isFalse);
  });

  test('the year is asked for only when the ticket hides it', () async {
    Future<Vague> ask(String s) async {
      final Vague v = {};
      expect((await readTicket(utf8.encode(s), now: buying, vague: v)).$1, isNotEmpty, reason: s);
      return v;
    }

    String t(String day) => 'Flight ME 202 $day London LHR to Beirut BEY Departure 13:45 Arrival 20:35';
    expect(await ask(t('28 Dec 2026')), isEmpty);
    expect(await ask(t('28 Dec 2019')), isEmpty);
    expect(await ask('Booked on Oct 3, 2022 ${t('28 Dec')}'), isEmpty);
    // A Monday, two days from now or some years ago: the coming one is meant.
    expect(await ask(t('Mon, 28 Dec')), isEmpty);
    // A Thursday: 2023, 2017 or before, and nobody can know which.
    final thu = (await ask(t('Thu, 28 Dec'))).values.single;
    expect(thu.take(2), [2023, 2017]);
    final any = (await ask(t('28 Dec'))).values.single;
    expect(any.length, 8);
    expect(any, containsAll([2026, 2025, 2024]));
    // A boarding pass that was made for these days is clear; an old one is not.
    final Vague v = {};
    readPass('M1DOE/JOHN            EK7XQ2M LHRBEYME 0202 362Y014A0012 100', buying, vague: v);
    expect(v, isEmpty);
    readPass('M1DOE/JOHN            EK7XQ2M LHRBEYME 0202 200Y014A0012 100', buying, vague: v);
    expect(v.values.single, contains(2025));
  });

  test('names on the street map, in letters that can be read', () {
    const hamra = {'name': 'شارع الحمرا', 'name:nonlatin': 'شارع الحمرا', 'name:en': 'Hamra Street', 'name:fr': 'Rue Hamra', 'name_int': 'Hamra Street'};
    expect([for (final l in ['en', 'fr', 'de', 'ar', 'local']) nameIn(hamra, l)], ['Hamra Street', 'Rue Hamra', 'Hamra Street', 'شارع الحمرا', 'شارع الحمرا']);
    const greek = {'name': 'Οδός Αγίου Παύλου'};
    expect(nameIn(greek, 'en'), 'Odos Agiou Pavlou');
    expect(nameIn(greek, 'el'), 'Οδός Αγίου Παύλου');
    expect(toLatin('ΘΕΑΤΡΟ Чехова'), 'THEATRO Chekhova');
    expect(nameIn(const {'name': 'Rue Sainte-Catherine'}, 'en'), 'Rue Sainte-Catherine');
    for (final f in ['beirut-14-9807-6550', 'athens-13-4636-3160']) {
      final p = readTown(File('test/streets/$f.pbf').readAsBytesSync());
      expect(p.lines['motorway'] ?? p.lines['primary'], isNotEmpty);
      final n = [for (final l in p.labels) nameIn(l.names, 'en')];
      expect(n.length, greaterThan(20), reason: f);
      expect(n.where(inLatin).length / n.length, greaterThan(.9), reason: '$f ${n.where((s) => !inLatin(s)).take(9)}');
    }
    expect(() => readTown(Uint8List.fromList([0x1a, 0xff, 0x01, 3])), throwsFormatException);
  });

  test('the street map never comes closer than promised', () {
    expect(Streets.closest, 14);
    final e = Streets.edition('{"tiles":["https://tiles.openfreemap.org/planet/20261223_001001_pt/{z}/{x}/{y}.pbf"]}')!;
    expect('${Streets.address(e, 14, 4842, 5861)}', 'https://tiles.openfreemap.org/planet/20261223_001001_pt/14/4842/5861.pbf');
    // Nobody can send the app to another place.
    expect(Streets.edition('{"tiles":["https://example.org/planet/20261223_001001_pt/{z}/{x}/{y}.pbf"]}'), isNull);
    expect(Streets.edition('{}'), isNull);
    final b = Roads.blur(const LatLon(45.53254, -73.61127));
    expect([b.lat, b.lon], [45.53, -73.61]);
    expect(Roads.question(b, const LatLon(45.47, -73.74), 'car').path, Roads.question(const LatLon(45.53254, -73.61127), const LatLon(45.47, -73.74), 'car').path);
    expect(Store().streets, isFalse);
  });

  test('every plane with a wing has a cockpit, and the hours of light are right', () {
    expect(cockpits.keys.toSet(), wingsByType.keys.toSet());
    double sun(LatLon p, int h, int m) => lightOver(p, sunAt(DateTime.utc(2026, 12, 24, h, m))).height;
    // Sunset in Beirut 14:36, in London 15:55, in New York 21:33; sunrise in Sydney 18:43 (all UTC).
    for (final (p, h, m) in const [(LatLon(33.89, 35.50), 14, 36), (LatLon(51.51, -.13), 15, 55), (LatLon(40.71, -74.01), 21, 33), (LatLon(-33.87, 151.21), 18, 43)]) {
      expect(sun(p, h, m), closeTo(-.83, .6), reason: '$p');
    }
    expect(lightAt(20), (day: 1.0, air: 1.0, dusk: 0.0, stars: 0.0));
    expect(lightAt(-20), (day: 0.0, air: 0.0, dusk: 0.0, stars: 1.0));
    expect(lightAt(-.8).dusk, greaterThan(.9));
    expect(lightAt(-.8).stars, 0);
  });

  test('the trains find the way, also to the airport', () async {
    final l = await Metros.list();
    expect(l.length, greaterThan(80));
    for (final e in l) {
      final c = await Metros.city(e);
      expect(c.lines.length, c.timed ? greaterThan(e.lines) : e.lines, reason: e.name);
      for (final x in c.lines) {
        expect(x.badge, isNotEmpty, reason: e.name);
        for (final p in x.paths) {
          expect(p.length > 1 && p.every((i) => i >= 0 && i < c.stops.length), isTrue, reason: '${e.name} ${x.badge}');
        }
      }
    }
    Future<MetroCity> city(String n) async => Metros.city(l.firstWhere((e) => e.name == n));
    int stop(MetroCity c, String n) => [for (var i = 0; i < c.stops.length; i++) if (plainStop(c.stops[i].name) == plainStop(n) || plainStop(c.stops[i].english) == plainStop(n)) if (c.linesAt[i].any((k) => !c.lines[k].quiet)) i]
        .reduce((a, b) => c.linesAt[a].length >= c.linesAt[b].length ? a : b);
    final m = await city('Montreal');
    final w = m.ways([stop(m, 'Côte-Vertu')], [stop(m, 'Honoré-Beaugrand')]).first;
    expect(w.changes, 1);
    expect({m.stops[w.legs.first.stops.last].name}.intersection({'Berri-UQAM', 'Lionel-Groulx'}), isNotEmpty);
    expect(m.stops[w.legs.last.towards].name, 'Honoré-Beaugrand');
    expect(w.minutes, inInclusiveRange(25, 60));
    // From the middle of the city to the airport, without help.
    for (final (n, from, port) in const [('Montreal', 'Berri-UQAM', 'YUL'), ('Hamburg', 'Hauptbahnhof', 'HAM'), ('Doha', 'Msheireb', 'DOH'), ('London', "King's Cross St Pancras", 'LHR'), ('Athens', 'Syntagma', 'ATH'), ('Vancouver', 'Waterfront', 'YVR'), ('Paris', 'Châtelet - Les Halles', 'CDG'), ('Seoul', 'Seoul Station', 'ICN')]) {
      final c = await city(n), to = c.atAirport(offline.airport(port)!.at).stops;
      expect(to, isNotEmpty, reason: '$n: no train at $port');
      final from0 = [for (var i = 0; i < c.stops.length; i++) if (c.stops[i].fits(plainStop(from).substring(0, 6))) i];
      final ways = c.ways(from0, to);
      expect(ways, isNotEmpty, reason: n);
      expect(ways.first.minutes, inInclusiveRange(15, 100), reason: n);
    }
  });

  test('a train and a flight of one journey stand together', () {
    final was = (store.rails, store.trips);
    addTearDown(() {
      store.rails = was.$1;
      store.trips = was.$2;
    });
    const lyon = Rail('TGV 1', '2027-03-04', '08:00', '09:50', 'Paris Gare de Lyon', 'Lyon Part-Dieu', 48.844, 2.374, 45.760, 4.859);
    const other = Rail('ICE 5', '2027-03-04', '08:00', '09:00', 'Berlin', 'Hamburg', 52.525, 13.369, 53.553, 10.007);
    const flight = Trip('AFR1', '2027-03-04', '13:00', '15:00', 'LFLL', 'LGAV');
    store.rails = const [other, lyon];
    expect([for (final r in railsOf(const [flight])) r.no], ['TGV 1']);
    expect(railArrives(lyon)!.toUtc(), DateTime.utc(2027, 3, 4, 8, 50));
    final next = nextAfterRail(lyon, const [flight], store.rails)!;
    expect((next.flight?.callsign, next.time.inMinutes), ('AFR1', 190));
    final m = withRails(momentsOf(const [flight], DateTime.utc(2027, 3, 1)), const [flight]);
    expect(m.indexWhere((x) => x.title.contains('TGV 1')), lessThan(m.indexWhere((x) => x.partIcon == Icons.flight_rounded)));
    expect([for (final x in m) x.at], [...[for (final x in m) x.at]]..sort());
    final again = Rail.fromJson(jsonDecode(jsonEncode(lyon.toJson())) as Map<String, dynamic>)!;
    expect((again.key, again.to, again.lat2), (lyon.key, lyon.to, lyon.lat2));
  });

  test('radio beacons and frequencies are there', () async {
    final r = await AirRadio.load();
    expect(r.beacons.length, greaterThan(9000));
    final yul = r.of(offline.airport('YUL')!);
    expect(yul.any((x) => x.$3 >= 118 && x.$3 < 137), isTrue);
    expect(AirRadio.mhz(119.9), '119.90');
    expect(AirRadio.mhz(118.725), '118.725');
  });

  test('the private mode asks nobody', () {
    final was = store.private;
    addTearDown(() => store.setPrivate(was));
    store.setPrivate(true);
    expect(Net.off, isTrue);
    expect(() => Net.ask(Uri.parse('https://example.org')), throwsA(isA<PrivateMode>()));
    store.setPrivate(false);
    expect(Net.off, isFalse);
  });

  test('the missing traveller can be found', () {
    final spots = jsonDecode(File('assets/play/traveller/spots.json').readAsStringSync()) as Map;
    final things = (spots['things'] as List).toSet();
    final all = jsonDecode(File('assets/lang/es.json').readAsStringSync()) as Map;
    void word(String s) => expect(all.containsKey(s), isTrue, reason: s);
    bool picture(String n) => File('assets/play/traveller/$n.webp').existsSync();
    expect(story.length, 6);
    for (final c in story) {
      expect(picture(c.scene), isTrue);
      word(c.title);
      word(c.intro);
      for (final r in c.riddles) {
        word(r.task);
        if (r.done.isNotEmpty) word(r.done);
        switch (r) {
          case Look x:
            expect((spots[x.scene] as Map).keys.toSet(), x.things.keys.toSet(), reason: x.scene);
            x.things.values.forEach(word);
          case Torn x:
            final p = Pieces(x.across * x.down, 5);
            expect(p.whole, isFalse);
            for (var i = 0; i < p.n; i++) {
              p.help();
            }
            expect(p.whole && picture(x.picture), isTrue);
          case Pick x:
            word(x.hint);
            x.answers.forEach(word);
            if (x.picture.isNotEmpty) expect([for (var i = 0; i < 4; i++) picture('${x.picture}$i')], everyElement(isTrue));
          case Place2 x:
            word(x.hint);
          case Order x:
            word(x.hint);
          case Talk x:
            word(x.who);
            for (final (q, a) in x.says) {
              word(q);
              word(a);
            }
          case Proof x:
            word(x.hint);
            for (final (t, w) in x.things) {
              expect(things.contains(t), isTrue, reason: t);
              word(w);
            }
          case Rings _:
        }
      }
    }
    for (final (h, t) in truths) {
      word(h);
      word(t);
    }
  });

  test('from any place to any other, by bus and metro, at every hour', () async {
    final l = await Metros.list(), e = l.firstWhere((e) => e.name == 'Montreal'), m = await Metros.city(e);
    expect(m.timed, isTrue);
    expect(m.lines.where((l) => l.quiet).length, greaterThan(150));
    expect(m.lines.where((l) => l.mode == 't').length, 5);
    const noon = (12 * 60, 0, 0), night = (3 * 60, 0, 0);
    // The airport to the middle of the city: the bus 747 first.
    final port = m.atAirport(offline.airport('YUL')!.at).stops;
    final peel = CitySpot('Peel', const LatLon(45.5007, -73.5747));
    final c = m.withEnds(null, peel), a = c.ways(port, [c.end!], now: noon);
    expect(a.first.legs.firstWhere((l) => l.line != null).line!.spoken, 'Bus 747');
    expect(a.first.minutes, inInclusiveRange(20, 75));
    // The same at night, when the metro sleeps.
    final n = c.ways(port, [c.end!], now: night);
    expect(n, isNotEmpty);
    for (final w in n) {
      expect(w.legs.every((l) => l.line == null || l.line!.mode == 'b'), isTrue);
    }
    // By day no night bus is offered.
    final north = CitySpot('home', const LatLon(45.5850, -73.6400)), stadium = CitySpot('stadium', const LatLon(45.5580, -73.5517));
    final d = m.withEnds(north, stadium), took = Stopwatch()..start();
    final ways = d.ways([d.begin!], [d.end!], now: noon);
    debugPrint('ways ${took.elapsedMilliseconds} ms: ${[for (final w in ways) '${w.minutes.round()} ${w.key}']}');
    expect(ways, isNotEmpty);
    for (final w in ways) {
      expect(w.legs.first.stops.first, d.begin);
      expect(w.legs.last.stops.last, d.end);
      expect(w.minutes, closeTo(w.legs.fold(0.0, (a, l) => a + l.minutes), 40));
      for (final (i, l) in w.legs.indexed) {
        if (i > 0) expect(l.line == null && w.legs[i - 1].line == null, isFalse);
        if (l.line?.quiet ?? false) {
          expect(int.parse(l.line!.ref), isNot(inInclusiveRange(350, 382)));
          // A bus goes only in its own direction.
          expect(l.line!.paths.any((p) => p.join(',').contains(l.stops.join(','))), isTrue);
        }
      }
    }
    // Next door one walks.
    final near = m.withEnds(peel, CitySpot('x', const LatLon(45.5030, -73.5720)));
    expect(near.ways([near.begin!], [near.end!], now: noon).any((w) => w.rides == 0), isTrue);
    // Other cities have no buses, but any place can be asked for.
    final p = await Metros.city(l.firstWhere((e) => e.name == 'Paris'));
    final q = p.withEnds(CitySpot('a', const LatLon(48.8606, 2.3376)), CitySpot('b', const LatLon(48.8867, 2.3431)));
    expect(q.ways([q.begin!], [q.end!]).first.rides, greaterThan(0));
    expect(taxiMinutes(20), inInclusiveRange(20, 45));
    // All the cities with buses find a way across the town, and quickly enough.
    for (final e in l.where((e) => e.buses)) {
      final c = await Metros.city(e);
      expect(c.lines.where((l) => l.bus).length, greaterThan(35), reason: e.name);
      expect(c.thanks, isNotEmpty, reason: e.name);
      final x = c.withEnds(CitySpot('a', LatLon(e.at.lat + .02, e.at.lon - .03)), CitySpot('b', LatLon(e.at.lat - .025, e.at.lon + .035)));
      final w = Stopwatch()..start(), ways = x.ways([x.begin!], [x.end!], now: noon);
      debugPrint('${e.name}: ${c.lines.length} lines ${c.stops.length} stops, ${w.elapsedMilliseconds} ms: ${ways.isEmpty ? '-' : '${ways.first.minutes.round()} min ${[for (final l in ways.first.legs) l.line?.spoken ?? 'walk'].join(' > ')}'}');
      expect(ways, isNotEmpty, reason: e.name);
      expect(ways.first.minutes, lessThan(110), reason: e.name);
    }
    // Every city has its known places.
    for (final e in l) {
      final all = await Metros.places(e);
      expect(all.length, greaterThan(4), reason: e.name);
      expect(all.every((x) => x.name.isNotEmpty && distanceKm(x.at, e.at) < 60), isTrue, reason: e.name);
    }
  });

  test('trains from city to city, with the way through both', () async {
    final l = await Metros.list(), r = await Metros.rail();
    expect(r.stops.length, greaterThan(9000));
    for (final (a, b, least, most) in const [('Paris', 'Lyon', 120, 330), ('Rome', 'Milan', 170, 420), ('Tokyo', 'Osaka', 150, 360), ('Beijing', 'Shanghai', 270, 600), ('Madrid', 'Barcelona', 150, 380), ('London', 'Manchester', 120, 360), ('Berlin', 'Munich', 230, 500), ('Amsterdam', 'Paris', 190, 480), ('Zurich', 'Geneva', 150, 330), ('Hong Kong', 'Guangzhou', 40, 240), ('London', 'Marseille', 330, 900), ('Paris', 'Barcelona', 330, 800)]) {
      MetroEntry at(String n) => l.firstWhere((e) => e.name == n);
      final x = (await townOf(at(a)))!, y = (await townOf(at(b)))!;
      final e = Metros.between(x.file, y.file, a, b, x.at, y.at), w = Stopwatch()..start(), c = await Metros.city(e), made = w.elapsedMilliseconds;
      final j = c, ways = c.ways(c.gates[x.file]!, c.gates[y.file]!, now: (720, 0, 0));
      debugPrint('$a (${x.note}) - $b (${y.note}): made $made ms, found ${w.elapsedMilliseconds - made} ms, ${ways.isEmpty ? '-' : '${ways.first.minutes.round()} min ${[for (final l in ways.first.legs) '${l.line?.spoken ?? 'walk'} to ${j.stops[l.stops.last].label}'].join(' > ')}'}');
      expect(ways, isNotEmpty, reason: '$a $b');
      expect(ways.first.legs.any((l) => l.line?.far ?? false), isTrue);
      expect(ways.first.minutes, inInclusiveRange(least, most), reason: '$a $b');
    }
  });

  test('nine men\'s morris', () {
    final g = Morris();
    for (final m in ['0', '3', '1', '4']) {
      expect(g.play(m), isTrue);
    }
    expect(g.play('2'), isTrue);
    expect((g.takes, g.turn), (true, 1));
    expect(g.play('5'), isFalse);
    expect(g.play('x3'), isTrue);
    expect((g.all(-1), g.turn), (8, -1));
    expect([for (final l in Morris.next) l.length].reduce((a, b) => a + b), 64);
    // The app plays whole games against itself, by the rules, to an end.
    for (var seed = 0; seed < 4; seed++) {
      final x = Morris();
      for (var i = 0; i < 400 && x.winner == 0 && !x.draw; i++) {
        expect(x.play(Morris.choose((x.moves, x.turn > 0 ? 1 : 0, seed * 1000 + i))), isTrue);
      }
      expect(x.winner != 0 || x.draw, isTrue);
      expect(x.winner, isNot(-1));
      expect(Morris.replay(x.moves).winner, x.winner);
    }
    // It closes a mill, or makes two threats at once.
    final h = Morris.replay(const ['0', '3', '10', '4']);
    expect(Morris.choose(([...h.moves, '12'], 2, 1)), isIn(const ['1', '5', '7']));
  });

  test('chess against the app', () {
    // Mate in one is found, and a queen is not left standing.
    final g = Chess.replay(const ['e2e4', 'e7e5', 'd1h5', 'b8c6', 'f1c4', 'g8f6']);
    final (f, t) = ChessMind.choose(ChessMind.task(g, 2, 1));
    expect('${Chess.name(f)}${Chess.name(t)}', 'h5f7');
    for (final level in const [0, 1, 2]) {
      final x = Chess(), w = Stopwatch()..start();
      for (var i = 0; i < 12 && x.end.isEmpty; i++) {
        final (f, t) = ChessMind.choose(ChessMind.task(x, level, i));
        expect(x.play('${Chess.name(f)}${Chess.name(t)}${x.arrives(f, t) ? 'q' : ''}'), isTrue);
      }
      debugPrint('chess level $level: ${x.moves.join(' ')} ${w.elapsedMilliseconds} ms');
    }
    // The better one wins against the easy one, or is far ahead.
    final x = Chess();
    for (var i = 0; i < 90 && x.end.isEmpty; i++) {
      final (f, t) = ChessMind.choose(ChessMind.task(x, x.white ? 1 : 0, i));
      x.play('${Chess.name(f)}${Chess.name(t)}${x.arrives(f, t) ? 'q' : ''}');
    }
    final m = ChessMind()..b.setAll(0, x.b);
    debugPrint('medium against easy: ${x.moves.length} moves, ${x.end}, ${m.count()}');
    expect(x.end == 'mate' && !x.white || m.count() > 300, isTrue);
  });

  test('every sudoku has one answer', () {
    for (var level = 0; level < 3; level++) {
      for (var seed = 0; seed < 4; seed++) {
        final s = Sudoku.make((level, seed));
        expect(Sudoku.solve([...s.given], most: 2), 1);
        for (var i = 0; i < 81; i++) {
          final g = [...s.answer]..[i] = 0;
          expect(Sudoku.fits(g, i, s.answer[i]), isTrue);
          expect(s.given[i] == 0 || s.given[i] == s.answer[i], isTrue);
        }
        expect(s.given.where((x) => x != 0).length, inInclusiveRange(Sudoku.clues[level] - 1, Sudoku.clues[level] + 9));
      }
    }
  });

  test('words are hidden in every language', () async {
    final was = lang;
    await loadLanguages();
    addTearDown(() => useLanguage(was));
    for (final code in const ['en', 'es', 'fr', 'it', 'de', 'ar', 'el']) {
      useLanguage(code);
      for (var t = 0; t < 3; t++) {
        final l = await wordsOf(t);
        for (var level = 0; level < 3; level++) {
          final g = WordGrid.make(l, level, 7);
          expect(g.words.length, const [6, 9, 12][level], reason: '$code ${wordThemes[t]}');
          expect(g.cells.every((c) => c.isNotEmpty), isTrue);
          for (final (i, (w, a, b)) in g.words.indexed) {
            expect([for (final c in g.line(a, b)) g.cells[c]].join(), WordGrid.letters(w).join(), reason: '$code $w');
            expect(g.found(b, a), i);
          }
        }
      }
    }
  });

  test('solitaire keeps to its rules', () {
    final r = math.Random(3);
    var won = 0;
    for (var seed = 0; seed < 40; seed++) {
      final g = Solitaire.deal(1, seed);
      expect(Solitaire.read(g.state)!.state, g.state);
      for (var i = 0; i < 500 && !g.won; i++) {
        final h = g.hint();
        if (h != null) {
          expect(g.move(h.$1, h.$2, h.$3), isTrue);
        } else if (!g.turn()) {
          break;
        }
        expect({for (final p in g.piles) ...p}.length, 52);
        if (r.nextInt(30) == 0) g.undo();
      }
      if (g.won) won++;
    }
    debugPrint('solitaire: $won of 40 solved');
    expect(won, greaterThan(3));
    expect(Solitaire.read('nonsense'), isNull);
  });

  test('an address search says only what was typed, and the city', () {
    final u = Addresses.question(' 1200 Peel ', const LatLon(45.53, -73.65));
    expect(u.host, Addresses.site);
    expect(u.queryParameters.keys.toSet(), {'q', 'format', 'limit', 'bounded', 'viewbox'});
    expect(u.queryParameters['q'], '1200 Peel');
    final l = Addresses.read('[{"lat":"45.5","lon":"-73.57","display_name":"1200, Rue Peel, Ville-Marie, Montréal, Québec"},{"lat":"x","lon":"1","display_name":"?"},{"lat":"45.49","lon":"-73.6","display_name":"Oratoire Saint-Joseph, Chemin Queen-Mary, Montréal"}]');
    expect([for (final x in l) x.name], ['1200 Rue Peel, Ville-Marie', 'Oratoire Saint-Joseph, Chemin Queen-Mary']);
    expect(Addresses.read('{}'), isEmpty);
  });

  test('a way can be watched and followed', () async {
    final l = await Metros.list();
    final m = await Metros.city(l.firstWhere((e) => e.name == 'Montreal'));
    int stop(String n) => m.stops.indexWhere((s) => s.name == n && m.linesAt[m.stops.indexOf(s)].any((k) => !m.lines[k].quiet));
    final way = m.ways([stop('Côte-Vertu')], [stop('Honoré-Beaugrand')]).first, r = Ride(m, way);
    // The film goes only forward and ends at the goal.
    var leg = 0, u = 0.0;
    for (var t = 0.0; t <= r.length; t += .1) {
      final s = r.at(t);
      expect(s.leg > leg || s.leg == leg && s.u >= u - 1e-9, isTrue);
      expect(r.spot(s.leg, s.u).isFinite, isTrue);
      leg = s.leg;
      u = s.u;
    }
    expect(r.at(r.length).doing, Doing.arrived);
    // The curve goes through every station.
    for (var i = 0; i < r.stops(0); i++) {
      expect((r.spot(0, i.toDouble()) - r.plan[way.legs[0].stops[i]]).distance, lessThan(1e-6));
    }
    // By the clock alone it waits before the change until one says so.
    var now = DateTime(2026, 12, 29, 12);
    final q = Company(r, now);
    expect(q.left, r.stops(0) - 1);
    q.tick(now = now.add(const Duration(minutes: 5)));
    expect(q.u, 0);
    q.leave(now);
    q.tick(now = now.add(Duration(seconds: (way.legs[0].minutes * 30).round())));
    expect(q.u, inInclusiveRange(3, r.stops(0) - 3));
    expect(q.estimated(now), isTrue);
    q.tick(now = now.add(const Duration(hours: 2)));
    expect((q.leg, q.rolling, q.left), (0, true, 1));
    q.here(now);
    expect((q.leg, q.rolling, q.u), (1, false, 0));
    // The satellites put it where it is, and far away they say nothing.
    q.leave(now);
    expect(q.fix(m.stops[way.legs[1].stops[4]].at, now), isTrue);
    expect(q.u, closeTo(4, .2));
    expect(q.estimated(now), isFalse);
    expect(q.fix(const LatLon(46, -74), now), isFalse);
    while (!q.arrived) {
      q.here(now);
    }
    expect(q.leg, way.legs.length - 1);
  });

  test('the likely delay is told without a key', () {
    const t = Trip('AFR1', '2027-03-04', '13:00', '15:00', 'LFLL', 'LGAV');
    final d = departure(t)!, plane = Aircraft('abc')..callsign = 'AFR1'..lat = 45.72..lon = 5.08..onGround = true..seen = d;
    expect(DelayCard.words(t, null, d.subtract(const Duration(days: 2))), isNull);
    expect(DelayCard.words(t, null, d.subtract(const Duration(hours: 3)))!.$1, 'Not known yet');
    expect(DelayCard.words(t, const TripNews(null, null, Duration(minutes: 40)), d.subtract(const Duration(hours: 1)))!.$3, isTrue);
    expect(DelayCard.words(t, TripNews(plane, null), d.subtract(const Duration(minutes: 30)))!.$1, 'Probably on time');
    expect(DelayCard.words(t, TripNews(plane, null), d.add(const Duration(minutes: 25)))!.$3, isTrue);
    expect(DelayCard.words(t, null, d.add(const Duration(minutes: 25))), isNull);
  });
}
