// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

// Runs on a virtual iPhone, and the parts a Mac has also on a Mac: asks each question that the app asks the phone, then opens the app itself.
// A line "SHOT name" tells the computer beside it to take a picture of the screen.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:safe_travels/app.dart';
import 'package:safe_travels/main.dart' as app;
import 'package:safe_travels/offline.dart';
import 'package:safe_travels/store.dart';
import 'package:safe_travels/ticket.dart';
import 'package:safe_travels/i18n.dart';
import 'package:safe_travels/world.dart';

const ch = MethodChannel('safe_travels/native'), sound = MethodChannel('safe_travels/sound');

Future<Uint8List> printed(List<String> lines) async {
  final r = ui.PictureRecorder(), c = Canvas(r);
  c.drawColor(Colors.white, BlendMode.src);
  for (final (i, l) in lines.indexed) {
    (TextPainter(text: TextSpan(text: l, style: const TextStyle(color: Colors.black, fontSize: 44)), textDirection: TextDirection.ltr)..layout())
        .paint(c, Offset(40, 40.0 + i * 80));
  }
  final i = await r.endRecording().toImage(1200, 80 + lines.length * 80);
  return (await i.toByteData(format: ui.ImageByteFormat.png))!.buffer.asUint8List();
}

Future<void> wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));

