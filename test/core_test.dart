import 'dart:io';

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_travels/airline_colors.dart';
import 'package:safe_travels/app.dart';
import 'package:safe_travels/geo.dart';
import 'package:safe_travels/live.dart';
import 'package:safe_travels/offline.dart';
import 'package:safe_travels/screens/airport.dart';
import 'package:safe_travels/screens/lists.dart';
import 'package:safe_travels/store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    offline = await Offline.load();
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

  test('a wide map is covered by several circles, a close one by one', () {
    expect(Live.cover(const LatLon(45, 10), 100, 100).length, 1);
    expect(Live.cover(const LatLon(45, 10), 1500, 1500).length, greaterThan(9));
  });

  test('no gaps on a wide screen, anywhere on earth', () {
    for (final mid in const [LatLon(45, 10), LatLon(-33, 178), LatLon(62, -150), LatLon(2, 0)]) {
      final c = Live.cover(mid, 700, 900);
      for (final n in [-700.0, -400.0, 0.0, 450.0, 700.0]) {
        for (final e in [-500.0, -300.0, 0.0, 350.0, 500.0]) {
          final p = destination(destination(mid, 0, n), 90, e);
          final near = c.map((x) => distanceKm(x.mid, p) / 1.852).reduce((a, b) => a < b ? a : b);
          expect(near, lessThan(255), reason: '${mid.lat} $n $e');
        }
      }
    }
  });

  test('departures say when the flight left, not how far it is', () {
    expect(leftAgo(5, 180), 'Just left');
    expect(leftAgo(100, 380), 'left 13 min ago');
    expect(leftAgo(2000, 450), 'left 2 h 30 min ago');
    expect(flightTime(2424), '3 h 30 min');
  });

  test('moving a wide map keeps most pieces', () {
    final a = Live.cover(const LatLon(45, 10), 700, 900).map((c) => c.key).toSet();
    final b = Live.cover(const LatLon(45, 13), 700, 900).map((c) => c.key).toSet();
    expect(a.intersection(b).length, greaterThan(a.length ~/ 2));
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
  });

  test('landing alert fires once, only on a change', () {
    store = Store(testDir: Directory.systemTemp);
    final w = Watcher(), f = Favourite(FavKind.plane, 'SX-NEB', alert: false);
    final a = live.planes['4691e1']!;
    w.take(f, a);
    a.onGround = true;
    w.take(f, a);
    expect(w.of(f), a);
  });
}
