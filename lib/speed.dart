// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/foundation.dart';

/// How long things take on this device. Kept in memory only, shown under
/// Settings, and never sent.
class Speed extends ChangeNotifier {
  final Stopwatch _w = Stopwatch()..start();

  /// Milliseconds after the start of the app, by name; only the first time.
  final Map<String, int> marks = {};

  /// Source, waiting for the network, reading the answer, size, planes.
  final List<(String, int, int, int, int)> answers = [];

  void mark(String name) {
    if (marks.containsKey(name)) return;
    marks[name] = _w.elapsedMilliseconds;
    // Only times, for the trial runs of the app itself.
    debugPrint('speed $name ${marks[name]} ms');
    notifyListeners();
  }

  /// Planes stand on the screen: those kept from the last time, or live ones.
  void drawn(bool live) {
    final n = live ? 'drawn' : 'saved';
    if (marks.containsKey(n)) return;
    Future<void>.microtask(() => mark(n));
  }

  void answer(String source, int net, int read, int size, int planes) {
    answers.add((source, net, read, size, planes));
    if (answers.length > 30) answers.removeAt(0);
    if (planes > 0) mark('planes');
    if (answers.length < 6) debugPrint('speed $source $net ms, read $read ms, $size, $planes planes');
    notifyListeners();
  }
}

final speed = Speed();
