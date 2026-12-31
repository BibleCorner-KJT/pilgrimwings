// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';
import 'package:timezone/timezone.dart' as tz;

import 'geo.dart';
import 'i18n.dart';
import 'live.dart';
import 'offline.dart';
import 'looks.dart';
import 'store.dart';

export 'device.dart';

late Offline offline;
late Live live;
late Store store;
final filter = PlaneFilter();
final nav = GlobalKey<NavigatorState>();

/// What the map leaves out.
class PlaneFilter extends ChangeNotifier {
  Airport? from, to;
  final Set<String> airlines = {};
  final Set<String> kinds = {};
  int minAltM = 0;

  /// What can be followed all over the world.
  Set<String> get fleet => airlines.isNotEmpty
      ? airlines
      : kinds.length == 1 && kinds.first == 'military' ? const {'military'} : const {};

  /// Look for the chosen airlines everywhere, not only on screen.
  bool worldwide = false;

  int get count =>
      (from != null ? 1 : 0) +
      (to != null ? 1 : 0) +
      airlines.length +
      kinds.length +
      (minAltM > 0 ? 1 : 0);
  bool get needsRoutes => from != null || to != null;

  void set(void Function() f) {
    f();
    notifyListeners();
  }

  void clear() => set(() {
        from = to = null;
        airlines.clear();
        kinds.clear();
        minAltM = 0;
        worldwide = false;
      });

  bool shows(Aircraft a) {
    if (minAltM > 0 && (a.altFt ?? 0) * .3048 < minAltM) return false;
    if (airlines.isNotEmpty &&
        (a.callsign.length < 3 || !airlines.contains(a.callsign.substring(0, 3)))) {
      return false;
    }
    if (kinds.isNotEmpty && !kinds.contains(classOf(a))) return false;
    if (needsRoutes) {
      final r = live.routeOf(a);
      if (r == null) return false;
      if (from != null && r.from.icao != from!.icao) return false;
      if (to != null && r.to.icao != to!.icao) return false;
    }
    return true;
  }
}

class Pal {
  final Color sea, land, shore, line, surface, raised, ink, muted, accent, onAccent, edge;
  final Brightness brightness;

  /// Seven country colours, for the colourful map only.
  final List<Color>? fills;
  /// City lights, for the night map.
  final Color? lights;
  const Pal(this.brightness, this.sea, this.land, this.shore, this.line, this.surface,
      this.raised, this.ink, this.muted, this.accent, this.onAccent, this.edge,
      {this.fills, this.lights});

  static const dark = Pal(
      Brightness.dark, Color(0xFF0E1C20), Color(0xFF1B3036), Color(0xFF35545D),
      Color(0xFF2B464D), Color(0xFF14252A), Color(0xFF1E343A), Color(0xFFEEF6F5),
      Color(0xFFA3BCBE), Color(0xFF7CC7FF), Color(0xFF06243A), Color(0xFF5B7D85));
  static const light = Pal(
      Brightness.light, Color(0xFFD3E8EE), Color(0xFFFAFAF6), Color(0xFFA9C5CC),
      Color(0xFFD3E0E1), Color(0xFFFFFFFF), Color(0xFFEAF2F3), Color(0xFF10262B),
      Color(0xFF476167), Color(0xFF0B62A8), Color(0xFFFFFFFF), Color(0xFF7C979D));
  static const contrast = Pal(
      Brightness.dark, Color(0xFF000000), Color(0xFF2E2E2E), Color(0xFF8A8A8A),
      Color(0xFF5A5A5A), Color(0xFF000000), Color(0xFF1C1C1C), Color(0xFFFFFFFF),
      Color(0xFFDADADA), Color(0xFFFFFFFF), Color(0xFF000000), Color(0xFFBDBDBD));

