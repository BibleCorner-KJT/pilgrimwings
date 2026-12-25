// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

// Asks the real services once, with the app's own code. Not part of the
// normal tests, because those services can be down for reasons of their own.
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safe_travels/geo.dart';
import 'package:safe_travels/live.dart';
import 'package:safe_travels/offline.dart';
import 'package:safe_travels/road.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  HttpOverrides.global = null;

  test('live services', () async {
    final o = await Offline.load();
    final l = Live(o);
    for (final by in ['car', 'bike', 'foot']) {
      try {
        print('Jounieh to Beirut airport by $by: ${await Roads.ask(const LatLon(33.98127, 35.61749), o.airport('BEY')!.at, by)}');
      } catch (e) {
        print('route service, $by: $e');
      }
    }
    for (final code in ['ATH', 'YUL', 'LHR']) {
      final a = o.airport(code)!;
      final p = await l.around(a.at, 250);
      final routed = p.where((x) => l.routeOf(x) != null).length;
      final typed = p.where((x) => x.type.isNotEmpty).length;
      final w = await l.weather(a);
      print('$code: ${p.length} planes from ${l.sourceName}, $typed with a type, '
          '$routed with a route, to $code: '
          '${p.where((x) => l.routeOf(x)?.to.icao == a.icao).length}; '
          'weather ${w?.tempC} ${w?.sky} wind ${w?.windDir} ${w?.windKmh?.round()}');
    }
    // How long until a wide view of Europe is full, both networks together.
    final wide = Live(o), clock = Stopwatch()..start();
    wide.watch(const LatLon(47, 8), 450, 900);
    var first = 0;
    while (wide.filling && clock.elapsed.inSeconds < 60) {
      await Future<void>.delayed(const Duration(milliseconds: 50));
      if (first == 0 && wide.planes.isNotEmpty) first = clock.elapsedMilliseconds;
    }
    print('wide view: first planes after $first ms, full after '
        '${clock.elapsedMilliseconds} ms, ${wide.planes.length} planes');
    for (final (name, w, h) in [('phone, country', 60.0, 120.0), ('phone, city', 8.0, 16.0)]) {
      final x = Live(o), c = Stopwatch()..start();
      x.watch(const LatLon(49, 2.5), w, h);
      var f = 0;
      while (x.filling && c.elapsed.inSeconds < 30) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        if (f == 0 && x.planes.isNotEmpty) f = c.elapsedMilliseconds;
      }
      print('$name: first $f ms, full ${c.elapsedMilliseconds} ms, ${x.planes.length} planes');
      x.rest();
      await Future<void>.delayed(const Duration(seconds: 2));
    }
    await Future<void>.delayed(const Duration(seconds: 45));
    print('after 45 s more: ${wide.planes.length} planes, problem: ${wide.problem}');
    wide.rest();
    final some = l.planes.values.firstWhere((x) => o.airlineOf(x.callsign) != null && x.reg.isNotEmpty);
    print('by callsign: ${(await l.byCallsign(some.callsign))?.hex == some.hex}');
    print('by registration: ${(await l.byReg(some.reg))?.hex == some.hex}');
    print('by radio code: ${(await l.byHex(some.hex))?.hex == some.hex}');
    // Each fallback on its own.
    for (final u in [
      'https://api.planespotters.net/pub/photos/hex/${some.hex.toUpperCase()}',
      'https://api.adsb.lol/v2/lat/51.470/lon/-0.460/dist/50',
      'https://opendata.adsb.fi/api/v3/lat/51.470/lon/-0.460/dist/50',
      'https://opendata.adsb.fi/api/v2/registration/${some.reg}',
    ]) {
      await Future<void>.delayed(const Duration(seconds: 2));
      final c = HttpClient()..userAgent = 'SafeTravels/0.1 (+https://knowingjesus.today)';
      final res = await (await c.getUrl(Uri.parse(u))).close();
      final body = await res.transform(const SystemEncoding().decoder).join();
      var n = -1;
      try {
        n = Live(o).ingest(body).length;
      } catch (_) {}
      print('${res.statusCode} $n planes  ${body.length > 400 ? body.substring(0, 400) : body}'
          .replaceAll('\n', ' '));
    }
    // One airline, and military aircraft, all over the world.
    for (final who in ['ACA', 'military']) {
      final w = Live(o)..fleet({who});
      final clock = Stopwatch()..start();
      w.watch(const LatLon(45, -73), 100, 100);
      for (var i = 0; i < 40 && w.fleetDone < w.fleetTotal || i < 12; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 500));
      }
      final l = [for (final a in w.planes.values) if (who == 'ACA' ? a.callsign.startsWith('ACA') : a.military) a];
      final lon = [for (final a in l) a.lon]..sort();
      print('$who: ${l.length} planes after ${clock.elapsedMilliseconds} ms, from ${lon.isEmpty ? '-' : '${lon.first.round()} to ${lon.last.round()}'} degrees; asked ${w.fleetDone} of ${w.fleetTotal}');
      w.rest();
    }
    expect(distanceKm(const LatLon(0, 0), const LatLon(0, 1)), greaterThan(100));
  }, timeout: const Timeout(Duration(minutes: 5)));
}
