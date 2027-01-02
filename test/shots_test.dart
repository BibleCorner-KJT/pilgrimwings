// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

// Draws the main screens with sample flights into shots/ so the look can be
// checked without a phone. Run with --update-goldens.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_travels/screens/ride.dart';
import 'package:safe_travels/screens/metro_map.dart';
import 'package:safe_travels/screens/traveller.dart';
import 'package:safe_travels/screens/rail.dart';
import 'package:safe_travels/screens/metro.dart';
import 'package:safe_travels/screens/take_me.dart';
import 'package:safe_travels/screens/journey.dart';
import 'package:safe_travels/screens/morris.dart';
import 'package:safe_travels/screens/solitaire.dart';
import 'package:safe_travels/screens/sudoku.dart';
import 'package:safe_travels/screens/words.dart';
import 'package:safe_travels/solitaire.dart';
import 'package:safe_travels/sudoku.dart';
import 'package:safe_travels/wordgrid.dart';
import 'package:safe_travels/vehicles.dart';
import 'package:safe_travels/traveller.dart';
import 'package:safe_travels/metro.dart';
import 'package:safe_travels/app.dart';
import 'package:safe_travels/cities.dart';
import 'package:safe_travels/feasts.dart';
import 'package:safe_travels/geo.dart';
import 'package:safe_travels/i18n.dart';
import 'package:safe_travels/live.dart';
import 'package:safe_travels/main.dart';
import 'package:safe_travels/map_view.dart';
import 'package:safe_travels/offline.dart';
import 'package:safe_travels/screens/airport.dart';
import 'package:safe_travels/screens/city.dart';
import 'package:safe_travels/screens/connect.dart';
import 'package:safe_travels/screens/devices.dart';
import 'package:safe_travels/screens/games.dart';
import 'package:safe_travels/screens/official.dart';
import 'package:safe_travels/official.dart';
import 'package:safe_travels/quiet.dart';
import 'package:safe_travels/screens/tower.dart';
import 'package:safe_travels/screens/voyage.dart';
import 'package:safe_travels/screens/window.dart';
import 'package:safe_travels/sky.dart';
import 'package:safe_travels/voyage.dart';
import 'package:safe_travels/screens/gate.dart';
import 'package:safe_travels/screens/road.dart';
import 'package:safe_travels/play.dart';
import 'package:safe_travels/road.dart';
import 'package:safe_travels/streets.dart';
import 'package:safe_travels/update.dart';
import 'package:safe_travels/screens/emergency.dart';
import 'package:safe_travels/screens/onboard.dart';
import 'package:safe_travels/screens/receiver.dart';
import 'package:safe_travels/ground.dart';
import 'package:safe_travels/pilgrim.dart';
import 'package:safe_travels/screens/passport.dart';
import 'package:safe_travels/screens/pilgrim.dart';
import 'package:safe_travels/screens/ticket.dart';
import 'package:safe_travels/screens/timeline.dart';
import 'package:safe_travels/screens/family.dart';
import 'package:safe_travels/screens/find.dart';
import 'package:safe_travels/screens/privacy.dart';
import 'package:safe_travels/screens/real.dart';
import 'package:safe_travels/version.dart';
import 'package:safe_travels/screens/flight.dart';
import 'package:safe_travels/screens/lists.dart';
import 'package:safe_travels/screens/map_screen.dart';
import 'package:safe_travels/replay.dart' show Replay, ReplayCard;
import 'package:safe_travels/way.dart' show MyWay;
import 'package:safe_travels/screens/aloft.dart';
import 'package:safe_travels/screens/menu.dart';
import 'package:safe_travels/screens/people.dart';
import 'package:safe_travels/screens/planes.dart';
import 'package:safe_travels/screens/seats.dart';
import 'package:safe_travels/screens/share.dart';
import 'package:safe_travels/screens/trips.dart';
import 'package:safe_travels/widgets.dart';
import 'package:safe_travels/cockpit.dart';
import 'package:safe_travels/wings.dart';
import 'package:safe_travels/world.dart';
import 'package:safe_travels/screens/facts.dart';
import 'package:safe_travels/screens/lock.dart';
import 'package:safe_travels/screens/spot.dart';
import 'package:safe_travels/screens/way.dart';
import 'package:safe_travels/screens/credits.dart';
import 'package:safe_travels/screens/settings.dart';
import 'package:safe_travels/facts.dart';
import 'package:safe_travels/screens/sky.dart';
import 'package:safe_travels/store.dart';
import 'package:safe_travels/churches.dart';
import 'package:safe_travels/screens/churches.dart';
import 'package:safe_travels/screens/locate.dart';
import 'package:safe_travels/ruler.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

const _f = [
  ['AEE602', 'A20N', 'ATH', 'LHR', .56], ['DLH1284', 'A321', 'FRA', 'ATH', .72],
  ['AFR1204', 'BCS3', 'CDG', 'FCO', .45], ['IBE3230', 'A320', 'MAD', 'FCO', .5],
  ['AUA641', 'E195', 'VIE', 'BCN', .7], ['LOT331', 'B38M', 'WAW', 'CDG', .6],
  ['ROT391', 'AT76', 'OTP', 'VIE', .3], ['KLM1575', 'B77W', 'AMS', 'ATH', .6],
  ['SWR1842', 'BCS1', 'ZRH', 'ATH', .9], ['UAE45', 'A388', 'DXB', 'FRA', .8],
  ['BAW162', 'B789', 'TLV', 'LHR', .55], ['EZY81', 'A20N', 'LGW', 'NAP', .5],
  ['MEA201', 'A21N', 'BEY', 'LHR', .5], ['NJE12AB', 'GLF6', 'GVA', 'NAP', .5],
  ['FDX5', 'B763', 'CDG', 'BUD', .5], ['HBABC', 'C172', 'ZRH', 'MXP', .6],
  ['IFALP', 'EC35', 'MXP', 'VCE', .5], ['RCH4', 'C17', 'NAP', 'MUC', .55],
];

Future<void> _fonts() async {
  Future<void> add(String fam, List<String> files) async {
    final l = FontLoader(fam);
    for (final f in files) {
      l.addFont(Future.value(ByteData.view(File(f).readAsBytesSync().buffer)));
    }
    await l.load();
  }

  await add('B612', ['fonts/B612-Regular.ttf', 'fonts/B612-Bold.ttf']);
  await add('NotoArabic', ['fonts/NotoSansArabic-Regular.ttf', 'fonts/NotoSansArabic-Bold.ttf']);
  await add('NotoSans', ['fonts/NotoSans-Regular.ttf', 'fonts/NotoSans-Bold.ttf']);
  await add('Hanken', ['fonts/HankenGrotesk.ttf']);
  final root = Platform.environment['FLUTTER_ROOT'];
  final icons = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) await add('MaterialIcons', [icons.path]);
}

/// Real pieces of Beirut and Athens, because the tests have no internet.
Uint8List? _block(int z, int x, int y) {
  final l = [for (final f in Directory('test/streets').listSync()) if (f.path.endsWith('-$z-$x-$y.pbf')) f as File];
  return l.isEmpty ? null : l.first.readAsBytesSync();
}

ScrollableState tester0(WidgetTester t) => t.state<ScrollableState>(find.byType(Scrollable).first);

class _AllVehicles extends CustomPainter {
  @override
  void paint(Canvas c, Size z) {
    c.drawRect(Offset.zero & z, Paint()..color = const Color(0xFF2C3A47));
    for (final (i, (m, col)) in const [('m', Color(0xFF069037)), ('l', Color(0xFF84BD00)), ('t', Color(0xFFE0566A)), ('r', Color(0xFFD9A400)), ('i', Color(0xFF1C5C93)), ('b', Color(0xFF009EE0))].indexed) {
      c.save();
      c.translate(m == 'b' ? 190 : 310, 50 + i * 82.0);
      if (m == 'b') {
        paintBus(c, col, 0, size: 2.4);
      } else {
        for (final (n, car) in carsOf(m).indexed) {
          if (n > 0) c.translate(-(carsOf(m)[n - 1].long + car.long) / 2 * 2.4 - 4, 0);
          paintCar(c, car, col, 2.4, 1);
        }
      }
      c.restore();
    }
  }

  @override
  bool shouldRepaint(_) => false;
}