  static const colour = Pal(
      Brightness.light, Color(0xFF9AD8EE), Color(0xFFE9E3C4), Color(0xFF5FAECB),
      Color(0xFFFFFFFF), Color(0xFFFFFDF6), Color(0xFFEFF5E6), Color(0xFF12303A),
      Color(0xFF3B565E), Color(0xFF0B5FA5), Color(0xFFFFFFFF), Color(0xFF6D8A90),
      fills: [
        Color(0xFFBFE3A5), Color(0xFFFBE39A), Color(0xFFF9C98B), Color(0xFFC9C6EE),
        Color(0xFFA5DFC6), Color(0xFFE4EDB0), Color(0xFFE5D0A8)
      ]);

  /// Deep blue seas, rich land and gold.
  static const royal = Pal(
      Brightness.dark, Color(0xFF0D2C6B), Color(0xFF37528F), Color(0xFFD9B45B),
      Color(0xFF8FA4D6), Color(0xFF0A1F4D), Color(0xFF15306B), Color(0xFFFDF8EA),
      Color(0xFFC0CBE8), Color(0xFFF2CC6B), Color(0xFF14213F), Color(0xFF8193C4),
      fills: [
        Color(0xFF3F6E5C), Color(0xFF8A6B35), Color(0xFF2B5A9E), Color(0xFF5A4C8C),
        Color(0xFF2F6F86), Color(0xFF6D7A3A), Color(0xFF4A6E7E)
      ]);

  /// The earth at night, with its cities lit.
  static const midnight = Pal(
      Brightness.dark, Color(0xFF04081A), Color(0xFF0D1734), Color(0xFF24376B),
      Color(0xFF1B2A55), Color(0xFF070D22), Color(0xFF111C3D), Color(0xFFEAF1FF),
      Color(0xFF9DB0D8), Color(0xFF6FC3FF), Color(0xFF041426), Color(0xFF43598F),
      lights: Color(0xFFFFC76A));

  static Pal byName(String n) => switch (n) {
        'light' => light,
        'contrast' => contrast,
        'colour' => colour,
        'royal' => royal,
        'midnight' => midnight,
        _ => dark
      };
}

Pal get pal => Pal.byName(store.theme);

/// Hanken Grotesk has only a few Greek letters, so Greek gets one whole typeface.
String get wordFont => lang == 'el' ? 'NotoSans' : 'Hanken';

ThemeData themeOf(Pal p) => ThemeData(
      useMaterial3: true,
      brightness: p.brightness,
      fontFamily: wordFont,
      fontFamilyFallback: const ['Hanken', 'NotoArabic', 'NotoSans'],
      scaffoldBackgroundColor: p.surface,
      canvasColor: p.surface,
      splashFactory: InkSparkle.splashFactory,
      colorScheme: ColorScheme.fromSeed(
              seedColor: p.accent, brightness: p.brightness)
          .copyWith(
              primary: p.accent,
              onPrimary: p.onAccent,
              surface: p.surface,
              onSurface: p.ink,
              outline: p.edge),
    );

TextStyle txt(double size, {int w = 500, Color? c, double h = 1.35}) => TextStyle(
    fontFamily: wordFont,
    fontFamilyFallback: const ['Hanken', 'NotoArabic', 'NotoSans'],
    fontSize: size,
    height: h,
    color: c ?? pal.ink,
    fontWeight: w >= 700 ? FontWeight.w700 : w >= 600 ? FontWeight.w600 : FontWeight.w500,
    fontVariations: [FontVariation('wght', w.toDouble())]);

/// Codes, times and measurements.
TextStyle figure(double size, {Color? c, double h = 1.3, bool bold = true}) =>
    TextStyle(
        fontFamily: lang == 'el' ? 'NotoSans' : 'B612',
        fontFamilyFallback: const ['Hanken', 'NotoArabic', 'NotoSans'],
        fontSize: size,
        height: h,
        color: c ?? pal.ink,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w400);

String thousands(num v) {
  final s = v.round().abs().toString(), b = StringBuffer(v < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write(',');
    b.write(s[i]);
  }
  return b.toString();
}

String altText(int? ft) => ft == null
    ? '–'
    : store.unit('height') == 'm'
        ? '${thousands((ft * .3048 / 10).round() * 10)} m'
        : '${thousands(ft)} ft';
String speedText(double? kt) => kt == null
    ? '–'
    : kmhText(kt * 1.852);
