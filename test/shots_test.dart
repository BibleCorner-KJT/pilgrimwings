// Draws the main screens with sample flights into shots/ so the look can be
// checked without a phone. Run with --update-goldens.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safe_travels/app.dart';
import 'package:safe_travels/geo.dart';
import 'package:safe_travels/live.dart';
import 'package:safe_travels/main.dart';
import 'package:safe_travels/map_view.dart';
import 'package:safe_travels/offline.dart';
import 'package:safe_travels/screens/airport.dart';
import 'package:safe_travels/screens/family.dart';
import 'package:safe_travels/screens/find.dart';
import 'package:safe_travels/screens/privacy.dart';
import 'package:safe_travels/screens/flight.dart';
import 'package:safe_travels/screens/lists.dart';
import 'package:safe_travels/screens/map_screen.dart';
import 'package:safe_travels/screens/settings.dart';
import 'package:safe_travels/store.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

const _f = [
  ['AEE602', 'A20N', 'ATH', 'LHR', .56], ['DLH1284', 'A321', 'FRA', 'ATH', .72],
  ['AFR1204', 'BCS3', 'CDG', 'FCO', .45], ['IBE3230', 'A320', 'MAD', 'FCO', .5],
  ['AUA641', 'E195', 'VIE', 'BCN', .7], ['LOT331', 'B38M', 'WAW', 'CDG', .6],
  ['ROT391', 'AT76', 'OTP', 'VIE', .3], ['KLM1575', 'B77W', 'AMS', 'ATH', .6],
  ['SWR1842', 'BCS1', 'ZRH', 'ATH', .9], ['UAE45', 'A388', 'DXB', 'FRA', .8],
  ['BAW162', 'B789', 'TLV', 'LHR', .55], ['EZY81', 'A20N', 'LGW', 'NAP', .5],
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
  await add('Hanken', ['fonts/HankenGrotesk.ttf']);
  final root = Platform.environment['FLUTTER_ROOT'];
  final icons = File('$root/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf');
  if (icons.existsSync()) await add('MaterialIcons', [icons.path]);
}

void main() {
  late Directory d;
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await _fonts();
    tzdata.initializeTimeZones();
    d = Directory.systemTemp.createTempSync('shots');
    offline = await Offline.load();
  });

  Future<void> shoot(WidgetTester t, String name, {Widget? page, int at = 0,
      Size size = const Size(390, 844), String theme = 'dark', bool pick = false}) async {
    t.view.physicalSize = size * 2;
    t.view.devicePixelRatio = 2;
    addTearDown(t.view.reset);
    await t.runAsync(() async {
      store = Store(testDir: Directory('${d.path}/$name'));
      await store.start();
    });
    live = Live(offline, paused: true);
    final ac = [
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
            'q': q.lat
          };
        }()
    ];
    live.ingest(jsonEncode({'ac': ac}));
    live.lastUpdate = DateTime.now();
    store.theme = theme;
    store.viewLat = 44;
    store.viewLon = 12;
    store.viewZoom = 5.1;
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
      go(page);
      await t.pump();
      await t.pump(const Duration(seconds: 1));
    }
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
  testWidgets('map light', (t) => shoot(t, '02-map-light', theme: 'light', pick: true));
  testWidgets('flight', (t) async {
    late FlightScreen p;
    offline.airport('ATH');
    p = FlightScreen(Aircraft('400000'));
    live = Live(offline, paused: true);
    p.a.update({'flight': 'AEE602', 't': 'A20N', 'r': 'SX-NEB', 'lat': 46.1, 'lon': 12.5,
        'track': 309, 'gs': 452, 'alt_baro': 37000, 'category': 'A3', 'squawk': '2041'}, DateTime.now());
    await shoot(t, '03-flight', page: p, size: const Size(390, 1250));
  });
  testWidgets('airport', (t) => shoot(t, '04-airport', page: AirportScreen(offline.airport('ATH')!)));
  testWidgets('privacy', (t) => shoot(t, '15-privacy', page: const PrivacyScreen(), size: const Size(390, 1150)));
  testWidgets('prayer', (t) => shoot(t, '16-prayer', page: const PrayerScreen('Mum')));
  testWidgets('airport leaving', (t) => shoot(t, '14-airport-leaving', page: AirportScreen(offline.airport('ATH')!, startSide: 1)));
  testWidgets('airport yul', (t) => shoot(t, '05-airport-yul', page: AirportScreen(offline.airport('YUL')!), theme: 'light'));
  testWidgets('filters', (t) => shoot(t, '06-filters', page: const FilterScreen()));
  testWidgets('find', (t) => shoot(t, '07-find', page: const FindScreen()));
  testWidgets('favourites', (t) => shoot(t, '08-favourites', at: 2));
  testWidgets('settings', (t) => shoot(t, '09-settings', at: 3, size: const Size(390, 1150)));
  testWidgets('airports', (t) => shoot(t, '10-airports', at: 1));
  testWidgets('shapes', (t) => shoot(t, '11-shapes', page: const ShapesScreen()));
  testWidgets('computer', (t) => shoot(t, '12-computer', size: const Size(1280, 800), pick: true));
  testWidgets('small phone, large text', (t) async {
    t.platformDispatcher.textScaleFactorTestValue = 1.4;
    addTearDown(t.platformDispatcher.clearTextScaleFactorTestValue);
    await shoot(t, '13-large-text', size: const Size(360, 720), pick: true);
  });
}
