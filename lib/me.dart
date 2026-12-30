// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';

import 'app.dart';
import 'geo.dart';
import 'i18n.dart';
import 'screens/aloft.dart';
import 'screens/onboard.dart' show Here;
import 'screens/timeline.dart';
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
      _since = DateTime.now();
      if (here) look();
      _t = Timer.periodic(const Duration(seconds: 4), (_) => tick());
      if (here) tick();
    } else {
      noDark();
      MyFix.here = null;
      MyFix.sats = null;
      _light(false);
      rest();
    }
    notifyListeners();
  }

  /// The first search can take ten minutes. Until then the screen stays on, and
  /// the search goes on while one looks at other pages.
  static const longest = 20;
  DateTime _since = DateTime(2000);
  bool _lit = false;
  bool _seeking(DateTime now) => on && MyFix.here == null && now.difference(_since).inMinutes < longest;
  void _light(bool v) {
    if (_lit != v) unawaited(Native.awake(v));
    _lit = v;
  }

  String _kept = '';
  bool dark = false;

  /// With the screen off the way goes on, once for each tap on the location
  /// sign: whoever stops it in the notification has stopped it for this flight.
  Future<void> keep(DateTime now) async {
    final t = ownFlight(now), land = t == null ? null : landingOf(t);
    if (!on || !store.wayDark || t == null || land == null || _kept == t.key) return;
    _kept = t.key;
    await Native.askNotify();
    dark = await Native.way(t.key, offline.flightLabel(t.callsign), land.add(const Duration(hours: 2)));
    // Not allowed at this moment, for example because the app was just closed.
    if (!dark) _kept = '';
  }

  /// Off for good, from the settings.
  void noDark() {
    _kept = '';
    dark = false;
    unawaited(Native.way());
  }

  void rest() {
    if (_searching) unawaited(Native.locateStop());
    _searching = false;
  }

  Future<void> tick() async {
    if (!on || _asking) return;
    final now = DateTime.now();
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.paused) return rest();
    final seek = _seeking(now) && (_searching || now.difference(_looked).inSeconds <= 14);
    // What goes on in the dark needs no light.
    if (dark) dark = await Native.wayOn();
    _light(seek && !dark);
    if (now.difference(_looked).inSeconds > 14 && !seek) return rest();
    if (now.isBefore(_next)) return notifyListeners();
    _asking = _searching = true;
    try {
      final l = await Native.locate();
      MyFix.sats = l == null ? await Native.heard() : null;
      if (!on) return;
      unawaited(keep(now));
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
      _light(false);
      _t?.cancel();
      note = e == 'off' ? tr('Location is switched off on this phone') : tr('No permission for the location');
    } finally {
      _asking = false;
    }
    notifyListeners();
  }
}

final me = Me();