String kmhText(double v) => switch (store.unit('speed')) {
      'kt' => '${thousands(v / 1.852)} kt',
      'mph' => tr('{0} mph', [thousands(v / 1.609344)]),
      _ => '${thousands(v)} km/h'
    };
String heightText(num m) => store.unit('height') == 'm' ? '${thousands(m)} m' : '${thousands(m / .3048)} ft';
String tempText(double c, {bool sign = false}) => store.unit('temperature') == '°C'
    ? '${c.round()}°${sign ? 'C' : ''}'
    : '${(c * 1.8 + 32).round()}°F';
String distText(double km) =>
    switch (store.unit('distance')) {
      'nm' => '${thousands(km / 1.852)} nm',
      'mi' => '${thousands(km / 1.609344)} mi',
      _ => '${thousands(km)} km'
    };
/// Close by, a tenth counts.
String nearText(double km) {
  final (k, u) = switch (store.unit('distance')) { 'nm' => (1.852, 'nm'), 'mi' => (1.609344, 'mi'), _ => (1.0, 'km') };
  return km / k < 10 ? '${(km / k).toStringAsFixed(1)} $u' : distText(km);
}

String climbText(double? fpm) => fpm == null || fpm.abs() < 150
    ? tr('Level')
    : '${fpm > 0 ? tr('Up') : tr('Down')} ${store.unit('height') == 'm' ? '${(fpm.abs() * .00508).toStringAsFixed(0)} m/s' : '${thousands(fpm.abs())} ft/min'}';
/// "13° clear, wind 26 km/h N"
String weatherText(Weather w) {
  final k = w.windKmh;
  return [
    '${w.tempC == null ? '' : '${tempText(w.tempC!)} '}${tr(w.sky)}',
    if (k != null)
      k < 2
          ? tr('no wind')
          : tr('wind {0}{1}', [kmhText(k), w.windDir == null ? '' : ' ${compass(w.windDir!)}'])
  ].join(', ');
}

/// "18:35–18:45", in the clock of the destination when it is known.
String landingText(FlightRoute r, Aircraft a, LatLon p, DateTime now) {
  final l = r.landing(a, p, now);
  if (l == null) return '';
  final z = zoneTime(r.to, l.$1), y = zoneTime(r.to, l.$2);
  if (z == null || y == null) return tr('{0}–{1} your time', [clock(l.$1), clock(l.$2)]);
  final other = z.timeZoneOffset != l.$1.timeZoneOffset;
  final next = z.day != zoneTime(r.to, now)!.day ? tr(' tomorrow') : '';
  return '${clock(z)}–${clock(y)}$next${other ? tr(' in {0}', [r.to.place]) : ''}';
}

/// The moment [t] on the airport's own clock, daylight saving included.
DateTime? zoneTime(Airport a, DateTime t) {
  if (a.tz.isEmpty) return null;
  try {
    return tz.TZDateTime.from(t, tz.getLocation(a.tz));
  } catch (_) {
    return null;
  }
}

/// A time read from a ticket, "18:35", on the airport's clock and on the day
/// that puts it closest to [near].
DateTime? ticketTime(Airport a, String hhmm, DateTime near) {
  final m = RegExp(r'^(\d{1,2}):(\d{2})$').firstMatch(hhmm);
  if (m == null || a.tz.isEmpty) return null;
  final n = zoneTime(a, near);
  if (n == null) return null;
  DateTime? best;
  for (final d in const [-1, 0, 1]) {
    final t = tz.TZDateTime(tz.getLocation(a.tz), n.year, n.month, n.day + d,
        int.parse(m[1]!), int.parse(m[2]!));
    if (best == null ||
        t.difference(near).abs() < best.difference(near).abs()) {
      best = t;
    }
  }
  return best;
}

/// The moment a clock shows [day] ("2026-12-24") and [hhmm] at an airport.
DateTime? airportMoment(Airport a, String day, String hhmm) {
  final d = DateTime.tryParse('$day $hhmm');
  if (d == null || a.tz.isEmpty) return null;
  return tz.TZDateTime(tz.getLocation(a.tz), d.year, d.month, d.day, d.hour, d.minute);
}

