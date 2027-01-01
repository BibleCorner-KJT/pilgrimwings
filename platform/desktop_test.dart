// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

// Runs on a Mac and on Windows: asks each question that the app asks the computer, then opens the app itself.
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
import 'package:safe_travels/mixer.dart';
import 'package:safe_travels/windows.dart';
import 'package:safe_travels/world.dart';

const sound = MethodChannel('safe_travels/sound');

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
      if (f == 'crumpled.jpg') print('PHOTO ${jsonEncode(await readPhoto(b))}');
      print('TICKET $f ${[for (final x in l) '${x.callsign} ${x.day} ${x.dep} ${x.from} ${x.to}']}');
      expect(l, isNotEmpty, reason: f);
    }
  });

  testWidgets('Windows: the lock of this person, and the speaker', (t) async {
    final k = Vault.random(32), b = windowsLock(k, open: false)!;
    expect(b.length, greaterThan(32));
    expect(windowsLock(b, open: true), k);
    b[b.length ~/ 2] ^= 1;
    expect(windowsLock(b, open: true), isNull);
    await Native.notify('KJT PilgrimWings', 'A test <&> "ü"');
    print('SOUND ${await Mixer.open()}');
    for (var i = 0; i < 10; i++) {
      Mixer.send(['load', 'tick', Uint8List.sublistView(await rootBundle.load('assets/sound/tick.wav'))]);
      Mixer.send(['play', 'tick', .5, 1.0]);
      await wait(50);
    }
  }, skip: !Platform.isWindows);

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
  }, skip: !Platform.isMacOS);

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
    final d = Directory((await getApplicationSupportDirectory()).path);
    print('FILES ${[for (final f in d.listSync(recursive: true).whereType<File>()) '${f.path.split('/').last} ${f.lengthSync()}']}');
  });
}
