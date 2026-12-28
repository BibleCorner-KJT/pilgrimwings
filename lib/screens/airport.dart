// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'metro.dart';
import '../radio.dart';
import '../i18n.dart';
import '../app.dart';
import '../geo.dart';
import '../live.dart';
import '../looks.dart';
import '../map_view.dart';
import '../offline.dart';
import '../store.dart';
import '../widgets.dart';
import '../world.dart';
import 'board.dart';
import 'trips.dart';
import 'flight.dart';
import 'gate.dart';
import 'map_screen.dart';
import 'timeline.dart';

/// Roughly when a departed flight took off, from how far it has got. Climbing
/// out is slower than cruising, so a few minutes are added.
String leftAgo(double km, double? speedKt) {
  if (km < 25) return tr('Just left');
  final kmh = ((speedKt ?? 400) * 1.852).clamp(250, 1000);
  final min = (km / kmh * 60 + 4).round();
  final m = min < 20 ? min : (min / 5).round() * 5;
  return m < 60 ? tr('left {0} min ago', [m]) : tr('left {0} ago', [leftText(Duration(minutes: m))]);
}

/// Usual time in the air plus taxiing, to the nearest five minutes.
String flightTime(double km) =>
    leftText(Duration(minutes: ((km / 800 * 60 + 30) / 5).round() * 5));

class AirportScreen extends StatefulWidget {
  final Airport a;

  /// 0 opens on arriving flights, 1 on leaving ones.
  final int startSide;
  const AirportScreen(this.a, {super.key, this.startSide = 0});
  @override
  State<AirportScreen> createState() => _AirportScreenState();
}

class _AirportScreenState extends State<AirportScreen> {
  Weather? wx;
  bool wxDone = false, loaded = false, allPlaces = false;
  late final places = offline.routes.from(a.icao);
  late int side = widget.startSide;
  Timer? _t;
  Airport get a => widget.a;

  @override
  void initState() {
    super.initState();
    live.weather(a).then((w) {
      if (mounted) setState(() { wx = w; wxDone = true; });
    });
    _load();
    _t = Timer.periodic(const Duration(seconds: 30), (_) => _load());
  }