void main() {
  final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
  binding.framePolicy = LiveTestWidgetsFlutterBindingFramePolicy.fullyLive;

  testWidgets('the key of the phone', (t) async {
    final k = Vault.random(32), b = Uint8List.fromList((await Native.wrap(k))!);
    expect(b.length, greaterThan(32));
    expect(await Native.unwrap(b), k);
    b[20] ^= 1;
    await expectLater(Native.unwrap(b), throwsA(isA<PlatformException>()));
    expect(await Native.fingerThere(), isA<bool>());
  }, skip: Platform.isMacOS);

  testWidgets('printed words', (t) async {
    final w = await Native.words(await printed(['QATAR AIRWAYS', 'QR 001   DOH   LHR', 'DEPARTS 08:15   GATE B7']), '', 3);
    print('WORDS ${jsonEncode(w)}');
    expect(w, contains('DOH'));
    expect(w, contains('08:15'));
    expect(w.trim().split('\n').length, 3, reason: 'row by row');
  });

  testWidgets('tickets in photos', (t) async {
    tzdata.initializeTimeZones();
    offline = await Offline.load();
    world = await World.load();
    await loadLanguages();
    for (final f in ['photo.jpg', 'crumpled.jpg', 'screenshot.png', 'booking.pdf']) {
      final b = Uint8List.sublistView(await rootBundle.load('test/tickets/$f'));
      final l = await readTicketFile(b, now: DateTime(2026, 9, 1));
      print('TICKET $f ${[for (final x in l) '${x.callsign} ${x.day} ${x.dep} ${x.from} ${x.to}']}');
    }
  });

  testWidgets('the sounds', (t) async {
    for (final n in ['alarm', 'wind', 'tick']) {
      await sound.invokeMethod<void>('load', {'name': n, 'wav': Uint8List.sublistView(await rootBundle.load('assets/sound/$n.wav'))});
    }
    expect(await sound.invokeMethod<bool>('begin'), isTrue);
    await sound.invokeMethod<void>('loop', {'name': 'wind', 'volume': .5});
    for (var i = 0; i < 20; i++) {
      await sound.invokeMethod<void>('play', {'name': 'tick', 'volume': 1.0, 'pitch': 1.2});
      await wait(30);
    }
    await sound.invokeMethod<void>('loop', {'name': 'wind', 'volume': 0.0});
    await sound.invokeMethod<void>('stop', <String, Object>{});
    expect(await sound.invokeMethod<bool>('begin'), isTrue, reason: 'once more after the end');
    await sound.invokeMethod<void>('stop', <String, Object>{});
  });

  testWidgets('where the phone is, and the way in the dark', (t) async {
    List<double>? l;
    for (var i = 0; i < 40 && l == null; i++) {
      l = await Native.locate();
      await wait(500);
    }
    print('PLACE $l');
    expect(l, isNotNull);
    expect(l!.length, 7);
    expect(await Native.lastPlace(), isNotNull);
    expect(await Native.way('TEST', 'KJ 1', DateTime.now().add(const Duration(hours: 2))), isTrue);
    expect(await Native.wayOn(), isTrue);
    var got = '[]';
    for (var i = 0; i < 40 && got == '[]'; i++) {
      await wait(500);
      got = await Native.wayTake();
    }
    print('WAY $got');
    expect((jsonDecode(got) as List).first, isA<List<dynamic>>());
    expect(await Native.wayTake(), '[]', reason: 'handed over once');
    await Native.way();
    expect(await Native.wayOn(), isFalse);
    await Native.locateStop();
  }, skip: Platform.isMacOS);

  testWidgets('no camera and no sensors in a virtual phone, and the app says so', (t) async {
    await expectLater(Native.skyOpen(), throwsA(anyOf('none', 'denied')));
    expect(await Native.held().toList().timeout(const Duration(seconds: 5), onTimeout: () => []), isEmpty);
    expect(await Native.skyNorth(48, 2), 0);
    expect(await Native.shared(), isEmpty);
    await Native.awake(true);
    await Native.awake(false);
  }, skip: Platform.isMacOS);

  testWidgets('the app itself', (t) async {
    unawaited(app.main());
    Future<void> shot(String n) async {
      for (var i = 0; i < 25; i++) {
        await t.pump(const Duration(milliseconds: 100));
      }
      print('SHOT $n');
      await wait(7000);
    }

    Future<bool> press(String s) async {
      for (var i = 0; i < 40; i++) {
        final f = find.text(s);
        if (f.evaluate().isNotEmpty) {
          await t.tap(f.last, warnIfMissed: false);
          await t.pump(const Duration(milliseconds: 600));
          return true;
        }
        await t.pump(const Duration(milliseconds: 250));
      }
      print('NOT FOUND $s');
      return false;
    }

    for (var i = 0; i < 100 && find.text('Home').evaluate().isEmpty; i++) {
      await t.pump(const Duration(milliseconds: 300));
    }
    await shot('1-start');
    expect(store.state, StoreState.ready);
    expect(await press('Map'), isTrue);
    await wait(9000);
    await shot('2-map');
    await press('Trips');
    await shot('3-trips');
    await press('Favourites');
    await shot('4-favourites');
    await press('More');
    await shot('5-more');
    final key = find.text('Settings');
    if (key.evaluate().isNotEmpty) {
      await t.ensureVisible(key.last);
      await t.pump(const Duration(milliseconds: 600));
      await press('Settings');
      await shot('6-settings');
    }
    // Written down, locked, and planned with the phone.
    store.change(() => store.theme = store.theme);
    await wait(2500);
    if (Platform.isIOS) {
      final at = DateTime.now().add(const Duration(hours: 1)).millisecondsSinceEpoch;
      await Native.plan([
        {'at': at, 'title': 'Tomorrow', 'body': 'x'},
        {'at': at, 'item': <String, Object>{}},
        {'at': at, 'card': {'title': 'not on an iPhone'}},
        {'at': at, 'wake': {'title': 'Wake up', 'body': 'y', 'sound': true}},
      ], true);
      // Planned before the permission, as when somebody adds a trip and only then says yes.
      await ch.invokeMethod<void>('askQuietly');
      await wait(1500);
      final l = await ch.invokeMethod<List<dynamic>>('planned');
      print('PLANNED $l');
      expect(l!.where((x) => '$x'.startsWith('plan-')).length, 2);
      expect(l.where((x) => '$x'.startsWith('wake-')).length, 8);
      await Native.plan([], true);
      expect((await ch.invokeMethod<List<dynamic>>('planned'))!, isEmpty);
    }
    final d = Directory((await getApplicationSupportDirectory()).path);
    print('FILES ${[for (final f in d.listSync(recursive: true).whereType<File>()) '${f.path.split('/').last} ${f.lengthSync()}']}');
  });
}
