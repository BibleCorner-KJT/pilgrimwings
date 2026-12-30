// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'net.dart';
import 'app.dart';
import 'i18n.dart';

/// About how many planes are in the air on the whole earth. The project
/// counts them itself every two hours, from the open data of adsb.lol, and
/// puts one number on its own page. The app only reads that small file.
class Planet extends ChangeNotifier {
  static const _url =
      'https://raw.githubusercontent.com/BibleCorner-KJT/pilgrimwings/planes/planes.json';

  /// What is usual at each even hour of the day, UTC, until the first answer.
  /// These were counted on the last days of 2026.
  List<int> day = const [6100, 5000, 5200, 5200, 5000, 4700, 7400, 7900, 10500, 6600, 8600, 7500];
  int planes = 0;
  DateTime at = DateTime(2000), _asked = DateTime(2000);

  void read(Map j) {
    planes = j['planes'] as int;
    at = DateTime.fromMillisecondsSinceEpoch((j['at'] as int) * 1000);
    day = [for (final v in j['day'] as List) v as int];
  }

  /// The last count, or what was counted at this time of day when that is old.
  int about(DateTime now) {
    var n = planes;
    if (now.difference(at).inMinutes > 150 && day.length == 12) {
      final h = now.toUtc().hour ~/ 2;
      if (day[h] > 0) n = day[h];
    }
    // Rounded, because nobody can hear every plane.
    return (n / 100).round() * 100;
  }

  /// No answer: once more in two minutes, not in half an hour.
  void _again(DateTime now) => _asked = now.subtract(const Duration(minutes: 28));

  Future<void> look() async {
    final now = DateTime.now();
    if (live.paused || !store.updates || now.difference(_asked).inMinutes < 30) return;
    _asked = now;
    if (planes == 0) {
      if (await store.aside('planet') case final s?) {
        try {
          read(jsonDecode(s) as Map);
          notifyListeners();
        } catch (_) {
          // Asked anew below.
        }
      }
    }
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 10);
    try {
      Net.ask(Uri.parse(_url));
      final res = await (await http.getUrl(Uri.parse(_url))).close().timeout(const Duration(seconds: 12));
      if (res.statusCode != 200) return _again(now);
      final s = await res.transform(utf8.decoder).join();
      read(jsonDecode(s) as Map);
      store.setAside('planet', s);
      notifyListeners();
    } catch (_) {
      // Until there is internet, what is usual at this hour stands there.
      _again(now);
    } finally {
      http.close(force: true);
    }
  }
}

final planet = Planet();

class WorldCount extends StatelessWidget {
  /// The whole sentence, on one line.
  final bool whole;
  const WorldCount({super.key, this.whole = false});
  @override
  Widget build(BuildContext context) {
    WidgetsBinding.instance.addPostFrameCallback((_) => planet.look());
    final n = planet.about(DateTime.now());
    if (n == 0) return const SizedBox.shrink();
    return whole
        ? FittedBox(fit: BoxFit.scaleDown, child: Text(tr('About {0} planes in the air worldwide', [thousands(n)]), maxLines: 1, style: txt(14, w: 700)))
        : Text(tr('About {0} worldwide', [thousands(n)]), style: txt(14, w: 600, c: pal.muted));
  }
}