  Future<void> _load() async {
    await live.around(a.at, 250);
    if (mounted) setState(() => loaded = true);
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  String? get localTime {
    final t = zoneTime(a, DateTime.now());
    return t == null ? null : clock(t);
  }

  List<Aircraft> _arriving() {
    final l = live.planes.values
        .where((p) => live.routeOf(p)?.to.icao == a.icao)
        .toList();
    double d(Aircraft p) => distanceKm(p.at, a.at);
    l.sort((x, y) => d(x).compareTo(d(y)));
    return l;
  }

  List<Aircraft> _leaving() {
    final l = live.planes.values
        .where((p) => live.routeOf(p)?.from.icao == a.icao)
        .toList();
    double d(Aircraft p) => distanceKm(p.at, a.at);
    l.sort((x, y) => d(x).compareTo(d(y)));
    return l;
  }

  List<Aircraft> _ground() {
    final l = live.planes.values
        .where((p) => p.onGround && distanceKm(p.at, a.at) < 7)
        .toList();
    int rank(Aircraft p) => (p.speedKt ?? 0) > 3 ? 0 : p.callsign.isNotEmpty ? 1 : 2;
    l.sort((x, y) => rank(x).compareTo(rank(y)));
    return l;
  }

  static const _spots = {
    'A388': 'Airbus A380', 'B74': 'Boeing 747', 'A124': 'Antonov An-124',
    'military': 'Military', 'emergency': 'Emergency signal'
  };

  String _note(Aircraft p) {
    final here = p.atTime(DateTime.now());
    if (p.onGround) return distanceKm(here, a.at) < 8 ? tr('At the airport') : tr('On the ground');
    if (side == 1) return leftAgo(distanceKm(here, a.at), p.speedKt);
    final left = live.routeOf(p)?.timeLeft(p, here);
    return left == null ? tr('In the air') : tr('in {0}', [leftText(left)]);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([live, store]),
      builder: (context, _) {
        final on = store.fav(FavKind.airport, a.icao) != null;
        final rows = side == 0 ? _arriving() : side == 1 ? _leaving() : _ground();
        final fav = store.fav(FavKind.airport, a.icao);
        final top = MediaQuery.paddingOf(context).top;
        final w = wx;
        return Scaffold(
            backgroundColor: pal.surface,
            body: ListView(padding: EdgeInsets.zero, children: [
              Container(
                  height: 300 + top,
                  color: pal.land,
                  child: Stack(children: [
                    Positioned(
                        right: 12, top: top + 20, bottom: 20,
                        width: math.min(260, MediaQuery.sizeOf(context).width * .58),
                        child: Semantics(
                            label: tr('Runway layout'),
                            child: CustomPaint(
                                painter: RunwayPainter(a, pal, w?.windDir)))),
                    Positioned(
                        left: 16, right: 16, top: top + 12,
                        child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              SquareButton(Icons.arrow_back_rounded, tr('Back'),
                                  () => Navigator.of(context).pop()),
                              SquareButton(
                                  on ? Icons.star_rounded : Icons.star_outline_rounded,
                                  on ? tr('Remove from favourites') : tr('Add to favourites'),
                                  () => toggleFav(FavKind.airport, a.icao),
                                  on: on),
                            ])),
                    Positioned(
                        left: 20, bottom: 18,
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                                Text(a.code, style: figure(56, h: 1.05)),
                                const SizedBox(width: 10),
                                Padding(
                                    padding: const EdgeInsets.only(bottom: 12),
                                    child: Flag(world.countryCode(a.country), width: 36)),
                              ]),
                              SizedBox(
                                  width: 190,
                                  child: Text(a.shortName,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: txt(18, w: 700, h: 1.2))),
                              const SizedBox(height: 2),
                              Text('${a.place}, ${world.country(a.country)}',
                                  style: txt(15, w: 600, c: pal.muted)),
                            ])),
                  ])),
              Center(
                  child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 680),
                      child: Padding(
                          padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Stats([
                                  (tr('Weather'), w == null
                                      ? (!store.weather ? tr('Off') : wxDone ? tr('Not reported') : '…')
                                      : '${_temp(w)} ${tr(w.sky)}'),
                                  if (w?.windKmh != null) (tr('Wind'), _wind(w!)),
                                  if (localTime != null) (tr('Local time'), localTime!),
                                ]),
                                const SizedBox(height: 14),
                                MapLevel(a),
                                if (world.mapped.contains(a.icao)) ...[
                                  const SizedBox(height: 10),
                                  BigButton('Find my gate', () => go(GateScreen(a)),
                                      quiet: true, icon: Icons.door_front_door_outlined),
                                ],
                                Boards(a),
                                Heading(tr('Seen live')),
                                Segments(const ['Arriving', 'Leaving', 'Ground'], side,
                                    (i) => setState(() => side = i)),
                                const SizedBox(height: 4),
                                if (side == 2)
                                  for (final p in rows.take(80))
                                    PlaneRow(p,
                                        right: (p.speedKt ?? 0) > 3 ? tr('Taxiing') : tr('Parked'))
                                else
                                  for (final p in rows.take(60))
                                    _Row(p, side == 0, _note(p)),
                                if (rows.isEmpty)
                                  Padding(
                                      padding: const EdgeInsets.symmetric(vertical: 24),
                                      child: Text(
                                          !loaded
                                              ? tr('Looking for flights')
                                              : live.problem ??
                                                  (side == 2
                                                      ? tr('No aircraft with its transmitter on is heard on the ground here.')
                                                      : tr('No flights with a known route right now.')),
                                          style: txt(16, c: pal.muted))),
                                const SizedBox(height: 10),
                                Text(
                                    side == 2 ? tr('Parked aircraft usually switch their transmitter off, so many are missing.') : tr('Live flights within about {0}. Timetables and the gate of each flight are not free data, so they are not shown.', [distText(460)]),
                                    style: txt(14, c: pal.muted)),
                                const Heading('Tell me when one comes near'),
                                Wrap(spacing: 8, runSpacing: 8, children: [
                                  for (final e in _spots.entries)
                                    Chip2(e.value, fav?.spot.contains(e.key) ?? false, () {
                                      store.change(() {
                                        var f = store.fav(FavKind.airport, a.icao);
                                        if (f == null) {
                                          store.favs.add(f = Favourite(FavKind.airport, a.icao));
                                        }
                                        if (!f.spot.remove(e.key)) f.spot.add(e.key);
                                      });
                                      Native.askNotify();
                                    }),
                                ]),
                                const SizedBox(height: 6),
                                Text(tr('Within about 60 km, while PilgrimWings is open.'),
                                    style: txt(14, c: pal.muted)),
                                const SizedBox(height: 14),
                                MetroButton(a),
                                const SizedBox(height: 10),
                                BigButton('Search a route from here',
                                    () => go(RouteScreen(from: a)),
                                    quiet: true, icon: Icons.alt_route_rounded),
                                if (places.isNotEmpty) ...[
                                  Heading(tr('Direct flights to {0} airports', [places.length])),
                                  Text(tr('Usual flight time, worked out from the distance. The public route list may include seasonal or ended flights.'),
                                      style: txt(14, c: pal.muted)),
                                  for (final (code, lines) in places.take(allPlaces ? 400 : 6))
                                    if (offline.airport(code) case final to?)
                                      _PlaceRow(a, to, lines),
                                  if (places.length > 6)
                                    Padding(
                                        padding: const EdgeInsets.only(top: 12),
                                        child: BigButton(allPlaces ? tr('Show fewer') : tr('Show all'),
                                            () => setState(() => allPlaces = !allPlaces),
                                            quiet: true)),
                                ],
                                const Heading('Airport'),
                                Stats([
                                  (tr('Codes'), [a.iata, a.icao].where((s) => s.isNotEmpty).join(' ')),
                                  (tr('Height'), heightText(a.elevM)),
                                  (tr('Runways'), '${a.runways.length}'),
                                ]),
                                const SizedBox(height: 8),
                                for (final r in a.runways)
                                  Container(
                                      constraints: const BoxConstraints(minHeight: 48),
                                      decoration: BoxDecoration(
                                          border: Border(bottom: BorderSide(color: pal.line))),
                                      child: Row(children: [
                                        Expanded(
                                            child: Text([r.a, r.b].where((s) => s.isNotEmpty).join(' / '),
                                                style: figure(16))),
                                        Text(
                                            heightText(r.lengthM),
                                            style: txt(16)),
                                      ])),
                                if (AirRadio.ready(() { if (mounted) setState(() {}); })?.of(a) case final f? when f.isNotEmpty) ...[
                                  const Heading('Radio'),
                                  for (final (k, n, m) in f.take(14))
                                    Container(
                                        constraints: const BoxConstraints(minHeight: 48),
                                        padding: const EdgeInsets.symmetric(vertical: 6),
                                        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
                                        child: Row(children: [
                                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                            Text(k, style: txt(16)),
                                            if (n.isNotEmpty && n != k) Text(n, style: txt(14, c: pal.muted)),
                                          ])),
                                          Text('${AirRadio.mhz(m)} MHz', style: figure(16)),
                                        ])),
                                  const SizedBox(height: 6),
                                  Text(tr('For air band radios, not for flying. In some countries listening is not allowed.'), style: txt(14, c: pal.muted)),
                                ],
                                if (w != null) ...[
                                  const Heading('Weather report'),
                                  if (w.visibility.isNotEmpty)
                                    Text(tr('Visibility {0}', [w.visibility]), style: txt(16)),
                                  if (w.pressure != null)
                                    Text(tr('Pressure {0} hPa', [w.pressure!.round()]), style: txt(16)),
                                  const SizedBox(height: 6),
                                  SelectableText(w.raw,
                                      style: figure(13, c: pal.muted, bold: false)),
                                ],
                                const SizedBox(height: 20),
                                BigButton(
                                    world.mapped.contains(a.icao)
                                        ? tr('Airport map with terminals')
                                        : tr('Show on map'), () {
                                  selected.value = null;
                                  tab.value = 0;
                                  nav.currentState!.popUntil((r) => r.isFirst);
                                  chosenAirport.value = null;
                                  following.value = false;
                                  mainCamera.show(a.at,
                                      zoom: world.mapped.contains(a.icao) ? 13.2 : 11.5);
                                  mapExtra.value = null;
                                }, quiet: true, icon: Icons.map_outlined),
                              ])))),
            ]));
      });

  String _temp(Weather w) => w.tempC == null
      ? ''
      : tempText(w.tempC!);
  String _wind(Weather w) {
    if (w.windKmh! < 2) return tr('Calm');
    final v = kmhText(w.windKmh!);
    return w.windDir == null ? v : '${compass(w.windDir!)} $v';
  }
}