/// "About 20 min late by your ticket". Reaching the gate takes some minutes
/// after landing, so those are added.
String lateText(Airport to, String ticket, DateTime landing) {
  final gate = landing.add(const Duration(minutes: 8));
  final t = ticketTime(to, ticket, gate);
  if (t == null) return '';
  final m = gate.difference(t).inMinutes, five = (m.abs() / 5).round() * 5;
  if (five < 10) return tr('About on time by your ticket ({0})', [ticket]);
  return tr('About {0} {1} by your ticket ({2})', [leftText(Duration(minutes: five)), m > 0 ? tr('late') : tr('early'), ticket]);
}

String leftText(Duration d) => d.inMinutes < 60
    ? tr('{0} min', [d.inMinutes])
    : d.inMinutes % 60 == 0 ? tr('{0} h', [d.inHours]) : tr('{0} h {1} min', [d.inHours, d.inMinutes % 60]);
const _months = ['January', 'February', 'March', 'April', 'May', 'June', 'July', 'August',
  'September', 'October', 'November', 'December'];
const _short = ['Jan', 'Feb', 'Mar', 'Apr', 'May (short)', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
const _days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
String dayText(DateTime d) => '${d.day} ${tr(_months[d.month - 1])} ${d.year}';
String shortDay(DateTime d) => '${tr(_days[d.weekday - 1])} ${d.day} ${tr(_short[d.month - 1]).replaceAll(' (short)', '')}';
/// The same moment on the clock of this phone. A time with a zone has its own
/// toLocal(), and that one gives world time.
DateTime phoneTime(DateTime t) => DateTime.fromMillisecondsSinceEpoch(t.millisecondsSinceEpoch);

String clock(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// The lock stays open for a few minutes while a file or the camera is used.
void waitForReturn() => store.awayUntil = DateTime.now().add(const Duration(minutes: 5));

/// Opens a page above the one that is in front: inside the bar of the app, or
/// over a page that fills the whole screen.
void go(Widget page) => _front.push(MaterialPageRoute<void>(builder: (_) => page));

NavigatorState get _front {
  final whole = nav.currentContext == null ? null : Navigator.maybeOf(nav.currentContext!, rootNavigator: true);
  return whole != null && whole != nav.currentState && whole.canPop() ? whole : nav.currentState!;
}

/// Back to the first page, also from one that fills the whole screen.
void goHome() {
  final whole = nav.currentContext == null ? null : Navigator.maybeOf(nav.currentContext!, rootNavigator: true);
  if (whole != null && whole != nav.currentState) whole.popUntil((r) => r.isFirst);
  nav.currentState?.popUntil((r) => r.isFirst);
}

/// A short word at the bottom. It leaves by itself, by its X, or by a swipe.
void _banner(String s, {int seconds = 4, VoidCallback? back}) {
  final c = nav.currentContext;
  if (c == null) return;
  ScaffoldMessenger.maybeOf(c)
    ?..clearSnackBars()
    ..showSnackBar(SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: pal.ink,
        duration: Duration(seconds: seconds),
        persist: false,
        dismissDirection: DismissDirection.horizontal,
        showCloseIcon: true,
        closeIconColor: pal.surface,
        width: MediaQuery.sizeOf(c).width > 640 ? 520 : null,
        content: Text(s, style: txt(15, w: 600, c: pal.surface)),
        action: back == null ? null : SnackBarAction(label: tr('Undo'), textColor: pal.surface, onPressed: back)));
}

/// Says what was just taken away or changed, with a way back.
void sayUndo(String s, VoidCallback back) => _banner(s, seconds: 5, back: back);

/// Follows something, or stops doing so with a way back.
void toggleFav(FavKind k, String id) {
  final f = store.fav(k, id);
  final at = f == null ? 0 : store.favs.indexOf(f);
  store.toggle(k, id);
  if (f == null) {
    say(tr('Added to your favourites'));
  } else {
    sayUndo(tr('Removed from your favourites'), () => store.change(() => store.favs.insert(at.clamp(0, store.favs.length), f)));
  }
}

void say(String s) => _banner(s);
