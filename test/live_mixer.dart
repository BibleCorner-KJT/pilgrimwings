// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

// Plays through the real sound system of Linux, to be recorded by the trial run.
import 'dart:io';

import 'package:safe_travels/mixer.dart';

Future<void> main() async {
  final ok = await Mixer.open();
  stdout.writeln('mixer open: $ok');
  if (!ok) exit(1);
  for (final n in ['sea', 'wind', 'bell', 'stone', 'move']) {
    Mixer.send(['load', n, File('assets/sound/$n.wav').readAsBytesSync()]);
  }
  Future<void> wait(int ms) => Future<void>.delayed(Duration(milliseconds: ms));
  Mixer.send(['loop', 'sea', .6, null]);
  Mixer.send(['loop', 'wind', .4, null]);
  await wait(4000);
  Mixer.send(['play', 'bell', 1.0, 1.0]);
  await wait(3000);
  Mixer.send(['loop', 'sea', 0.0, null]);
  Mixer.send(['loop', 'wind', 0.0, null]);
  await wait(3000);
  for (var i = 0; i < 8; i++) {
    Mixer.send(['play', i.isEven ? 'stone' : 'move', 1.0, 1.0]);
    await wait(250);
  }
  await wait(1000);
  exit(0);
}
