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
import 'package:safe_travels/speed.dart';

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
    // How long until a view is full: with both networks, and on a day when
    // the limited one has nothing left. What was found after a longer while
    // is taken as everything there is.
    for (final spent in [if (Platform.environment['GITHUB_REF'] != 'refs/heads/main') ...[false, true]]) {
      for (final (name, mid, w, h) in [
        ('close', const LatLon(49, 2.5), 60.0, 120.0),
        ('country', const LatLon(47, 8), 350.0, 700.0),
        ('Europe', const LatLon(48, 8), 1000.0, 2000.0),
        ('North America', const LatLon(40, -95), 1500.0, 3000.0),
      ]) {
        final x = Live(o), c = Stopwatch()..start(), at = <(int, int)>[];
        if (spent) x.networks.first.restUntil = DateTime.now().add(const Duration(hours: 1));
        x.watch(mid, w, h);
        while (c.elapsed.inSeconds < (w > 900 ? 45 : 8)) {
          await Future<void>.delayed(const Duration(milliseconds: 100));
          at.add((c.elapsedMilliseconds, x.planes.length));
        }
        final all = x.planes.length;
        String when(double part) => ((at.firstWhere((e) => e.$2 >= all * part).$1) / 1000).toStringAsFixed(1);
        print('VIEW $name${spent ? ', one network' : ''}: first ${when(.01)} s, half ${when(.5)} s, most (80%) ${when(.8)} s, $all planes, problem ${x.problem}, left today ${x.networks.first.left}');
        print('  last answers ${speed.answers.reversed.take(5).toList()}');
        x.rest();
        await Future<void>.delayed(Duration(seconds: spent ? 2 : 35));
      }
    }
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
  }, timeout: const Timeout(Duration(minutes: 8)));
}