void main() {
  late Directory d;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _fonts();
    await loadLanguages();
    for (final l in languages.keys) {
      await Facts.of(l);
    }
    tzdata.initializeTimeZones();
    d = Directory.systemTemp.createTempSync('shots');
    offline = await Offline.load();
    world = await World.load();
    for (final c in ['LFPG', 'EGLL']) {
      await world.readMap(c);
    }
  });

  Future<void> shoot(WidgetTester t, String name, {Widget? page, int at = 0,
      Size size = const Size(390, 844), String theme = 'dark', bool pick = false,
      LatLon at0 = const LatLon(44, 12), double zoom = 5.1, String? port,
      Future<void> Function()? after, void Function()? before}) async {
    t.view.physicalSize = size * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      store = Store(testDir: Directory('${d.path}/$name'));
      await store.start();
      for (final c in ['LHR', 'BEY', 'DOH', 'YUL', 'CDG']) {
        await Cities.picture('assets/city/$c.webp');
      }
    });
    live = Live(offline, paused: true);
    final ac = <Map<String, dynamic>>[
      for (final (i, f) in _f.indexed)
        () {
          final a = offline.airport(f[2] as String)!, b = offline.airport(f[3] as String)!;
          final g = greatCircle(a.at, b.at, steps: 100);
          final k = ((f[4] as double) * 100).round();
          final p = unproject(g[k]), q = unproject(g[k + 1]);
          final dir = (g[k + 1] - g[k]).direction * 57.29578 + 90;
          return {
            'hex': '40000${i.toRadixString(16)}', 'flight': f[0], 't': f[1], 'r': 'SX-NE$i',
            'lat': p.lat, 'lon': p.lon, 'track': (dir + 360) % 360, 'gs': 440 + i,
            'alt_baro': 33000 + i * 500, 'category': 'A3', 'seen_pos': 0, 'squawk': '1000',
            'q': q.lat, 'dbFlags': f[0] == 'RCH4' ? 1 : 0
          };
        }()
    ];
    live.ingest(jsonEncode({'ac': ac}));
    live.lastUpdate = DateTime.now();
    store.theme = theme;
    store.language = 'en';
    pastTrips.value = false;
    TakeOffCard.open.value = false;
    MyFix.here = null;
    meButton = false;
    mapExtra.value = null;
    store.people = const [Traveller('George', 'me', until: '2031-05-01'), Traveller('Mum', 'parent', until: '2027-04-01'), Traveller('Anna', 'child')];
    store.viewLat = at0.lat;
    store.viewLon = at0.lon;
    store.viewZoom = zoom;
    final soon = DateTime(2026, 12, 29);
    store.trips = [
      Trip('MEA202', soon.toIso8601String().substring(0, 10), '13:45', '20:35', 'EGLL', 'OLBA', who: 'Mum'),
      if (name.startsWith('4')) ...const [
        Trip('BAW304', '2026-12-28', '08:00', '10:20', 'EGLL', 'LFPG', gate: 'A10', gateIn: 'K41'),
        Trip('MEA210', '2026-12-28', '12:05', '17:30', 'LFPG', 'OLBA', gate: 'M28'),
      ],
    ];
    store.past = const [
      Trip('MEA201', '2026-01-04', '08:00', '11:00', 'OLBA', 'EGLL'),
      Trip('AFR344', '2025-06-14', '13:00', '', 'LFPG', 'CYUL'),
      Trip('', '2019-09-02', '', '', 'EGLL', 'LGAV'),
      Trip('UAE1', '2018-03-02', '08:00', '', 'OMDB', 'EGLL', who: 'Dad'),
      Trip('SIA317', '2017-03-02', '08:00', '', 'EGLL', 'WSSS'),
    ];
    mapExtra.value = null;
    ruler.value = null;
    if (name.contains('weather')) {
      store.layers.add('weather');
      for (final (c, sky) in const [('LFPG', 'rain'), ('LIRF', 'clear'), ('EDDF', 'overcast'), ('LSZH', 'snow'), ('LEMD', 'some cloud')]) {
        live.putWeather(c, Weather(11, 200, 20, null, 1012, sky, '', ''));
      }
    }
    before?.call();
    chosenAirport.value = port == null ? null : offline.airport(port);
    filter.clear();
    store.favs = [
      Favourite(FavKind.flight, 'AEE602', tags: {'Family'}, alert: true, who: 'Mum', drive: 40),
      Favourite(FavKind.plane, 'SX-NE7', tags: {'Spotted'}),
      Favourite(FavKind.airport, 'LGAV'), Favourite(FavKind.airport, 'CYUL'),
    ];
    final first = live.planes.values.first;
    watcher.take(store.favs[0], first);
    tab.value = at;
    selected.value = pick ? first : null;
    await t.pumpWidget(SafeTravels(key: UniqueKey()));
    // Drawing the outlines onto one picture takes real time.
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 1500)));
    await t.pump(const Duration(milliseconds: 300));
    if (page != null) {
      // Games lie over the whole screen.
      name.startsWith(RegExp('92-tower-|98-sail|98-end|93-tale|77-film|95-(?!start)|00-store-[478]')) ? unawaited(play(page)) : go(page);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
    }
    if (after != null) await after();
    await t.runAsync(() async {
      for (final e in find.byType(Image).evaluate().toList()) {
        await precacheImage((e.widget as Image).image, e);
      }
    });
    await t.pump(const Duration(milliseconds: 200));
    expect(t.takeException(), isNull);
    if (page == null && at == 0) {
      // The map must fill the screen above the menu bar.
      expect(t.getSize(find.byType(MapView)).height, greaterThan(size.height * .8));
    }
    debugDisableShadows = false;
    await t.pump();
    void redraw(Element e) {
      e.renderObject?.markNeedsPaint();
      e.visitChildren(redraw);
    }

    redraw(t.element(find.byType(SafeTravels)));
    await t.pump();
    await expectLater(find.byType(SafeTravels), matchesGoldenFile('../shots/$name.png'));
    debugDisableShadows = true;
    watcher.stop();
    await t.pumpWidget(const SizedBox());
    await t.pump(const Duration(seconds: 30));
  }

  testWidgets('map', (t) => shoot(t, '01-map', pick: true));
  testWidgets('map count', (t) => shoot(t, '01-map-count', before: () => store.count = true));
  testWidgets('map light', (t) => shoot(t, '02-map-light', theme: 'light', pick: true));
  testWidgets('flight', (t) async {
    late FlightScreen p;
    offline.airport('ATH');
    p = FlightScreen(Aircraft('400000'));
    live = Live(offline, paused: true);
    p.a.update({'flight': 'AEE602', 't': 'A20N', 'r': 'SX-NEB', 'lat': 46.1, 'lon': 12.5,
        'track': 309, 'gs': 452, 'alt_baro': 37000, 'category': 'A3', 'squawk': '2041'}, DateTime.now());
    await shoot(t, '03-flight', page: p, size: const Size(390, 1650));
  });
  testWidgets('airport', (t) => shoot(t, '04-airport', page: AirportScreen(offline.airport('ATH')!)));
  testWidgets('privacy', (t) => shoot(t, '15-privacy', page: const PrivacyScreen(), size: const Size(390, 1150)));
  testWidgets('prayer', (t) => shoot(t, '16-prayer', page: const PrayerScreen(''), size: const Size(390, 1300)));
  testWidgets('airport leaving', (t) => shoot(t, '14-airport-leaving', page: AirportScreen(offline.airport('ATH')!, startSide: 1)));
  testWidgets('airport yul', (t) => shoot(t, '05-airport-yul', page: AirportScreen(offline.airport('YUL')!), theme: 'light'));
  testWidgets('filters', (t) => shoot(t, '06-filters', page: const FilterScreen()));
  testWidgets('find', (t) => shoot(t, '07-find', page: const FindScreen()));
  testWidgets('favourites', (t) => shoot(t, '08-favourites', at: 2));
  testWidgets('favourites silent', (t) => shoot(t, 'r1-fav-silent', at: 2, size: const Size(390, 1000), after: () async {
        final a = Aircraft('4a0001')
          ..update({'flight': 'MEA202', 't': 'A333', 'lat': 46.1, 'lon': 12.5, 'track': 125, 'gs': 470, 'alt_baro': 37000, 'category': 'A5', 'seen_pos': 2400}, DateTime.now());
        final f = Favourite(FavKind.flight, 'MEA202');
        store.favs = [f, ...store.favs];
        watcher.guess(f, a);
        await t.pump();
        await t.pump(const Duration(milliseconds: 400));
      }));
  for (final (n, z, p, th) in const [('world', 3.1, LatLon(25, 20), 'colour'), ('levant', 5.6, LatLon(34, 42), 'dark'), ('levant-near', 7.2, LatLon(32.5, 36), 'light'), ('europe', 5.0, LatLon(48, 14), 'colour'), ('america', 4.2, LatLon(0, -60), 'light'), ('canada', 6.2, LatLon(46.5, -73), 'dark'), ('lakes', 4.8, LatLon(45, -84), 'light'), ('africa', 4.6, LatLon(-2, 31), 'colour'), ('galilee', 8.2, LatLon(32.4, 35.6), 'colour')]) {
    testWidgets('rivers $n', (t) => shoot(t, 'r2-rivers-$n', theme: th, zoom: z, at0: p));
  }
  for (final (n, z, th) in const [('far', 9.4, 'light'), ('near', 12.8, 'dark')]) {
    testWidgets('churches $n', (t) => shoot(t, 'r3-churches-$n', theme: th, zoom: z, at0: const LatLon(37.976, 23.73), before: () => store.layers.add('churches'), after: () async {
          await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 900)));
          mapRedraw.value++;
          await t.pump(const Duration(milliseconds: 300));
        }));
  }
  testWidgets('churches list', (t) async {
    await t.runAsync(() => Churches.near(offline.airport('CYUL')!.at));
    await shoot(t, 'r4-list', page: ChurchesScreen(offline.airport('CYUL')!.at, 'Montreal'), size: const Size(390, 1500));
  });
  testWidgets('church', (t) async {
    late Church c;
    await t.runAsync(() async => c = (await Churches.near(offline.airport('CYUL')!.at)).map((x) => x.$1).firstWhere((c) => c.times.isNotEmpty && c.web.isNotEmpty));
    await shoot(t, 'r5-church', page: ChurchScreen(c), size: const Size(390, 1000));
  });
  for (final (n, z, p, th, l) in const [
    ('space', 2.0, LatLon(30, 25), 'dark', ''), ('space-light', 2.0, LatLon(20, -60), 'light', ''), ('space-colour', 2.2, LatLon(35, 60), 'colour', ''),
    ('south', 2.4, LatLon(-75, 20), 'dark', ''), ('south2', 2.4, LatLon(-75, 20), 'colour', ''), ('north', 2.4, LatLon(75, 20), 'colour', ''), ('europe', 4.0, LatLon(47, 14), 'colour', ''), ('levant', 5.0, LatLon(34, 40), 'dark', ''),
    ('near', 5.7, LatLon(46, 12), 'light', ''), ('ruler', 2.0, LatLon(48, -20), 'dark', 'r'), //
  ]) {
    testWidgets('globe $n', (t) => shoot(t, 'g1-$n', theme: th, zoom: z, at0: p, before: () {
          store.globe = true;
          if (l == 'r') ruler.value = const [(LatLon(45.5, -73.57), 'Montreal'), (LatLon(31.78, 35.22), 'Jerusalem')];
        }));
  }
  testWidgets('globe wide', (t) => shoot(t, 'g1-wide', theme: 'colour', zoom: 2.4, at0: const LatLon(30, 40), size: const Size(1200, 800), before: () => store.globe = true));
  testWidgets('ruler flat', (t) => shoot(t, 'g2-ruler', theme: 'light', zoom: 1.7, at0: const LatLon(45, -20), before: () => ruler.value = const [(LatLon(45.5, -73.57), 'Montreal'), (LatLon(31.78, 35.22), 'Jerusalem')]));
  testWidgets('ruler start', (t) => shoot(t, 'g2-ruler-start', zoom: 4, before: () => ruler.value = const []));
  testWidgets('map options', (t) => shoot(t, 'g3-options', page: const MapOptions()));
  testWidgets('holy place shared', (t) => shoot(t, '65-shared', page: HolyScreen(pilgrim.places.firstWhere((h) => h.name.startsWith('Rome, Saint Mary Major')))));
  testWidgets('menu more', (t) => shoot(t, 'g3-more', at: 5));
  testWidgets('menu way', (t) => shoot(t, 'g3-way', page: const HubScreen('way')));
  testWidgets('the ruler takes the taps on the map', (t) async {
    await shoot(t, 'g2-ruler-taps', zoom: 5, after: () async {
      ruler.value = const [];
      await t.pump();
      await t.tapAt(const Offset(120, 400));
      await t.pump(const Duration(milliseconds: 400));
      await t.tapAt(const Offset(280, 480));
      await t.pump(const Duration(milliseconds: 400));
      expect(ruler.value!.length, 2);
    });
  });
  testWidgets('church finder', (t) => shoot(t, 'r6-finder', page: const ChurchFinder(), theme: 'light'));
  testWidgets('locate', (t) => shoot(t, 'r7-locate', page: LocateScreen(Favourite(FavKind.flight, 'MEA202'))));
  testWidgets('network question', (t) => shoot(t, 'r8-network', at: 4, theme: 'light', size: const Size(390, 1400), before: () => store.askNetwork = true));
  testWidgets('emergencies', (t) async {
    Aircraft a(String cs, String type, String q, double la, double lo, dynamic alt) => Aircraft('e$cs')..update({'flight': cs, 't': type, 'squawk': q, 'lat': la, 'lon': lo, 'gs': 420, 'track': 80, 'alt_baro': alt, 'seen_pos': 1}, DateTime.now());
    await shoot(t, '64-emergency', page: EmergencyScreen(still: [a('DLH456', 'A359', '7700', 50.2, 8.1, 9000), a('RYR81CV', 'B738', '7600', 41.2, 2.3, 21000), a('AFR11', 'B77W', '7700', 48.9, 2.4, 'ground')]), size: const Size(390, 1000));
    await shoot(t, '64-emergency-none', page: const EmergencyScreen(still: []), size: const Size(390, 700));
  });
  testWidgets('notice choice', (t) => shoot(t, '64-notice', page: const Scaffold(body: Padding(padding: EdgeInsets.all(20), child: NoticeChoice())), size: const Size(390, 500)));
  testWidgets('early at the airport', (t) => shoot(t, '64-early', page: Scaffold(body: ListView(padding: const EdgeInsets.all(20), children: const [ReachCard(Trip('MEA202', '2026-12-31', '13:45', '20:35', 'EGLL', 'OLBA', home: 45, lead: 120))])), size: const Size(390, 800)));
  testWidgets('settings', (t) => shoot(t, '09-settings', page: const SettingsScreen(), size: const Size(390, 1150)));
  testWidgets('airports', (t) => shoot(t, '10-airports', at: 1));
  testWidgets('colourful map', (t) => shoot(t, '20-colour', theme: 'colour'));
  testWidgets('colourful weather', (t) => shoot(t, '21-colour-weather', theme: 'colour', zoom: 5.8, at0: const LatLon(46, 8), port: 'CDG'));
  testWidgets('world', (t) => shoot(t, '22-colour-world', theme: 'colour', zoom: 3.4, at0: const LatLon(15, 60), size: const Size(1280, 800)));
  testWidgets('africa', (t) => shoot(t, '23-colour-africa', theme: 'colour', zoom: 4.2, at0: const LatLon(5, 32)));
  testWidgets('asia dark', (t) => shoot(t, '24-dark-asia', zoom: 4.2, at0: const LatLon(30, 110)));
  testWidgets('airport map', (t) => shoot(t, '25-airport-map', zoom: 13.4, at0: offline.airport('CDG')!.at));
  testWidgets('airport gates', (t) => shoot(t, '26-airport-gates', theme: 'colour', zoom: 15, at0: offline.airport('LHR')!.at));
  testWidgets('places inside an airport', (t) => shoot(t, '40-places', theme: 'colour', zoom: 16.5, at0: LatLon(offline.airport('CDG')!.lat - .005, offline.airport('CDG')!.lon + .02)));
  testWidgets('gate', (t) => shoot(t, '41-gate', page: GateScreen(offline.airport('CDG')!, gate: 'K41'), size: const Size(390, 1150)));
  testWidgets('gate from the entrance', (t) => shoot(t, '41-gate-trip', page: GateScreen(offline.airport('YUL')!, gate: '53', keep: (_) {}), size: const Size(390, 1150)));
  for (final (n, t, arriving, first) in const [
    ('unknown', Trip('MEA202', '2026-12-31', '13:45', '20:35', 'EGLL', 'OLBA'), false, <Trip>[]),
    ('terminal', Trip('MEA202', '2026-12-31', '13:45', '20:35', 'EGLL', 'OLBA', term: '4'), false, <Trip>[]),
    ('known', Trip('AFR566', '2026-12-31', '13:45', '20:35', 'LFPG', 'OLBA', gate: 'K41'), false, <Trip>[]),
    ('landed', Trip('MEA211', '2026-12-31', '08:45', '12:35', 'OLBA', 'LFPG', gateIn: 'K41'), true, <Trip>[]),
    ('landed-unknown', Trip('MEA211', '2026-12-31', '08:45', '12:35', 'OLBA', 'LFPG'), true, <Trip>[]),
    ('change', Trip('AFR344', '2026-12-31', '15:45', '17:35', 'LFPG', 'CYUL', gate: 'M24'), false, [Trip('MEA211', '2026-12-31', '08:45', '12:35', 'OLBA', 'LFPG', gateIn: 'K41')]),
    ('change-unknown', Trip('AFR344', '2026-12-31', '15:45', '17:35', 'LFPG', 'CYUL'), false, [Trip('MEA211', '2026-12-31', '08:45', '12:35', 'OLBA', 'LFPG')]),
  ]) {
    testWidgets('gate by trip $n', (tester) => shoot(tester, '41-trip-$n', page: GateScreen.trip(t, arriving: arriving), before: () => store.trips = [...first, t], size: const Size(390, 1500)));
  }
  for (final theme in const ['dark', 'light']) {
    testWidgets('my flight on the map $theme', (t) => shoot(t, '41-mine-$theme', theme: theme, zoom: 5.2, at0: const LatLon(45, 14), before: () {
      final d = zoneTime(offline.airport('EGLL')!, DateTime.now().toUtc().subtract(const Duration(hours: 2)))!;
      store.trips = [Trip('MEA202', d.toIso8601String().substring(0, 10), '${d.hour}'.padLeft(2, '0') + ':' + '${d.minute}'.padLeft(2, '0'), '', 'EGLL', 'OLBA')];
      live.planes['mine01'] = Aircraft('mine01')..update({'flight': 'MEA202', 't': 'A321', 'lat': 46.0, 'lon': 12.0, 'gs': 460, 'track': 118, 'alt_baro': 37000, 'seen_pos': 1}, DateTime.now());
    }));
  }
  testWidgets('no flight of mine again', (t) async => live.planes.remove('mine01'));
  testWidgets('choose where you are', (t) async {
    final a = offline.airport('CDG')!, m = world.airMap('LFPG', () {})!;
    await shoot(t, '41-pick', page: PickStop(a, m, 'Where are you?', null, start: true), size: const Size(390, 1150));
  });
  testWidgets('only the toilets', (t) => shoot(t, '40-places-wc', theme: 'light', zoom: 15.4, at0: LatLon(offline.airport('CDG')!.lat - .005, offline.airport('CDG')!.lon + .02), before: () => groundOnly.value = {'wc'}));
  testWidgets('no filter again', (t) async => groundOnly.value = const {});
  testWidgets('a gate can be taken away, and brought back', (t) async {
    final kept = <String>[];
    store.language = 'en';
    await t.pumpWidget(MaterialApp(navigatorKey: nav, home: GateScreen(offline.airport('CDG')!, gate: 'K41', keep: kept.add)));
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text('Remove gate K41 from my trip'));
    await t.pumpAndSettle();
    expect(kept, ['']);
    expect(find.text('Remove gate K41 from my trip'), findsNothing);
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(kept, ['', 'K41']);
    expect(find.text('Remove gate K41 from my trip'), findsOneWidget);
  });
  testWidgets('the word at the bottom leaves after five seconds, or by its X', (t) async {
    store.language = 'en';
    await t.pumpWidget(MaterialApp(navigatorKey: nav, home: const Scaffold(body: SizedBox.expand())));
    var back = 0;
    sayUndo('Removed', () => back++);
    await t.pumpAndSettle();
    expect(find.text('Removed'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
    await t.pumpAndSettle();
    expect(find.text('Removed'), findsNothing);
    sayUndo('Removed', () => back++);
    await t.pumpAndSettle();
    await t.tap(find.byIcon(Icons.close));
    await t.pumpAndSettle();
    expect(find.text('Removed'), findsNothing);
    expect(back, 0);
    sayUndo('Removed', () => back++);
    await t.pumpAndSettle();
    await t.tap(find.text('Undo'));
    await t.pumpAndSettle();
    expect(back, 1);
  });
  testWidgets('a wide window scrolls wherever the mouse is', (t) async {
    await t.binding.setSurfaceSize(const Size(1600, 700));
    await t.pumpWidget(MaterialApp(navigatorKey: nav, home: Page2('More', [for (var i = 0; i < 60; i++) SizedBox(height: 40, child: Text('row $i'))])));
    await t.pump();
    expect(t.getTopLeft(find.text('row 0')).dx, closeTo(480, 1));
    final p = TestPointer(1, PointerDeviceKind.mouse)..hover(const Offset(20, 400));
    await t.sendEventToBinding(p.scroll(const Offset(0, 300)));
    await t.pumpAndSettle();
    expect(find.text('row 0'), findsNothing);
    await t.binding.setSurfaceSize(null);
  });
  testWidgets('the star of a trip, with and without a flight number', (t) async {
    store.language = 'en';
    final before = [...store.favs];
    store.favs.clear();
    var edits = 0;
    await t.pumpWidget(MaterialApp(navigatorKey: nav, home: Scaffold(body: Column(children: [
      TripStar(const [Trip('MEA202', '2026-12-28', '', '', 'EGLL', 'OLBA'), Trip('MEA306', '2026-12-29', '', '', 'OLBA', 'HECA')], () => edits++),
      TripStar(const [Trip('', '2019-09-02', '', '', 'EGLL', 'LGAV')], () => edits++),
    ]))));
    await t.tap(find.byIcon(Icons.star_outline_rounded).first);
    await t.pumpAndSettle();
    expect([for (final f in store.favs) f.id], ['MEA202', 'MEA306']);
    await t.tap(find.byIcon(Icons.star_rounded));
    await t.pumpAndSettle();
    expect(store.favs, isEmpty);
    await t.tap(find.byIcon(Icons.star_outline_rounded).last);
    await t.pumpAndSettle();
    expect(edits, 1);
    store.favs.addAll(before);
  });
  testWidgets('search in More finds the games', (t) async {
    await t.pumpWidget(MaterialApp(home: Scaffold(body: const MoreScreen())));
    await t.enterText(find.byType(TextField).first, 'chess');
    await t.pump();
    expect(find.text('Games'), findsOneWidget);
    expect(find.text('Family'), findsNothing);
  });
  testWidgets('from passport control, which the map does not show', (t) async {
    store.language = 'en';
    await t.binding.setSurfaceSize(const Size(500, 1400));
    await t.pumpWidget(MaterialApp(navigatorKey: nav, home: GateScreen(offline.airport('CDG')!, gate: 'K41')));
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text('Where are you?'));
    await t.pumpAndSettle();
    await t.tap(find.text('Passport control'));
    await t.pumpAndSettle();
    if (find.text('Where are you?').evaluate().isNotEmpty) {
      await t.tap(find.text('The closest one'));
      await t.pumpAndSettle();
    }
    expect(find.textContaining('min on foot'), findsOneWidget);
    expect(find.textContaining('00:00:00'), findsNothing);
    await t.binding.setSurfaceSize(null);
  });
  testWidgets('gate on the map', (t) => shoot(t, '42-gate-map', theme: 'light', after: () async {
    final a = offline.airport('CDG')!, m = world.airMap('LFPG', () {})!;
    final g = findGates(m, 'K41').first, h = findGates(m, 'M28').first;
    showGround(a, [MapPin(g.$2, 'Gate ${g.$1}', Icons.flight_land_rounded), MapPin(h.$2, 'Gate ${h.$1}', Icons.flight_takeoff_rounded)]);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
  }));
  testWidgets('change', (t) => shoot(t, '43-change', page: const ConnectionScreen('BAW304 2026-12-28', 'MEA210 2026-12-28')));
  testWidgets('trips with a change', (t) => shoot(t, '44-trips-change', page: const TripsScreen()));
  testWidgets('on board', (t) async {
    // Two hours after the take-off of a flight to Beirut.
    final z = DateTime.now().toUtc().subtract(const Duration(minutes: 135));
    String p(int n) => '$n'.padLeft(2, '0');
    await shoot(t, '45-onboard', size: const Size(390, 2100), theme: 'colour', page: OnboardScreen(
        trip: Trip('MEA202', '${z.year}-${p(z.month)}-${p(z.day)}', '${p(z.hour)}:${p(z.minute)}', '', 'EGLL', 'OLBA')));
  });
  testWidgets('history', (t) => shoot(t, '46-history', at: 3, before: () => pastTrips.value = true, size: const Size(390, 1300)));
  String p2(int n) => '$n'.padLeft(2, '0');
  Trip soon(Duration d, {String gate = '', String seat = '14A', String who = ''}) {
    final z = DateTime.now().toUtc().add(d);
    return Trip('MEA202', '${z.year}-${p2(z.month)}-${p2(z.day)}', '${p2(z.hour)}:${p2(z.minute)}', '', 'EGLL', 'OLBA', gate: gate, seat: seat, who: who, home: 45);
  }
  int ago(int m) => DateTime.now().millisecondsSinceEpoch ~/ 1000 - m * 60;
  Trip late(int m) => soon(Duration(minutes: -m), gate: 'B36');
  for (final (n, f) in <(String, Trip Function())>[
    ('ask', () => late(40)), ('waiting', () => late(40).copy(wait: ago(1))), ('air', () => late(150).copy(off: ago(95), gateIn: '7')),
    ('landing', () => late(320).copy(off: ago(300), due: ago(2))), ('landed', () => late(320).copy(off: ago(300), landed: ago(4))),
  ]) {
    testWidgets('fly $n on board', (t) => shoot(t, '47-$n-onboard', size: const Size(390, 1500), page: OnboardScreen(trip: f()), before: () => store.trips = [f()]));
    testWidgets('fly $n favourites', (t) => shoot(t, '47-$n-fav', at: 2, size: const Size(390, 1500), before: () => store.trips = [f(), f().copy(who: 'Anna'), soon(const Duration(hours: -1), who: 'Mum')]));
    testWidgets('fly $n map', (t) => shoot(t, '47-$n-map', zoom: 4.4, at0: const LatLon(42, 18), before: () => store.trips = [f()]));
    testWidgets('fly $n trip', (t) async { final x = f(); await shoot(t, '47-$n-trip', page: TimelineScreen(x.key), before: () => store.trips = [x]); });
    testWidgets('fly $n trips', (t) => shoot(t, '47-$n-trips', at: 3, before: () => store.trips = [f(), f().copy(who: 'Anna'), soon(const Duration(hours: 60))]));
    testWidgets('fly $n home', (t) => shoot(t, '47-$n-home', at: 4, size: const Size(390, 1100), before: () => store.trips = [f()]));
  }
  testWidgets('fly timeline waiting', (t) => shoot(t, '47-line-ask', size: const Size(390, 1500), page: Builder(builder: (_) => TimelineScreen(store.trips.first.key)), before: () => store.trips = [late(40)]));
  testWidgets('fly timeline air', (t) => shoot(t, '47-line-air', size: const Size(390, 1500), page: Builder(builder: (_) => TimelineScreen(store.trips.first.key)), before: () => store.trips = [late(150).copy(off: ago(95))]));
  for (final (n, th, g, z) in const [('open', 'dark', false, 4.2), ('globe', 'light', true, 2.6)]) {
    testWidgets('fly way $n', (t) => shoot(t, '48-way-$n', theme: th, zoom: z, at0: const LatLon(46, 14), before: () {
          final f = late(170).copy(off: ago(150)), a = offline.airport(f.from)!, b = offline.airport(f.to)!, l = greatCircle(a.at, b.at, steps: 100);
          store.trips = [f];
          store.strip = true;
          store.globe = g;
          store.ways = {f.key: [for (final (i, x) in const [(5, 140), (8, 135), (11, 128), (14, 122), (17, 115), (38, 75), (41, 68), (44, 61), (47, 55)]) if (unproject(l[i]) case final p) [p.lat + (i > 30 ? 2.4 : 1.2), p.lon, ago(x)]]};
        }));
  }
  testWidgets('fly way later', (t) => shoot(t, '48-way-later', zoom: 4, at0: const LatLon(46, 14), before: () {
        final f = late(400).copy(off: ago(380), landed: ago(100)), l = greatCircle(offline.airport(f.from)!.at, offline.airport(f.to)!.at, steps: 100);
        store.trips = [f];
        store.ways = {f.key: [for (var i = 5; i < 96; i += 3) if (i < 30 || i > 55) if (unproject(l[i]) case final p) [p.lat + 1.5, p.lon, ago(370 - i * 3)]]};
      }, after: () async { ReplayCard.still = true; MyWay.show(store.trips.first); Replay.on!.part = .62; await t.pump(); await t.pump(const Duration(milliseconds: 400)); }));
  testWidgets('fly wake', (t) => shoot(t, '48-wake', at: 4, size: const Size(390, 1100), before: () => store.trips = [late(150).copy(off: ago(95), wake: 60)], after: () async {
        TakeOffCard.open.value = true;
        await t.pump();
        await t.pump(const Duration(milliseconds: 300));
      }));
  testWidgets('fly wake ask', (t) => shoot(t, '48-wake-ask', at: 4, before: () => store.trips = [late(150).copy(off: ago(95))], after: () async {
        unawaited(askWake(t.element(find.byType(Scaffold).first), store.trips.first));
        await t.pump();
        await t.pump(const Duration(milliseconds: 500));
      }));
  testWidgets('fly dot', (t) => shoot(t, '48-dot', zoom: 12, at0: const LatLon(37.976, 23.73), before: () {
        meButton = true;
        MyFix.set(const Here(LatLon(37.976, 23.73)), [37.976, 23.73, 0, 0, 0, 1, 250]);
      }));
  testWidgets('fly map at the gate', (t) => shoot(t, '47-map-gate', zoom: 8, at0: const LatLon(51.3, .2), before: () => store.trips = [late(40)]));
  testWidgets('fly map estimate', (t) => shoot(t, '47-map-air', zoom: 4.6, theme: 'light', at0: const LatLon(46, 14), before: () => store.trips = [late(150).copy(off: ago(95))]));
  testWidgets('trips cancelled', (t) => shoot(t, 'g4-cancelled', at: 3, before: () => store.called = [soon(const Duration(hours: 30)), soon(const Duration(hours: 30), who: 'Mum')]));
  testWidgets('home, no trip', (t) => shoot(t, '50-home', at: 4, size: const Size(390, 1250), before: () => store.trips = []));
  testWidgets('home, tomorrow', (t) => shoot(t, '51-home-soon', at: 4, theme: 'royal', size: const Size(390, 1000), before: () => store.trips = [soon(const Duration(hours: 20))]));
  testWidgets('home, at the airport', (t) => shoot(t, '52-home-airport', at: 4, theme: 'light', size: const Size(390, 1000), before: () => store.trips = [soon(const Duration(minutes: 95), gate: 'B36')]));
  testWidgets('home, in the air', (t) => shoot(t, '53-home-air', at: 4, theme: 'midnight', size: const Size(390, 1000), before: () => store.trips = [soon(const Duration(hours: -2)).copy(off: ago(100))]));
  void busySky() => live.ingest(jsonEncode({'ac': [
        for (final (i, x) in const [('MEA202', 'A21N', 40.0, 14.0, 210.0, 9000), ('SIA317', 'A388', 62.0, 32.0, 300.0, 36000), ('BAW304', 'A320', 25.0, 22.0, 90.0, 16000),
              ('UAE1', 'B77W', 48.0, 55.0, 130.0, 38000), ('N123AB', 'C172', 33.0, 9.0, 20.0, 4000), ('DLH4', 'B748', 71.0, 48.0, 250.0, 34000)].indexed)
          if (destination(const LatLon(33.89, 35.5), x.$3, x.$4) case final p)
            {'hex': 'ab000$i', 'flight': x.$1, 't': x.$2, 'lat': p.lat, 'lon': p.lon, 'track': x.$5, 'gs': 420, 'alt_baro': x.$6, 'category': 'A3', 'seen_pos': 0}
      ]}));
  for (final (n, h) in const [('day', 10), ('dusk', 15), ('night', 20)]) {
    testWidgets('sky by $n', (t) => shoot(t, '90-sky-$n', before: busySky,
        page: SkyScreen(from: const LatLon(33.89, 35.5), when: DateTime.utc(2026, 12, 24, h, 5))));
  }
  testWidgets('sky to Jerusalem', (t) => shoot(t, '90-sky-south', before: busySky,
      page: SkyScreen(from: const LatLon(33.89, 35.5), when: DateTime.utc(2026, 12, 24, 19, 5), toward: 176)));
  testWidgets('sky away from Jerusalem', (t) => shoot(t, '90-sky-north', before: () { busySky(); store.skyPlaces = {'athos', 'city', 'sinai'}; },
      page: SkyScreen(from: const LatLon(45.5, -73.6), when: DateTime.utc(2026, 12, 24, 17, 5), toward: 300)));
  testWidgets('sky towards Jerusalem from Montreal', (t) => shoot(t, '90-sky-far', before: busySky,
      page: SkyScreen(from: const LatLon(45.5, -73.6), when: DateTime.utc(2026, 12, 24, 17, 5), toward: 55)));
  testWidgets('places of the sky view', (t) => shoot(t, '90-sky-places', before: busySky,
      page: SkyScreen(from: const LatLon(45.5, -73.6), when: DateTime.utc(2026, 12, 24, 17, 5)), after: () async {
    await t.tap(find.byIcon(Icons.church_outlined));
    await t.pump(); await t.pump(const Duration(seconds: 1));
  }));
  testWidgets('the sky is not called empty before an answer came', (t) async {
    store.language = 'en';
    store.skyPlaces = {};
    live.planes.clear();
    await t.pumpWidget(MaterialApp(navigatorKey: nav, home: const SkyScreen(from: LatLon(45.5, -73.6))));
    await t.pump(const Duration(seconds: 3));
    expect(find.text('No plane in your sky right now'), findsNothing);
    expect(find.text('Looking for planes'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
    expect(live.hold, false);
  });
  testWidgets('sky to the moon', (t) => shoot(t, '90-sky-moon', before: busySky,
      page: SkyScreen(from: const LatLon(33.89, 35.5), when: DateTime.utc(2026, 12, 24, 17, 0), toward: 80)));
  testWidgets('sky wide', (t) => shoot(t, '91-sky-wide', before: busySky, size: const Size(1100, 700),
      page: SkyScreen(from: const LatLon(33.89, 35.5), when: DateTime.utc(2026, 12, 24, 14, 50))));
  testWidgets('names on a ticket', (t) => shoot(t, '92-names', size: const Size(390, 1900),
      before: () => store.people = [...store.people, const Traveller('MJ', 'friend')],
      page: TicketScreen(files: [Uint8List.fromList(utf8.encode('Passengers\nGeorge Haddad\nMaya Haddad\nMarcus John\nFlight ME 202 28 Dec 2026 London LHR to Beirut BEY Departure 13:45 Arrival 20:35'))]),
      after: () async { await t.runAsync(() => Future<void>.delayed(const Duration(seconds: 2))); await t.pump(); }));
  testWidgets('the year is asked for', (t) => shoot(t, '92-year', size: const Size(390, 900),
      page: TicketScreen(files: [for (var i = 0; i < 3; i++) Uint8List.fromList(utf8.encode('Passenger George Haddad Flight ME 202 28 Dec London LHR to Beirut BEY Departure 13:45 Arrival 20:35'))]),
      after: () async { await t.runAsync(() => Future<void>.delayed(const Duration(seconds: 2))); await t.pump(); }));
  testWidgets('timeline', (t) => shoot(t, '44-timeline', page: const TimelineScreen('BAW304 2026-12-28'), size: const Size(390, 1750)));
  testWidgets('ticket', (t) => shoot(t, '54-ticket', page: const TicketScreen()));
  testWidgets('passport', (t) => shoot(t, '55-passport', page: const PassportScreen()));
  testWidgets('stamps', (t) => shoot(t, '56-stamps', page: const PassportScreen(), before: () => store.visited = {'Mount Athos', 'Balamand'}, after: () async {
    await t.drag(find.byType(PageView), const Offset(-300, 0));
    await t.pump(); await t.pump(const Duration(seconds: 1));
    await t.drag(find.byType(PageView), const Offset(-300, 0));
    await t.pump(); await t.pump(const Duration(seconds: 1));
  }));
  testWidgets('holy stamps', (t) => shoot(t, '57-holy-stamps', page: const PassportScreen(), before: () => store.visited = {'Mount Athos', 'Balamand', 'Patmos, Cave of the Apocalypse'}, after: () async {
    for (var i = 0; i < 3; i++) {
      await t.drag(find.byType(PageView), const Offset(-300, 0));
      await t.pump(); await t.pump(const Duration(seconds: 1));
    }
  }));
  testWidgets('story', (t) => shoot(t, '58-story', page: const StoryScreen(''), size: const Size(390, 1000)));
  testWidgets('royal', (t) => shoot(t, '60-royal', theme: 'royal', zoom: 4.6, at0: const LatLon(42, 18)));
  testWidgets('midnight', (t) => shoot(t, '61-midnight', theme: 'midnight', zoom: 4.6, at0: const LatLon(42, 18)));
  testWidgets('pilgrim map', (t) => shoot(t, '62-pilgrim-map', theme: 'colour', zoom: 6.6, at0: const LatLon(39.2, 24.5), before: () => store.layers.add('pilgrim')));
  testWidgets('saint paul', (t) => shoot(t, '63-paul', theme: 'royal', after: () async {
    showWay(pilgrim.ways[1]);
    await t.pump(); await t.pump(const Duration(seconds: 1));
  }));
  testWidgets('catholic map', (t) => shoot(t, '66-catholic-map', theme: 'colour', zoom: 5.4, at0: const LatLon(44.5, 3.5), before: () => store.layers.addAll(['catholic', 'pilgrim'])));
  testWidgets('catholic map dark', (t) => shoot(t, '66-catholic-lebanon', zoom: 8.6, at0: const LatLon(34.05, 35.7), before: () => store.layers.addAll(['catholic', 'pilgrim'])));
  testWidgets('catholic way', (t) => shoot(t, '66-catholic-way', after: () async {
    showWay(pilgrim.walks.single);
    await t.pump(); await t.pump(const Duration(seconds: 1));
  }));
  testWidgets('catholic list', (t) => shoot(t, '66-catholic-list', size: const Size(390, 6000), page: const PilgrimScreen(), before: () { store.layers.add('catholic'); store.holy = {'council'}; }));
  testWidgets('catholic place', (t) => shoot(t, '66-catholic-place', page: HolyScreen(pilgrim.catholic[1])));
  testWidgets('catholic look', (t) => shoot(t, '66-catholic-look', page: const LookScreen()));
  testWidgets('pilgrim list', (t) => shoot(t, '64-pilgrim', page: const PilgrimScreen(), size: const Size(390, 1500)));
  testWidgets('pilgrim mixed', (t) => shoot(t, '64-pilgrim-mixed', page: const PilgrimScreen(), size: const Size(390, 5200), after: () async {
    store.holy = {};
    for (final k in ['monastery', 'council']) {
      await t.tap(find.text(Holy.kinds[k]!).first);
      await t.pump(const Duration(milliseconds: 300));
    }
    expect(store.holy, {'monastery', 'council'});
  }));
  testWidgets('pilgrim walk', (t) => shoot(t, '64-walk', after: () async {
    showWay(pilgrim.paths.last);
    await t.pump(); await t.pump(const Duration(seconds: 1));
  }));
  testWidgets('pilgrim walk Athos', (t) => shoot(t, '64-walk-athos', theme: 'colour', after: () async {
    showWay(pilgrim.paths[1]);
    await t.pump(); await t.pump(const Duration(seconds: 1));
  }));
  testWidgets('pilgrim walk Jerusalem', (t) => shoot(t, '64-walk-jerusalem', theme: 'light', after: () async {
    showWay(pilgrim.paths[4]);
    await t.pump(); await t.pump(const Duration(seconds: 1));
  }));
  testWidgets('pilgrim feasts at home', (t) => shoot(t, '64-feasts-home', at: 4, size: const Size(390, 1700), before: () {
    // A trip to where the next feast of the list is kept.
    final (f, d) = Feast.coming(pilgrim.places.where((h) => h.name.startsWith('Tinos') || h.name.startsWith('Aegina') || h.name.startsWith('River')), DateTime.now()).first;
    final a = f.place.name.startsWith('River') ? 'OJAI' : 'LGAV', c = d.subtract(const Duration(days: 2));
    store.trips = [Trip('MEA300', '${c.year}-${p2(c.month)}-${p2(c.day)}', '10:00', '11:30', 'OLBA', a)];
  }));
  testWidgets('receiver page', (t) => shoot(t, '64-receiver', page: const ReceiverScreen(), size: const Size(390, 1500)));
  testWidgets('door button', (t) async {
    final a = offline.airport('LFPG')!;
    store.doors = {};
    Widget p() => Scaffold(body: ListView(padding: const EdgeInsets.all(20), children: [DoorButton(a, now: true), const SizedBox(height: 30), DoorButton(a)]));
    Future<void> load() async {
      for (var i = 0; i < 5; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
        await t.pump();
      }
    }
    await shoot(t, '64-door-ask', page: p(), size: const Size(390, 400), after: load);
    await shoot(t, '64-door', page: p(), size: const Size(390, 400), after: load, before: () => store.doors = {a.icao: {'n': 'Hotel Test, 5 Rue Example', 'a': [48.86, 2.34]}});
  });
  testWidgets('holy place', (t) => shoot(t, '65-holy', page: HolyScreen(pilgrim.places.firstWhere((h) => h.name.startsWith('Ephesus')))));
  testWidgets('credits', (t) => shoot(t, '47-credits', page: const CreditsScreen()));
  testWidgets('credits in Arabic', (t) => shoot(t, '47-credits-ar', page: const CreditsScreen(), before: () => store.language = 'ar'));
  testWidgets('credits in German', (t) => shoot(t, '47-credits-de', page: const CreditsScreen(), before: () => store.language = 'de'));
  testWidgets('menu', (t) => shoot(t, '27-menu', at: 5, size: const Size(390, 1500)));
  testWidgets('look', (t) => shoot(t, '28-look', page: const LookScreen(), size: const Size(390, 1350)));
  testWidgets('a new theme reaches every word on the screen', (t) async {
    await shoot(t, '34-theme-change', page: const LookScreen(), size: const Size(390, 1500), after: () async {
      store.change(() => store.theme = 'colour');
      await t.pump();
      await t.pump(const Duration(milliseconds: 400));
      await t.pump(const Duration(milliseconds: 400));
      for (final w in ['Theme', 'On the map', 'Plane colours', 'Dark']) {
        expect(t.widget<Text>(find.text(w).last).style!.color, Pal.colour.ink, reason: w);
      }
    });
  });
  testWidgets('trips', (t) => shoot(t, '29-trips', page: const TripsScreen()));
  testWidgets('trip', (t) => shoot(t, '30-trip-edit', page: TripEdit(trip: store.trips.isEmpty ? null : store.trips.first)));
  testWidgets('route', (t) => shoot(t, '31-route', page: RouteScreen(from: offline.airport('LHR'), to: offline.airport('BEY'))));
  testWidgets('devices', (t) => shoot(t, '33-devices', page: const DevicesScreen()));
  testWidgets('planes', (t) => shoot(t, '32-planes', page: const PlanesScreen()));
  testWidgets('shapes', (t) => shoot(t, '11-shapes', page: const ShapesScreen()));
  testWidgets('computer', (t) => shoot(t, '12-computer', size: const Size(1280, 800), pick: true));
  testWidgets('small phone, large text', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await shoot(t, '13-large-text', size: const Size(360, 720), pick: true);
  });
  testWidgets('which airport', (t) => shoot(t, '75-which', page: const PickAirport('Which airport?', gates: true)));
  testWidgets('people', (t) => shoot(t, '70-people', page: const PeopleScreen()));
  testWidgets('share', (t) => shoot(t, '71-share', page: const ShareTrips([Trip('MEA210', '2026-12-28', '12:05', '17:30', 'LFPG', 'OLBA', seat: '14A', ref: 'K7XQ2M')]), size: const Size(390, 1000)));
  testWidgets('seats', (t) => shoot(t, '72-seats', page: const SeatScreen(type: 'A21N', callsign: 'MEA202'), size: const Size(390, 2050)));
  testWidgets('doubles', (t) => shoot(t, '78-doubles', page: const Scaffold(body: SingleChildScrollView(padding: EdgeInsets.all(20), child: ClashCard([
        Trip('MEA202', '2025-09-05', '13:45', '20:35', 'EGLL', 'OLBA'), Trip('', '2025-09-05', '', '', 'EGLL', 'OLBA'),
        Trip('BAW304', '2025-09-12', '08:00', '10:20', 'EGLL', 'LFPG'), Trip('MEA210', '2025-09-12', '09:05', '14:30', 'LFPG', 'OLBA')])))));
  testWidgets('a picture explained', (t) => shoot(t, '80-spot', page: Builder(builder: (_) => Scaffold(body: ListView(padding: const EdgeInsets.only(top: 30), children: [
        for (final n in ['Syria', 'China', 'Ghana']) SpotCard(world.emblems.firstWhere((s) => s.name == n)), SpotCard(world.landmarks[24])]))), size: const Size(390, 1300)));
  testWidgets('facts', (t) => shoot(t, '81-facts', page: const CoolFacts(), size: const Size(390, 1500)));
  testWidgets('pin', (t) => shoot(t, '82-pin', page: Scaffold(body: Center(child: PinPad('Type your PIN', (_) async {}, finger: () {})))));
  testWidgets('on board, somebody else', (t) => shoot(t, '83-other', page: Builder(builder: (_) => OnboardScreen(plane: live.planes.values.firstWhere((a) => a.callsign == 'AFR1204'))), size: const Size(390, 2400)));
  testWidgets('large map', (t) => shoot(t, '84-big', page: BigMap(MapCamera(const LatLon(41, 14), 5.2), 'My history')));
  testWidgets('a step explained', (t) => shoot(t, '85-way', page: Scaffold(body: ListView(padding: const EdgeInsets.all(20), children: const [
        WayLine('pack'), WayLine('port'), WayLine('board'), WayLine('off'), WayLine('up'), PrayFor()]))));
  testWidgets('chooser', (t) => shoot(t, '86-lock', page: Scaffold(body: ListView(padding: const EdgeInsets.all(20), children: const [LockSettings()]))));
  testWidgets('seats, wide', (t) => shoot(t, '76-seats', page: const SeatScreen(type: 'B77W', callsign: 'ACA850'), size: const Size(390, 2700)));
  testWidgets('seats, usual', (t) => shoot(t, '77-seats', page: const SeatScreen(), size: const Size(390, 2300)));
  testWidgets('journey, on the way', (t) => shoot(t, '48-way', page: const TimelineScreen('BAW304 2026-12-28'), size: const Size(390, 1500), after: () async {
    expect(find.text('Get Ready'), findsNothing);
    await t.pump(); await t.pump(const Duration(seconds: 1));
  }));
  const town = Town('Jounieh', 'LB', LatLon(33.98, 35.62), []);
  Future<void> art(WidgetTester t) async => t.runAsync(Art.load);
  testWidgets('games', (t) async { await art(t); await shoot(t, '90-games', page: const GamesScreen(), size: const Size(390, 900)); });
  testWidgets('games all', (t) async { await art(t); await shoot(t, '90-games-all', page: const GamesScreen(), size: const Size(390, 2300)); });
  testWidgets('tower list', (t) => shoot(t, '92-towers', page: const TowerScreen(), size: const Size(390, 1150)));
  for (final (n, l) in const [('eight', (Needle.unsure, false)), ('metal', (Needle.wrong, true)), ('good', (Needle.good, false))]) {
    testWidgets('compass $n', (t) => shoot(t, '90-compass-$n', before: busySky, theme: n == 'metal' ? 'light' : 'dark',
        page: SkyScreen(from: const LatLon(33.89, 35.5), when: DateTime.utc(2026, 12, 24, 10, 5), lamp: l)));
  }
  for (final (n, p, track, side, h, clouds, high) in const [
    ('lebanon', LatLon(33.7, 34.9), 10.0, Side.right, 10, .15, 6500.0), ('alps', LatLon(45.6, 7.0), 100.0, Side.left, 11, .3, 10600.0),
    ('athens-dusk', LatLon(37.3, 23.6), 60.0, Side.left, 15, .1, 8000.0), ('paris-night', LatLon(48.2, 2.6), 280.0, Side.right, 21, .1, 9000.0),
    ('cairo', LatLon(29.4, 30.7), 80.0, Side.left, 9, .0, 9500.0), ('low', LatLon(43.55, 7.3), 250.0, Side.right, 12, .3, 1500.0), ('grey', LatLon(51.0, 4.0), 90.0, Side.left, 12, .95, 10000.0),
  ]) {
    testWidgets('window $n', (t) => shoot(t, '45-window-$n', page: Scaffold(backgroundColor: Colors.black, body: Center(child: SizedBox(height: 420,
        child: WindowView(Here(p, altM: high, kmh: 0, track: track), side, clouds: clouds, wing: n != 'low', when: DateTime.utc(2026, 12, 24, h)))))));
  }
  for (final (k, side, h) in const [('A20N', Side.left, 11), ('B738', Side.right, 11), ('B38M', Side.right, 15), ('B789', Side.left, 11), ('A388', Side.right, 11), ('A359', Side.right, 11), ('B744', Side.left, 11), ('AT76', Side.right, 11), ('A320', Side.right, 11), ('A333', Side.right, 21), ('CRJ9', Side.right, 11)]) {
    testWidgets('wing $k', (t) => shoot(t, '45-wing-$k', page: Scaffold(backgroundColor: Colors.black, body: Center(child: SizedBox(height: 420,
        child: WindowView(Here(const LatLon(45.2, 11.0), altM: 9500, kmh: 0, track: 100), side, clouds: .15, shape: wingOf(k), when: DateTime.utc(2026, 12, 24, h)))))));
  }
  for (final (n, k, side, h, look) in const [
    ('right', 'EC35', Side.right, 11, (0, 0)), ('left', 'EC35', Side.left, 11, (0, 0)), ('night', 'EC35', Side.right, 21, (0, 0)), ('down', 'R44', Side.right, 11, (0, -30)),
    ('wheel', 'S92', Side.left, 11, (0, -30)), ('ahead', 'EC35', Side.ahead, 11, (0, 0)), ('ahead-down', 'EC35', Side.ahead, 11, (0, -30)), ('ahead-left', 'R44', Side.ahead, 11, (-40, 0)), ('ahead-night', 'S92', Side.ahead, 21, (0, 0)),
  ]) {
    testWidgets('heli $n', (t) => shoot(t, '45-heli-$n', page: Scaffold(backgroundColor: Colors.black, body: Center(child: SizedBox(height: 420,
        child: WindowView(Here(const LatLon(45.2, 7.4), altM: 2600, kmh: 0, track: 100), side, clouds: .15, look: (look.$1.toDouble(), look.$2.toDouble()), rotor: rotorOf(k), wheels: wheeled.contains(k), pit: cockpitOf(k, heli: true), when: DateTime.utc(2026, 12, 24, h)))))));
  }
  testWidgets('heli wide', (t) => shoot(t, '45-heli-wide', size: const Size(1100, 640), page: Scaffold(backgroundColor: Colors.black, body: Center(child: SizedBox(height: 460, width: 760,
      child: WindowView(const Here(LatLon(45.2, 7.4), altM: 2600, kmh: 0, track: 100), Side.ahead, clouds: .15, rotor: rotorOf('EC35'), pit: cockpitOf('EC35', heli: true), when: DateTime.utc(2026, 12, 24, 11)))))));
  for (final k in const ['C172', 'SR22', 'PA34', 'BE20']) {
    testWidgets('small wing $k', (t) => shoot(t, '45-small-$k', page: Scaffold(backgroundColor: Colors.black, body: Center(child: SizedBox(height: 420,
        child: WindowView(const Here(LatLon(45.2, 11.0), altM: 2500, kmh: 0, track: 100), Side.right, clouds: .15, shape: wingOf(k, desc: const {'PA34': 'L2P', 'BE20': 'L2T'}[k] ?? ''), when: DateTime.utc(2026, 12, 24, 11)))))));
  }
  for (final (n, p, track, h) in const [('day', LatLon(44.4, 8.2), 20.0, 11), ('dusk', LatLon(38.6, 22.0), 130.0, 15), ('night', LatLon(48.0, 1.0), 40.0, 21)]) {
    testWidgets('cockpit $n', (t) => shoot(t, '45-cockpit-$n', page: Scaffold(backgroundColor: Colors.black, body: Center(child: SizedBox(height: 420,
        child: WindowView(Here(p, altM: 9500, kmh: 0, track: track), Side.ahead, clouds: .15, goal: offline.airport('BEY'), when: DateTime.utc(2026, 12, 24, h)))))));
  }
  // Coming in to land: how far before the runway, how high, and at which hour.
  for (final (n, icao, end, km, high, h, side) in const [
    ('far', 'OLBA', '17', 18.0, 950.0, 11, Side.ahead), ('near', 'OLBA', '17', 5.0, 265.0, 11, Side.ahead), ('last', 'OLBA', '17', .7, 45.0, 11, Side.ahead),
    ('night', 'OLBA', '17', 5.0, 265.0, 21, Side.ahead), ('night-far', 'LGAV', '03R', 18.0, 1040.0, 21, Side.ahead), ('low', 'EGLL', '27L', 6.0, 200.0, 12, Side.ahead),
    ('side', 'LGAV', '03R', -1.5, 700.0, 11, Side.left),
  ]) {
    testWidgets('landing $n', (t) {
      final port = offline.airport(icao)!, w = port.runways.firstWhere((r) => r.a == end || r.b == end), from = w.a == end ? w.from! : w.to!, to = w.a == end ? w.to! : w.from!, way = bearing(from, to);
      var at = destination(from, (way + 180) % 360, km);
      if (side == Side.left) at = destination(at, (way + 90) % 360, 3);
      return shoot(t, '48-landing-$n', page: Scaffold(backgroundColor: Colors.black, body: Center(child: SizedBox(height: 420,
          child: WindowView(Here(at, altM: high + port.elevM, kmh: 0, track: way), side, clouds: .1, pit: cockpitOf('A20N'), goal: port, when: DateTime.utc(2026, 12, 24, h))))));
    });
  }
  testWidgets('landing wide', (t) {
    final w = offline.airport('OLBA')!.runways.firstWhere((r) => r.a == '17');
    return shoot(t, '48-landing-wide', size: const Size(1100, 640), page: Scaffold(backgroundColor: Colors.black, body: Center(child: SizedBox(height: 460, width: 760,
        child: WindowView(Here(destination(w.from!, (bearing(w.from!, w.to!) + 180) % 360, 4), altM: 235, kmh: 0, track: bearing(w.from!, w.to!)), Side.ahead, clouds: .1, pit: cockpitOf('B738'), goal: offline.airport('OLBA'), when: DateTime.utc(2026, 12, 24, 15))))));
  });
  for (final k in const ['A20N', 'B738', 'B789', 'A359', 'A388', 'E190', 'B763', 'B733', 'AT76', 'C172', 'B38M', 'CRJ9']) {
    testWidgets('pit $k', (t) => shoot(t, '46-pit-$k', page: Scaffold(backgroundColor: Colors.black, body: Center(child: SizedBox(height: 420,
        child: WindowView(const Here(LatLon(44.4, 8.2), altM: 9500, kmh: 0, track: 20), Side.ahead, clouds: .15, pit: cockpitOf(k), goal: offline.airport('BEY'), when: DateTime.utc(2026, 12, 24, 11)))))));
  }
  for (final k in const ['A20N', 'B744', 'B789', 'E190', 'AT75', 'B763']) {
    testWidgets('pit down $k', (t) => shoot(t, '46-pit-down-$k', page: Scaffold(backgroundColor: Colors.black, body: Center(child: SizedBox(height: 420,
        child: WindowView(const Here(LatLon(44.4, 8.2), altM: 9500, kmh: 0, track: 20), Side.ahead, clouds: .15, look: const (0, -30), pit: cockpitOf(k), goal: offline.airport('BEY'), when: DateTime.utc(2026, 12, 24, 11)))))));
  }
  // Over Athens on 24 December the sun goes down at 15:10 UTC, in the south-west.
  for (final (n, h, m, way) in const [('noon', 10, 20, 180.0), ('before', 14, 20, 230.0), ('sunset', 15, 10, 238.0), ('behind', 15, 10, 58.0), ('after', 15, 50, 238.0), ('night', 18, 30, 90.0), ('dawn', 5, 15, 118.0)]) {
    testWidgets('hour $n', (t) => shoot(t, '47-hour-$n', page: Scaffold(backgroundColor: Colors.black, body: Center(child: SizedBox(height: 420,
        child: WindowView(Here(const LatLon(37.6, 23.2), altM: 9500, kmh: 0, track: way), Side.ahead, clouds: .1, pit: cockpitOf('B738'), when: DateTime.utc(2026, 12, 24, h, m)))))));
  }
  for (final (n, look) in const [('right', (38.0, -4.0)), ('far', (82.0, -6.0)), ('left', (-60.0, -14.0)), ('up', (0.0, 34.0)), ('down', (-12.0, -28.0))]) {
    testWidgets('cockpit look $n', (t) => shoot(t, '45-cockpit-look-$n', page: Scaffold(backgroundColor: Colors.black, body: Center(child: SizedBox(height: 420,
        child: WindowView(const Here(LatLon(44.4, 8.2), altM: 9500, kmh: 0, track: 20), Side.ahead, clouds: .15, look: look, goal: offline.airport('BEY'), when: DateTime.utc(2026, 12, 24, 11)))))));
  }
  for (final (n, side, look) in const [('left', Side.left, (30.0, 0.0)), ('back', Side.left, (-36.0, -8.0)), ('right', Side.right, (24.0, 10.0))]) {
    testWidgets('window look $n', (t) => shoot(t, '45-window-look-$n', page: Scaffold(backgroundColor: Colors.black, body: Center(child: SizedBox(height: 460,
        child: WindowView(const Here(LatLon(44.4, 8.2), altM: 9500, kmh: 0, track: 100), side, clouds: .15, look: look, when: DateTime.utc(2026, 12, 24, 11)))))));
  }
  for (final (n, size, side) in const [('up', Size(390, 844), Side.ahead), ('side', Size(844, 390), Side.ahead), ('window', Size(390, 844), Side.left)]) {
    testWidgets('window whole $n', (t) => shoot(t, '45-window-whole-$n', size: size, page: WholeWindow(ValueNotifier(0),
        view: () => WindowView(const Here(LatLon(44.4, 8.2), altM: 9500, kmh: 0, track: 20), side, whole: true, clouds: .15, goal: offline.airport('BEY'), when: DateTime.utc(2026, 12, 24, 11)),
        side: () => side, turn: (_) {}, words: () => '31,000 ft   460 kt')));
  }
  testWidgets('cockpit wide', (t) => shoot(t, '45-cockpit-wide', size: const Size(1100, 640), page: Scaffold(backgroundColor: Colors.black, body: Center(child: SizedBox(height: 460, width: 760,
      child: WindowView(const Here(LatLon(44.4, 8.2), altM: 9500, kmh: 0, track: 20), Side.ahead, clouds: .15, look: const (22, -3), goal: offline.airport('BEY'), when: DateTime.utc(2026, 12, 24, 11)))))));
  testWidgets('the pilot looks around by finger and by keys', (t) async {
    store.language = 'en';
    await t.pumpWidget(MaterialApp(navigatorKey: nav, home: Scaffold(body: ListView(children: const [
      SizedBox(height: 400, child: WindowView(Here(LatLon(44.4, 8.2), altM: 9500, kmh: 0, track: 20), Side.ahead)), SizedBox(height: 900)
    ]))));
    Future<void> wait(int n) async {
      for (var i = 0; i < n; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    double yaw() => (t.state(find.byType(WindowView)) as dynamic).yaw as double;
    double tilt() => (t.state(find.byType(WindowView)) as dynamic).tilt as double;
    await wait(3);
    await t.timedDrag(find.byType(WindowView), const Offset(-160, 0), const Duration(milliseconds: 600));
    await wait(20);
    expect(yaw(), greaterThan(15));
    // Up and down the page stands still and only the head moves.
    final page = tester0(t), before = tilt();
    await t.timedDrag(find.byType(WindowView), const Offset(0, -140), const Duration(milliseconds: 500));
    await wait(20);
    expect(page.position.pixels, 0);
    expect((tilt() - before).abs(), greaterThan(8));
    await t.sendKeyDownEvent(LogicalKeyboardKey.home);
    await t.sendKeyUpEvent(LogicalKeyboardKey.home);
    await wait(40);
    await t.sendKeyDownEvent(LogicalKeyboardKey.arrowLeft);
    await wait(40);
    await t.sendKeyUpEvent(LogicalKeyboardKey.arrowLeft);
    expect(yaw(), lessThan(-20));
    await t.sendKeyDownEvent(LogicalKeyboardKey.arrowUp);
    await wait(10);
    await t.sendKeyUpEvent(LogicalKeyboardKey.arrowUp);
    expect(tilt(), greaterThan(4));
    await t.sendKeyDownEvent(LogicalKeyboardKey.arrowRight);
    await wait(120);
    await t.sendKeyUpEvent(LogicalKeyboardKey.arrowRight);
    expect(yaw(), 112);
    await t.sendKeyEvent(LogicalKeyboardKey.home);
    await wait(60);
    expect(yaw(), 0);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('the ship turns with its wheel', (t) async {
    await t.runAsync(() => Future.wait([Art.load(), Sea.load()]));
    await t.pumpWidget(MaterialApp(navigatorKey: nav, home: SailScreen(Sea.now!.legs[4])));
    await t.pump(const Duration(milliseconds: 100));
    final g = await t.startGesture(t.getCenter(find.byType(ShipWheel)) + const Offset(0, 70));
    for (var i = 0; i < 40; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(t.widget<ShipWheel>(find.byType(ShipWheel)).at, 2);
    await g.moveBy(const Offset(50, -20));
    await t.pump(const Duration(milliseconds: 50));
    expect(t.widget<ShipWheel>(find.byType(ShipWheel)).at, 1);
    await g.up();
    await t.pump(const Duration(milliseconds: 50));
    expect(t.widget<ShipWheel>(find.byType(ShipWheel)).at, null);
    await t.pumpWidget(const SizedBox());
  });
  for (final (n, p, z) in const [('galapagos', LatLon(-.7, -90.4), 7.0), ('madagascar', LatLon(-19, 46), 5.0), ('reef', LatLon(-18, 146), 5.2), ('lebanon', LatLon(33.5, 36), 6.4), ('usa', LatLon(39, -105), 4.4), ('ecuador', LatLon(-2.5, -80), 5.4), ('canaries', LatLon(28.3, -16), 6.6)]) {
    testWidgets('wonders $n', (t) => shoot(t, '27-wonders-$n', theme: 'colour', zoom: z, at0: p));
  }
  testWidgets('capitals', (t) => shoot(t, '27-capitals', zoom: 5.4, at0: const LatLon(47, 14)));
  testWidgets('tower danger', (t) => shoot(t, '92-tower-danger', page: const TowerPlay(5, still: 55)));
  testWidgets('tower Beirut', (t) => shoot(t, '92-tower-bey', page: const TowerPlay(0, still: 26)));
  testWidgets('tower buttons', (t) => shoot(t, '92-tower-buttons', page: const TowerPlay(0, still: 26), after: () async { await t.tap(find.byIcon(Icons.more_horiz_rounded)); await t.pump(); await t.pump(const Duration(milliseconds: 400)); }));
  testWidgets('tower Athens', (t) => shoot(t, '92-tower-ath', page: const TowerPlay(1, still: 30)));
  testWidgets('tower Cairo', (t) => shoot(t, '92-tower-cai', page: const TowerPlay(2, still: 34)));
  testWidgets('tower Montreal', (t) => shoot(t, '92-tower-yul', page: const TowerPlay(3, still: 34)));
  testWidgets('tower Sydney', (t) => shoot(t, '92-tower-syd', page: const TowerPlay(4, still: 30)));
  testWidgets('tower London', (t) => shoot(t, '92-tower-lhr', page: const TowerPlay(5, still: 30)));
  testWidgets('tower Iceland', (t) => shoot(t, '92-tower-kef', page: const TowerPlay(6, still: 30)));
  testWidgets('tower New York', (t) => shoot(t, '92-tower-jfk', page: const TowerPlay(7, still: 24)));
  testWidgets('tower wide', (t) => shoot(t, '92-tower-wide', page: const TowerPlay(1, still: 30), size: const Size(1100, 640)));
  testWidgets('a tap opens an airfield, a finger leads a plane, and pause holds it', (t) async {
    store.language = 'en';
    store.games.remove('tower');
    await t.binding.setSurfaceSize(const Size(420, 900));
    await t.pumpWidget(MaterialApp(navigatorKey: nav, home: const TowerScreen()));
    await t.pump(const Duration(seconds: 1));
    await t.tap(find.text('Athens'));
    await t.pump(const Duration(seconds: 1));
    expect(find.byType(TowerPlay), findsNothing);
    await t.tap(find.text('Beirut'));
    for (var i = 0; i < 90; i++) {
      await t.pump(const Duration(milliseconds: 50));
    }
    expect(find.byType(TowerPlay), findsOneWidget);
    expect(find.text('0/6'), findsOneWidget);
    // Nothing lies in the way until the corner is touched, and it leaves again.
    expect(find.byIcon(Icons.pause_rounded), findsNothing);
    await t.tap(find.byIcon(Icons.more_horiz_rounded));
    await t.pump();
    expect(find.byIcon(Icons.pause_rounded), findsOneWidget);
    for (var i = 0; i < 11; i++) {
      await t.pump(const Duration(milliseconds: 500));
    }
    expect(find.byIcon(Icons.pause_rounded), findsNothing);
    await t.tap(find.byIcon(Icons.more_horiz_rounded));
    await t.pump();
    await t.tap(find.byIcon(Icons.pause_rounded));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Go on'), findsOneWidget);
    await t.tap(find.text('Go on'));
    await t.pump(const Duration(seconds: 1));
    expect(find.text('Go on'), findsNothing);
    await t.binding.setSurfaceSize(null);
  });
  testWidgets('tower won', (t) => shoot(t, '92-tower-end', page: const TowerPlay(2, still: 700)));
  testWidgets('chess', (t) async { await art(t); await shoot(t, '93-chess', page: ChessScreen(moves: 'e2e4 e7e5 g1f3 b8c6 f1c4 g8f6 f3g5 d7d5 e4d5 f6d5 g5f7 e8f7 d1f3 f7e6'.split(' '))); });
  testWidgets('road, allowed?', (t) => shoot(t, '94-road-ask', page: const RoadScreen('MEA202 2026-12-29 Mum'), size: const Size(390, 900)));
  for (final (n, at, close, names, l) in [
    ('beirut', const LatLon(33.893, 35.503), true, 'app', 'en'), ('beirut-far', const LatLon(33.893, 35.503), false, 'app', 'fr'),
    ('beirut-ar', const LatLon(33.893, 35.503), true, 'app', 'ar'), ('athens', const LatLon(37.975, 23.735), true, 'app', 'en'),
    ('athens-local', const LatLon(37.975, 23.735), true, 'local', 'en'),
  ]) {
    testWidgets('street map $n', (t) => shoot(t, '94-street-$n', size: const Size(390, 844),
        before: () { store.roads = true; store.mapNames = names; store.language = l; Streets.pretend = _block; },
        page: Builder(builder: (_) => StreetScreen(at, offline.airport('BEY')!, close: close, known: (31, 18.4))),
        after: () async { await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300))); await t.pump(); await t.pump(); }));
  }
  testWidgets('street map, close', (t) => shoot(t, '94-street-close', size: const Size(390, 844), before: () { store.roads = true; Streets.pretend = _block; },
      page: Scaffold(body: StreetMap(start: const LatLon(33.893, 35.503), zoom: 15.6, onMove: (_, __) {}, blur: (p) => p)),
      after: () async { await t.pump(); await t.pump(); }));
  testWidgets('road before', (t) => shoot(t, '94-road-map', page: const RoadScreen('MEA202 2026-12-29 Mum', town: town), size: const Size(390, 1250), before: () { store.roads = true; store.streets = true; }));
  testWidgets('road', (t) => shoot(t, '94-road', page: const RoadScreen('MEA202 2026-12-29 Mum', town: town), size: const Size(390, 1150), before: () => store.roads = true));
  testWidgets('new version', (t) async {
    addTearDown(() => updater.version = null);
    await shoot(t, '95-update', at: 4, size: const Size(390, 1500), before: () => updater.version = '0.11.0');
  });
  Future<void> seaArt(WidgetTester t) async => t.runAsync(() => Future.wait([Art.load(), Sea.load()]));
  void crowd() {
    final all = offline.airports.where((a) => a.size == 3).toList(), r = math.Random(8), l = <Map<String, dynamic>>[];
    const types = ['A320', 'B738', 'A20N', 'A21N', 'B77W', 'A359', 'B789', 'E195', 'BCS3', 'AT76', 'A388', 'B763'];
    const lines = ['AEE', 'DLH', 'AFR', 'BAW', 'KLM', 'SWR', 'UAE', 'MEA', 'THY', 'RYR', 'EZY', 'ITY', 'IBE', 'AUA', 'LOT', 'QTR'];
    for (var i = 0; l.length < 420 && i < 60000; i++) {
      final a = all[r.nextInt(all.length)], b = all[r.nextInt(all.length)], d = distanceKm(a.at, b.at);
      if (d < 500 || d > 3500 || a.at.lat < 28 || a.at.lat > 62 || a.at.lon < -12 || a.at.lon > 42) continue;
      final g = greatCircle(a.at, b.at, steps: 100), k = 8 + r.nextInt(84), p = unproject(g[k]);
      final dir = (g[k + 1] - g[k]).direction * 57.29578 + 90;
      l.add({'hex': '50${i.toRadixString(16).padLeft(4, '0')}', 'flight': '${lines[r.nextInt(lines.length)]}${100 + r.nextInt(800)}', 't': types[r.nextInt(types.length)], 'r': 'T$i',
        'lat': p.lat, 'lon': p.lon, 'track': (dir + 360) % 360, 'gs': 440, 'alt_baro': 31000 + r.nextInt(8) * 1000, 'category': 'A3', 'seen_pos': 0, 'squawk': '1000'});
    }
    live.ingest(jsonEncode({'ac': l}));
  }
  const wide = Size(1280, 800);
  testWidgets('store map', (t) => shoot(t, '00-store-1-map', size: wide, zoom: 5.35, at0: const LatLon(42, 17), before: crowd));
  testWidgets('store home', (t) => shoot(t, '00-store-2-home', size: wide, at: 4, before: () { crowd(); store.people = const [Traveller('George', 'me', until: '2031-05-01')]; store.trips = [Trip('MEA202', DateTime.now().add(const Duration(days: 9)).toIso8601String().substring(0, 10), '13:45', '20:35', 'EGLL', 'OLBA', gate: 'B32', seat: '14A', home: 45)]; }));
  testWidgets('store sail', (t) async { await seaArt(t); await shoot(t, '00-store-4-sail', size: wide, page: Builder(builder: (_) => SailScreen(Sea.now!.legs[8], at: .62))); });
  testWidgets('store tower', (t) => shoot(t, '00-store-8-tower', size: wide, page: const TowerPlay(4, still: 47)));
  testWidgets('store gate', (t) => shoot(t, '00-store-3-gate', size: wide, zoom: 15.6, theme: 'light', at0: LatLon(offline.airport('CDG')!.lat - .004, offline.airport('CDG')!.lon + .028), after: () async {
    final a = offline.airport('CDG')!, m = world.airMap('LFPG', () {})!;
    final g = findGates(m, 'K41').first, h = findGates(m, 'M28').first;
    showGround(a, [MapPin(g.$2, 'Gate ${g.$1}', Icons.flight_land_rounded), MapPin(h.$2, 'Gate ${h.$1}', Icons.flight_takeoff_rounded)]);
    await t.pump();
    await t.pump(const Duration(seconds: 1));
  }));
  testWidgets('store sky', (t) => shoot(t, '00-store-5-sky', before: busySky, size: wide,
      page: SkyScreen(from: const LatLon(33.89, 35.5), when: DateTime.utc(2026, 12, 24, 14, 50))));
  testWidgets('store way', (t) => shoot(t, '00-store-6-holy', size: wide, theme: 'colour', after: () async {
    showWay(pilgrim.ways[2]);
    await t.pump(); await t.pump(const Duration(seconds: 1));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 600)));
    await t.pump(const Duration(milliseconds: 300));
  }));
  testWidgets('paul', (t) async { await seaArt(t); await shoot(t, '98-paul', page: const PaulScreen(), size: const Size(390, 1500), before: () => store.games['paul'] = {'0': 3, '1': 2, '3': 3, '4': 1}); });
  testWidgets('sail', (t) async { await seaArt(t); await shoot(t, '98-sail', page: Builder(builder: (_) => SailScreen(Sea.now!.legs[4], at: .45))); });
  testWidgets('sail short', (t) async { await seaArt(t); await shoot(t, '98-sail-short', page: Builder(builder: (_) => SailScreen(Sea.now!.legs[17], at: .2))); });
  testWidgets('sail storm', (t) async { await seaArt(t); await shoot(t, '98-sail-storm', page: Builder(builder: (_) => SailScreen(Sea.now!.legs[15], at: .7))); });
  testWidgets('sail end', (t) async { await seaArt(t); await shoot(t, '98-sail-end', page: Builder(builder: (_) => SailScreen(Sea.now!.legs[15], at: 1))); });
  testWidgets('official key', (t) => shoot(t, '99-key', page: const OfficialScreen(), size: const Size(390, 1150)));
  testWidgets('official', (t) async {
    addTearDown(officials.known.clear);
    await shoot(t, '99-official', page: Scaffold(body: ListView(padding: const EdgeInsets.all(20), children: const [OfficialCard(Trip('MEA202', '2026-12-28', '13:45', '20:35', 'EGLL', 'OLBA'))])), size: const Size(390, 420), before: () {
      store.dataKey = 'x';
      officials.known['MEA202 2026-12-28 EGLL'] = Official(DateTime.utc(2026, 12, 28, 14, 20), DateTime.utc(2026, 12, 28, 13, 45), DateTime.utc(2026, 12, 28, 19, 5), DateTime.utc(2026, 12, 28, 18, 35), 'B32', '3', '', '', '1', '4', 'Delayed', DateTime(2026, 12, 28, 11, 5));
    });
  });
  testWidgets('real', (t) => shoot(t, '99-real', page: Scaffold(body: ListView(padding: const EdgeInsets.all(20), children: const [RealApp(signer: realSigner), SizedBox(height: 40), RealApp(signer: 'other')]))));
  testWidgets('real in Arabic', (t) => shoot(t, '99-real-ar', page: Scaffold(body: ListView(padding: const EdgeInsets.all(20), children: const [RealApp(signer: realSigner), SizedBox(height: 40), RealApp(signer: 'other')])), before: () => store.language = 'ar'));
  testWidgets('city credits', (t) => shoot(t, '99-photos', page: const CityCredits()));
  testWidgets('home royal', (t) => shoot(t, '99-home-royal', at: 4, theme: 'royal', before: () => store.trips = [Trip('QTR763', DateTime.now().add(const Duration(days: 5)).toIso8601String().substring(0, 10), '08:35', '14:05', 'OTHH', 'CYUL', ref: 'ABC123')]));
  testWidgets('home one photo', (t) => shoot(t, '99-home-one', at: 4, before: () => store.trips = [Trip('BAW1', DateTime.now().add(const Duration(days: 5)).toIso8601String().substring(0, 10), '08:35', '14:05', 'EGLL', 'EGPD')]));
  testWidgets('trips page', (t) => shoot(t, '74-trips', at: 3));
  Future<(MetroEntry, MetroCity)> metro(WidgetTester t, String n) async => (await t.runAsync(() async {
        final e = (await Metros.list()).firstWhere((x) => x.name == n);
        return (e, await Metros.city(e));
      }))!;
  testWidgets('metro cities', (t) => shoot(t, '76-metros', page: const MetrosScreen(), size: const Size(390, 1100)));
  for (final (n, from, to) in const [('Montreal', LatLon(45.514, -73.683), LatLon(45.597, -73.536)), ('London', LatLon(51.5308, -.1238), LatLon(51.4706, -.4619)), ('Tokyo', LatLon(35.6896, 139.7006), LatLon(35.7100, 139.8107)), ('Paris', LatLon(48.8443, 2.3743), LatLon(49.0097, 2.5479))]) {
    testWidgets('metro $n', (t) async {
      final (e, c) = await metro(t, n);
      await shoot(t, '76-metro-$n', page: MetroScreen(e, ready: c, from: from, to: to, leave: 720), size: const Size(390, 1500));
    });
  }
  const yul = LatLon(45.4706, -73.7408);
  const peel = CitySpot('1200 Rue Peel, Ville-Marie', LatLon(45.4987, -73.5725), kind: 'a');
  const home = CitySpot('Your place', LatLon(45.5850, -73.6400), kind: 'me');
  const stadium = CitySpot('Stade olympique', LatLon(45.5580, -73.5517), kind: 't');
  for (final (n, leave, theme) in const [('day', 720, 'dark'), ('night', 180, 'light')]) {
    testWidgets('way $n', (t) async {
      final (e, c) = await metro(t, 'Montreal');
      await shoot(t, '77-way-$n', theme: theme, page: MetroScreen(e, ready: c, from: yul, goal: peel, leave: leave), size: const Size(390, 1900));
    });
  }
  testWidgets('way home', (t) async {
    final (e, c) = await metro(t, 'Montreal');
    await shoot(t, '77-way-home', page: MetroScreen(e, ready: c, here: home, goal: stadium, leave: 720), size: const Size(390, 2100));
  });
  testWidgets('way pick', (t) async {
    final (e, c) = await metro(t, 'Montreal');
    await t.runAsync(() => Metros.places(e));
    await shoot(t, '77-pick', page: PickMetro(c, 'To', entry: e), size: const Size(390, 1300));
  });
  testWidgets('way pick typed', (t) async {
    final (e, c) = await metro(t, 'Montreal');
    await t.runAsync(() => Metros.places(e));
    await shoot(t, '77-pick-typed', page: PickMetro(c, 'To', entry: e, typed: 'orthodox'), size: const Size(390, 1300));
    await shoot(t, '77-pick-street', page: PickMetro(c, 'To', entry: e, typed: 'sherbrooke'), size: const Size(390, 1300));
  });
  testWidgets('way point', (t) async {
    final (_, c) = await metro(t, 'Montreal');
    await shoot(t, '77-point', page: PointPicker(c));
  });
  testWidgets('way start', (t) => shoot(t, '77-take-me', page: const TakeMe(still: 'The app knows no buses or trains where you are.')));
  testWidgets('way buses', (t) async {
    final (_, c) = await metro(t, 'Montreal');
    await shoot(t, '77-buses', page: BusesScreen(c));
  });
  for (final (n, still, a, b, x, y, size, theme) in const [
    ('bus', 5.0, yul, null, null, peel, Size(390, 844), 'dark'),
    ('bus-light', 3.0, yul, null, null, peel, Size(390, 844), 'light'),
    ('rem', 5.0, LatLon(45.4470, -73.4680), LatLon(45.5005, -73.5690), null, null, Size(390, 844), 'dark'),
    ('exo', 4.0, LatLon(45.6390, -73.8350), LatLon(45.4740, -73.6040), null, null, Size(390, 844), 'dark'),
    ('foot', .9, null, null, home, stadium, Size(390, 844), 'dark'),
    ('arrived', 99.0, null, null, home, stadium, Size(390, 844), 'dark'),
  ]) {
    testWidgets('way film $n', (t) async {
      final (_, c) = await metro(t, 'Montreal');
      await shoot(t, '77-film-$n', theme: theme, page: RidePage(MetroPlan(c, a: a, b: b, fromSpot: x, toSpot: y, leave: 720), start: RideMode.film, still: still), size: size, after: () async {
        for (var i = 0; i < 70; i++) {
          await t.pump(const Duration(milliseconds: 40));
        }
      });
    });
  }
  testWidgets('store trains', (t) async {
    final (_, c) = await metro(t, 'Montreal');
    await shoot(t, '00-store-7-way', theme: 'light', page: RidePage(MetroPlan(c, a: yul, toSpot: stadium, leave: 720), start: RideMode.film, still: 9.5), size: const Size(1600, 1000), after: () async {
      for (var i = 0; i < 70; i++) {
        await t.pump(const Duration(milliseconds: 40));
      }
    });
  });
  testWidgets('window details open in front of a whole screen', (t) async {
    await t.pumpWidget(MaterialApp(home: Navigator(key: nav, onGenerateRoute: (_) => MaterialPageRoute<void>(builder: (_) => const Text('home')))));
    Future<void> rest() async {
      await t.pump();
      await t.pump(const Duration(seconds: 1));
    }

    unawaited(play(const Text('whole screen')));
    await rest();
    go(const Text('details'));
    await rest();
    expect(find.text('details').hitTestable(), findsOneWidget);
    expect(nav.currentState!.canPop(), isFalse);
    t.state<NavigatorState>(find.byType(Navigator).first).pop();
    await rest();
    expect(find.text('whole screen').hitTestable(), findsOneWidget);
    goHome();
    await rest();
    expect(find.text('home').hitTestable(), findsOneWidget);
    go(const Text('details'));
    await rest();
    expect(nav.currentState!.canPop(), isTrue);
    await t.pumpWidget(const SizedBox());
  });
  for (final (n, size) in const [('phone', Size(390, 844)), ('fold', Size(850, 800)), ('fold-tall', Size(790, 880)), ('side', Size(844, 390)), ('small', Size(320, 568)), ('pc', Size(1280, 800))]) {
    testWidgets('table chess $n', (t) async { await art(t); await shoot(t, '95-chess-$n', size: size, page: const ChessScreen(moves: ['e2e4', 'e7e5', 'g1f3', 'b8c6', 'f1b5', 'a7a6', 'b5c6', 'd7c6', 'f3e5', 'd8d4'])); });
    testWidgets('table morris $n', (t) => shoot(t, '95-morris-$n', size: size, page: const MorrisScreen(moves: ['4', '0', '10', '1', '13', '14', '19', '16', '7', '3', 'x3'])));
    testWidgets('table solitaire $n', (t) => shoot(t, '95-cards-$n', size: size, page: SolitaireScreen(still: () {
      final g = Solitaire.deal(3, 11);
      for (var i = 0; i < 26; i++) {
        final h = g.hint();
        h == null ? g.turn() : g.move(h.$1, h.$2, h.$3);
      }
      return g;
    }())));
    testWidgets('table sudoku $n', (t) => shoot(t, '95-sudoku-$n', size: size, page: SudokuScreen(still: Sudoku.make((0, 5)))));
    testWidgets('table words $n', (t) async {
      final l = await t.runAsync(() => wordsOf(1));
      await shoot(t, '95-words-$n', size: size, page: WordsScreen(still: WordGrid.make(l!, 1, 4)));
    });
  }
  testWidgets('table starts', (t) async {
    await shoot(t, '95-start-morris', page: const MorrisStart(), size: const Size(390, 1100));
    await shoot(t, '95-start-chess', page: const ChessStart(), size: const Size(390, 900), theme: 'light');
  });
  testWidgets('table chess hint', (t) async {
    await art(t);
    await shoot(t, '95-chess-hint', size: const Size(850, 800), page: const ChessScreen(moves: ['e2e4', 'e7e5']), after: () async {
      await t.tap(find.byIcon(Icons.more_horiz_rounded));
      await t.pump(const Duration(milliseconds: 500));
      await t.tap(find.byIcon(Icons.lightbulb_outline_rounded));
      for (var i = 0; i < 20; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 100)));
        await t.pump(const Duration(milliseconds: 100));
      }
    });
  });
  testWidgets('journey', (t) async {
    late (TrainTown, TrainTown) x;
    late MetroEntry e;
    late MetroCity c;
    await t.runAsync(() async {
      final l = await Metros.list();
      x = ((await townOf(l.firstWhere((e) => e.name == 'Paris')))!, (await townOf(l.firstWhere((e) => e.name == 'Rome')))!);
      e = Metros.between(x.$1.file, x.$2.file, 'Paris', 'Rome', x.$1.at, x.$2.at);
      c = await Metros.city(e);
    });
    await shoot(t, '78-journey', page: JourneyScreen(still: x));
    await shoot(t, '78-towns', page: const PickTown('To', typed: 'flor'), size: const Size(390, 900));
    await shoot(t, '78-journey-way', page: MetroScreen(e, ready: c, fromTown: (x.$1.file, 'Paris'), toTown: (x.$2.file, 'Rome')), size: const Size(390, 1900));
    for (final s in const [3.0, 14.0, 99.0]) {
      await shoot(t, '77-film-journey-${s.round()}', theme: s == 14 ? 'light' : 'dark', page: RidePage(MetroPlan(c, fromTown: (x.$1.file, 'Paris'), toTown: (x.$2.file, 'Rome')), start: RideMode.film, still: s), after: () async {
        for (var i = 0; i < 70; i++) {
          await t.pump(const Duration(milliseconds: 40));
        }
      });
    }
  });
  testWidgets('capitals of South America', (t) async {
    await shoot(t, '27-capitals-south', zoom: 3.1, at0: const LatLon(-15, -62));
    await shoot(t, '27-capitals-south-far', zoom: 2.2, at0: const LatLon(-8, -60));
  });
  testWidgets('vehicles', (t) => shoot(t, '77-vehicles', page: Scaffold(body: CustomPaint(size: Size.infinite, painter: _AllVehicles())), size: const Size(390, 520)));
  testWidgets('metro whole map', (t) async {
    final (_, c) = await metro(t, 'Montreal');
    await shoot(t, '76-metro-map', page: Scaffold(body: MetroMap(c)));
  });
  for (final (n, city, mode, still, size, from, to) in const [
    ('film', 'Montreal', RideMode.film, 6.0, Size(390, 844), LatLon(45.514, -73.683), LatLon(45.597, -73.536)),
    ('change', 'Montreal', RideMode.film, 10.6, Size(390, 844), LatLon(45.514, -73.683), LatLon(45.597, -73.536)),
    ('end', 'Montreal', RideMode.film, 99.0, Size(390, 844), LatLon(45.514, -73.683), LatLon(45.597, -73.536)),
    ('live', 'London', RideMode.live, 0.0, Size(390, 844), LatLon(51.5308, -.1238), LatLon(51.4706, -.4619)),
    ('plain', 'Paris', RideMode.map, 0.0, Size(390, 844), LatLon(48.8443, 2.3743), LatLon(49.0097, 2.5479)),
    ('wide', 'Tokyo', RideMode.film, 4.0, Size(1100, 700), LatLon(35.6896, 139.7006), LatLon(35.7100, 139.8107)),
    ('empty', 'Montreal', RideMode.map, 0.0, Size(390, 844), null, null),
  ]) {
    testWidgets('metro ride $n', (t) async {
      final (_, c) = await metro(t, city);
      await shoot(t, '76-ride-$n', page: RidePage(MetroPlan(c, a: from, b: to, leave: 720), start: mode, still: still), size: size, after: () async {
        for (var i = 0; i < 70; i++) {
          await t.pump(const Duration(milliseconds: 40));
        }
      });
    });
  }
  for (final (n, theme, lang) in const [('light', 'light', 'en'), ('ar', 'dark', 'ar')]) {
    testWidgets('metro ride $n', (t) async {
      final (_, c) = await metro(t, 'Montreal');
      await shoot(t, '76-ride-$n', theme: theme, before: () => store.language = lang, page: RidePage(MetroPlan(c, a: const LatLon(45.514, -73.683), b: const LatLon(45.597, -73.536), leave: 720), start: RideMode.film, still: 10.6), after: () async {
        for (var i = 0; i < 60; i++) {
          await t.pump(const Duration(milliseconds: 40));
        }
      });
    });
  }
  testWidgets('metro likely delay', (t) => shoot(t, '76-delay', page: Builder(builder: (_) {
    const x = Trip('AFR1204', '2026-12-31', '09:15', '12:55', 'LFLL', 'LGAV');
    watcher.news[x.key] = const TripNews(null, null, Duration(minutes: 40));
    return Page2('Trip', [DelayCard(x, now: departure(x)!.subtract(const Duration(hours: 1)))]);
  })));
  testWidgets('metro page buttons', (t) async {
    final (e, c) = await metro(t, 'Montreal');
    store.language = 'en';
    await t.pumpWidget(MaterialApp(navigatorKey: nav, home: MetroScreen(e, ready: c, from: const LatLon(45.514, -73.683), to: const LatLon(45.597, -73.536))));
    Future<void> wait(int n) async {
      for (var i = 0; i < n; i++) {
        await t.pump(const Duration(milliseconds: 50));
      }
    }

    await wait(5);
    // The large map fills the screen, and a station can be tapped there.
    await t.tap(find.text('Large map'));
    await wait(20);
    expect(t.getSize(find.byType(MetroMap).last), t.view.physicalSize / t.view.devicePixelRatio);
    final m = t.state<MetroMapState>(find.byType(MetroMap).last);
    final i = c.stops.indexWhere((s) => s.name == 'Snowdon');
    m.goTo(c.stops[i].at);
    await wait(2);
    await t.tapAt(m.middle);
    await wait(16);
    expect(find.text('From here'), findsOneWidget);
    await t.tap(find.text('From here'));
    await wait(16);
    // The film plays, the other way of going too.
    await t.tap(find.text('Watch'));
    await wait(30);
    expect(find.textContaining('Step 1'), findsOneWidget);
    await t.pumpWidget(const SizedBox());
  });
  testWidgets('metro layer', (t) => shoot(t, '76-layer-metro', at0: const LatLon(48.857, 2.345), zoom: 11.4, before: () => store.layers = {'metro'}, after: () async {
    for (var i = 0; i < 4; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      mapRedraw.value++;
      await t.pump(const Duration(milliseconds: 100));
    }
  }));
  testWidgets('radio layer', (t) => shoot(t, '76-layer-radio', at0: const LatLon(45.5, -73.6), zoom: 7.6, before: () => store.layers = {'radio'}, after: () async {
    for (var i = 0; i < 4; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 300)));
      mapRedraw.value++;
      await t.pump(const Duration(milliseconds: 100));
    }
  }));
  const tgv = Rail('TGV 9713', '2026-12-31', '04:20', '06:32', 'Paris Gare de Lyon', 'Lyon Part-Dieu', 48.844, 2.374, 45.760, 4.859, seat: '7, 42');
  const train = Trip('AFR1204', '2026-12-31', '09:15', '12:55', 'LFLL', 'LGAV');
  testWidgets('trains among trips', (t) => shoot(t, '77-trips-train', at: 3, before: () { store.rails = const [tgv]; store.trips = const [train]; }));
  testWidgets('journey with train', (t) => shoot(t, '77-way-train', page: TimelineScreen(train.key), size: const Size(390, 2200), before: () { store.rails = const [tgv]; store.trips = const [train]; }));
  testWidgets('journey into trips', (t) => shoot(t, '77-add-journey', page: const RailEdit(draft: Rail('TGV, FR', '', '', '', 'Paris Gare de Lyon', 'Roma Termini', 48.844, 2.374, 41.901, 12.501, way: 'paris|Paris|rome|Rome')), size: const Size(390, 1500)));
  testWidgets('journey among trips', (t) => shoot(t, '77-trips-journey', at: 3, before: () { store.rails = const [Rail('TGV, FR', '2026-12-31', '04:20', '16:32', 'Paris Gare de Lyon', 'Roma Termini', 48.844, 2.374, 41.901, 12.501, way: 'paris|Paris|rome|Rome')]; store.trips = const [train]; }));
  testWidgets('add train', (t) => shoot(t, '77-add-train', page: const RailEdit(rail: tgv), size: const Size(390, 1500)));
  testWidgets('traveller start', (t) => shoot(t, '93-start', page: const TravellerScreen(), size: const Size(390, 1100)));
  Future<void> tale(WidgetTester t, String name, int c, int r, {bool solved = false, Size size = const Size(390, 844), String lang = 'en', Future<void> Function()? after}) async {
    await t.runAsync(() async {
      final spots = await rootBundle.loadString('assets/play/traveller/spots.json');
      expect(spots, isNotEmpty);
    });
    await shoot(t, '93-tale-$name', page: TravellerGame(c, r, solved: solved), size: size, before: () => store.language = lang, after: () async {
      for (var i = 0; i < 3; i++) {
        await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 500)));
        await t.pump(const Duration(milliseconds: 300));
      }
      await after?.call();
    });
  }
  for (final (c, x) in story.indexed) {
    testWidgets('tale cover $c', (t) => tale(t, '$c', c, -1));
    for (var r = 0; r < x.riddles.length; r++) {
      testWidgets('tale $c $r', (t) => tale(t, '$c-$r', c, r));
    }
  }
  testWidgets('tale wide', (t) => tale(t, 'wide', 0, 0, size: const Size(1100, 700)));
  testWidgets('tale solved', (t) => tale(t, 'solved', 0, 1, solved: true));
  testWidgets('tale arabic', (t) => tale(t, 'ar', 3, 3, lang: 'ar'));
  testWidgets('tale german', (t) => tale(t, 'de', 0, 2, lang: 'de'));
  for (final l in ['es', 'fr', 'it', 'de', 'ar', 'el']) {
    testWidgets('holy in $l', (t) => shoot(t, '89-holy-$l', page: HolyScreen(pilgrim.places.firstWhere((h) => h.name.startsWith('Malta'))), before: () => store.language = l));
    testWidgets('spots in $l', (t) => shoot(t, '87-facts-$l', page: const CoolFacts(), size: const Size(390, 1500), before: () => store.language = l));
    testWidgets('way in $l', (t) => shoot(t, '88-way-$l', page: const TimelineScreen('BAW304 2026-12-28'), size: const Size(390, 1500), before: () { store.language = l; store.trips = [Trip('BAW304', '2026-12-28', '08:00', '10:20', 'EGLL', 'LFPG'), Trip('MEA210', '2026-12-28', '12:05', '17:30', 'LFPG', 'OLBA')]; }));
    testWidgets('sail end in $l', (t) async { await seaArt(t); await shoot(t, '98-end-$l', page: Builder(builder: (_) => SailScreen(Sea.now!.legs[15], at: 1)), before: () => store.language = l); });
    testWidgets('key in $l', (t) => shoot(t, '99-key-$l', page: const OfficialScreen(), size: const Size(390, 1150), before: () => store.language = l));
    testWidgets('games in $l', (t) async { await art(t); await shoot(t, '96-games-$l', page: const GamesScreen(), size: const Size(390, 900), before: () => store.language = l); });
    testWidgets('road in $l', (t) => shoot(t, '97-road-$l', page: const RoadScreen('MEA202 2026-12-29 Mum', town: town), size: const Size(390, 1150), before: () { store.language = l; store.roads = true; }));
    testWidgets('home in $l', (t) => shoot(t, '80-home-$l', at: 4, size: const Size(390, 1000), before: () { store.language = l; store.trips = [soon(const Duration(hours: 20)), ...store.trips.where((t) => t.day == '2026-12-28')]; }));
    testWidgets('more in $l', (t) => shoot(t, '81-more-$l', at: 5, size: const Size(390, 1500), before: () => store.language = l));
    testWidgets('settings in $l', (t) => shoot(t, '82-settings-$l', page: const SettingsScreen(), size: const Size(390, 1700), before: () => store.language = l));
  }
}
