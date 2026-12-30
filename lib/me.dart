// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import 'geo.dart';
import 'i18n.dart';
import 'screens/aloft.dart';
import 'screens/onboard.dart' show Here;
import 'store.dart';

/// One's own place on the map, from the satellites of the phone, only while it
/// is switched on and the map is looked at. In the air one place a minute is
/// enough: between two of them the receiver rests and the battery with it.
class Me extends ChangeNotifier {
  static const pause = 55;
  bool on = false, inAir = false;
  String note = '';
  bool _asking = false, _searching = false;
  Timer? _t;
  DateTime _looked = DateTime(2000), _next = DateTime(2000);

  /// The map or the strip is on the screen now.
  void look() => _looked = DateTime.now();

  /// Another page listens to the satellites itself: hands off.
  void give() => _searching = false;

  void turn(bool v, {bool here = true}) {
    on = v;
    note = '';
    _t?.cancel();
    _next = DateTime(2000);
    if (v) {
      if (here) look();
      _t = Timer.periodic(const Duration(seconds: 4), (_) => tick());
      if (here) tick();
    } else {
      MyFix.here = null;
      rest();
    }
    notifyListeners();
  }

  void rest() {
    if (_searching) unawaited(Native.locateStop());
    _searching = false;
  }

  Future<void> tick() async {
    if (!on || _asking) return;
    final now = DateTime.now();
    if (now.difference(_looked).inSeconds > 14 || WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) return rest();
    if (now.isBefore(_next)) return notifyListeners();
    _asking = _searching = true;
    try {
      final l = await Native.locate();
      if (!on) return;
      if (l != null && (l.length < 6 || l[5] < 60)) {
        double? v(int i) => l[i].isNaN ? null : l[i];
        final h = Here(LatLon(l[0], l[1]), altM: v(2), kmh: v(3) == null ? null : v(3)! * 3.6, track: v(4));
        final t = ownFlight(now), s = t == null ? null : readPlace(t, h.at, altM: h.altM, kmh: h.kmh);
        if (t != null && airOf(t, now) == Air.air && s == Air.ask) {
          note = tr('The satellites are disturbed here');
        } else {
          note = '';
          MyFix.set(h, l);
          if (t != null && s != null && s != Air.ask) seenAt(t, s, h.at, now, kmh: h.kmh);
          inAir = s == Air.air;
          if (inAir && (MyFix.within ?? 0) <= 100) {
            _next = now.add(const Duration(seconds: pause));
            rest();
          }
        }
      }
    } catch (e) {
      on = false;
      _t?.cancel();
      note = e == 'off' ? tr('Location is switched off on this phone') : tr('No permission for the location');
    } finally {
      _asking = false;
    }
    notifyListeners();
  }
}

final me = Me();