class _Row extends StatelessWidget {
  final Aircraft p;
  final bool arriving;
  final String note;
  const _Row(this.p, this.arriving, this.note);

  @override
  Widget build(BuildContext context) {
    final r = live.routeOf(p)!;
    final other = arriving ? r.from : r.to;
    return InkWell(
        onTap: () => go(FlightScreen(p)),
        child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            decoration:
                BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
            child: Row(children: [
              SizedBox(
                  width: 44,
                  child: PlaneIcon(offline.shapeFor(p.type, p.category),
                      size: 32, color: colorOf(p))),
              const SizedBox(width: 8),
              Expanded(
                  child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(other.place,
                        maxLines: 1, overflow: TextOverflow.ellipsis, style: txt(16, w: 700)),
                    Text(
                        '${offline.airlineOf(p.callsign)?.name ?? ''} ${offline.flightLabel(p.callsign)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: txt(14, c: pal.muted)),
                  ])),
              if (hasBadge(p.callsign)) AirlineFin(p.callsign, size: 26),
              const SizedBox(width: 10),
              Text(note, style: txt(14, w: 700, c: pal.accent)),
            ])));
  }
}

class _PlaceRow extends StatelessWidget {
  final Airport from, to;
  final List<String> lines;
  const _PlaceRow(this.from, this.to, this.lines);

  @override
  Widget build(BuildContext context) => InkWell(
      onTap: () => go(AirportScreen(to)),
      child: Container(
          constraints: const BoxConstraints(minHeight: 60),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration:
              BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
          child: Row(children: [
            SizedBox(width: 62, child: Text(to.code, style: figure(17))),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(to.place,
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: txt(16, w: 700)),
                  Text(
                      {for (final l in lines) offline.airlines[l]?.name ?? l}.take(5).join(', '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: txt(14, c: pal.muted)),
                ])),
            const SizedBox(width: 8),
            Text(flightTime(distanceKm(from.at, to.at)),
                style: txt(14, w: 600, c: pal.muted)),
          ])));
}

/// The airport's real runways to scale, north up, with the wind blowing
/// across them.
class RunwayPainter extends CustomPainter {
  final Airport a;
  final Pal p;
  final int? wind;
  RunwayPainter(this.a, this.p, this.wind);

  @override
  void paint(Canvas canvas, Size size) {
    final k = math.cos(a.lat * math.pi / 180);
    final rs = [for (final r in a.runways) if (r.from != null && r.to != null) r];
    Offset m(LatLon q) =>
        Offset((q.lon - a.lon) * 111320 * k, -(q.lat - a.lat) * 111320);
    if (rs.isNotEmpty) {
      var box = Rect.fromPoints(m(rs.first.from!), m(rs.first.to!));
      for (final r in rs) {
        box = box.expandToInclude(Rect.fromPoints(m(r.from!), m(r.to!)));
      }
      final s = math.min(size.width / math.max(box.width, 600),
          size.height / math.max(box.height, 600)) * .9;
      Offset at(LatLon q) =>
          size.center(Offset.zero) + (m(q) - box.center) * s;
      for (final r in rs) {
        final f = at(r.from!), t = at(r.to!);
        canvas.drawLine(f, t, Paint()
          ..color = p.sea
          ..strokeWidth = 15
          ..strokeCap = StrokeCap.butt);
      }
      for (final r in rs) {
        final f = at(r.from!), t = at(r.to!), d = (t - f).distance;
        for (var i = 8.0; i < d - 14; i += 16) {
          canvas.drawLine(Offset.lerp(f, t, i / d)!, Offset.lerp(f, t, (i + 8) / d)!,
              Paint()
                ..color = p.ink
                ..strokeWidth = 1.6);
        }
      }
    }
    if (wind != null) {
      canvas.save();
      canvas.translate(24, size.height * .3);
      canvas.rotate((wind! + 180) * math.pi / 180);
      canvas.drawPath(
          Path()
            ..moveTo(0, 22)
            ..lineTo(0, -20)
            ..moveTo(-8, -10)
            ..lineTo(0, -21)
            ..lineTo(8, -10),
          Paint()
            ..color = p.accent
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4
            ..strokeCap = StrokeCap.round
            ..strokeJoin = StrokeJoin.round);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(RunwayPainter o) => o.a != a || o.p != p || o.wind != wind;
}
