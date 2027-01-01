// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../ground.dart';
import '../i18n.dart';
import '../app.dart';
import '../geo.dart';
import '../live.dart';
import '../looks.dart';
import '../map_view.dart';
import '../me.dart';
import '../offline.dart';
import '../planet.dart';
import '../store.dart';
import '../widgets.dart';
import '../world.dart';
import 'airport.dart';
import 'find.dart';
import 'flight.dart';
import 'gate.dart';
import 'lists.dart';
import 'onboard.dart';
import 'timeline.dart';
import 'aloft.dart';
import 'menu.dart';
import '../replay.dart';
import '../ruler.dart';

/// Shared so other screens can point the map somewhere.
late MapCamera mainCamera;

/// The same, or null before the app has made it.
MapCamera? get bigCamera {
  try {
    return mainCamera;
  } on Error {
    return null;
  }
}
final selected = ValueNotifier<Aircraft?>(null);

/// The first page. Its number comes last because the map has always been 0.
const homeTab = 4, tripsTab = 3;
final tab = ValueNotifier<int>(homeTab);

/// The airport whose small card is open, and whether the map stays with the
/// selected plane.
final chosenAirport = ValueNotifier<Airport?>(null);
final following = ValueNotifier<bool>(false);

MapCamera firstCamera() {
  if (store.viewLat != null) {
    return MapCamera(LatLon(store.viewLat!, store.viewLon!), store.viewZoom!)..globe = store.globe;
  }
  // The clock's time zone gives a fair first guess without asking for location.
  final lon = DateTime.now().timeZoneOffset.inMinutes / 4;
  return MapCamera(LatLon(43, lon.clamp(-170, 170).toDouble()), 6)..globe = store.globe;
}

/// Zooms out so that planes far away can be seen too.
void seeTheWorld() {
  following.value = false;
  selected.value = null;
  chosenAirport.value = null;
  if (mainCamera.zoom > 2.6) mainCamera.look(mainCamera.mid, 2.6);
}

void showOnMap(Aircraft a) {
  chosenAirport.value = null;
  selected.value = a;
  tab.value = 0;
  goHome();
  mainCamera.coveredBelow = 260;
  mainCamera.show(a.at, zoom: mainCamera.zoom < 6 ? 6 : mainCamera.zoom);
}

/// For the test pictures: only Android has satellites.
bool meButton = false;

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});
  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> with WidgetsBindingObserver {
  Timer? _soon, _keep, _place, _here;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    mainCamera.addListener(_looking);
    filter.addListener(_looking);
    store.addListener(_weather);
    me.addListener(_placed);
    _here = Timer.periodic(const Duration(seconds: 5), (_) {
      if (me.on && mounted && tab.value == 0 && ModalRoute.of(context)?.isCurrent != false) me.look();
    });
    if (!live.paused) {
      store.aside('planes').then((s) { if (s != null) live.recall(s); });
      _keep = Timer.periodic(const Duration(seconds: 60), (_) => _remember());
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _load();
      _weather();
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    mainCamera.removeListener(_looking);
    filter.removeListener(_looking);
    store.removeListener(_weather);
    me.removeListener(_placed);
    _here?.cancel();
    _soon?.cancel();
    _keep?.cancel();
    _place?.cancel();
    live.rest();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      watcher.again();
      _load();
    } else if (s == AppLifecycleState.paused || s == AppLifecycleState.hidden) {
      live.rest();
      store.flush();
      if (_place?.isActive ?? false) store.save();
      _remember();
    }
  }

  void _remember() {
    if (!live.paused && live.planes.isNotEmpty) store.setAside('planes', live.remember());
  }

  void _load() {
    if (!mounted) return;
    final (w, h) = mainCamera.halfKm;
    live.watch(mainCamera.centre, w, h);
    live.fleet(filter.worldwide ? filter.fleet : const {});
  }

  /// While the map moves, what is needed is worked out a few times a second.
  void _looking() => _soon ??= Timer(const Duration(milliseconds: 250), () {
        _soon = null;
        _load();
      });

  void _moved() {
    final c = mainCamera.centre;
    store.viewLat = c.lat;
    store.viewLon = c.lon;
    store.viewZoom = mainCamera.zoom;
    _place?.cancel();
    _place = Timer(const Duration(seconds: 3), store.save);
    _weather();
  }

  /// Weather for the larger airports on screen, once the map stands still.
  Future<void> _weather() async {
    if (!store.layers.contains('weather') || !store.weather || mainCamera.zoom < 3.2) return;
    final area = Offset.zero & mainCamera.size;
    final l = [
      for (final a in offline.airports)
        if (BasePainter.showsAirport(a, mainCamera.zoom) &&
            (a.size == 3 || BasePainter.isHub(a)) &&
            area.contains(mainCamera.toScreen(a.pos)))
          a
    ]..sort((x, y) => (BasePainter.isHub(y) ? 1 : 0) - (BasePainter.isHub(x) ? 1 : 0));
    await live.weatherMany(l.take(40));
    mapRedraw.value++;
  }

  void _pick(Aircraft a) {
    chosenAirport.value = null;
    if (a != selected.value) following.value = false;
    selected.value = a;
  }

  /// Where am I? On, then back to the middle, and off when it is there already.
  Future<void> _me() async {
    final h = MyFix.fresh(DateTime.now());
    if (me.on && h != null && distanceKm(mainCamera.centre, h.at) > mainCamera.halfKm.$1 * .15) return _toMe();
    me.turn(!me.on);
    setState(() => _find = me.on);
    if (me.on) say(tr('Looking for your place. Under the open sky it takes a few seconds, inside some minutes.'));
  }

  bool _find = false;
  void _toMe() {
    final h = MyFix.fresh(DateTime.now());
    if (h == null) return;
    following.value = false;
    mainCamera.show(h.at, zoom: math.max(mainCamera.zoom, 12));
    _moved();
  }

  void _placed() {
    if (!mounted) return;
    if (me.note.isNotEmpty && _find) say(me.note);
    if (_find && (MyFix.here != null || !me.on)) {
      _find = false;
      if (me.on) _toMe();
    }
    setState(() {});
    mapRedraw.value++;
  }

  /// Flat or round.
  void _turn() {
    store.change(() => store.globe = !store.globe);
    mainCamera.globe = store.globe;
    // Up close both look the same: go far enough to see it.
    if (store.globe && mainCamera.zoom > 4.4) mainCamera.look(mainCamera.mid, 2.4);
    setState(() {});
    _moved();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([selected, live, filter, chosenAirport, following, mapExtra, ruler]),
      builder: (context, _) {
        final wide = MediaQuery.sizeOf(context).width > 760;
        final measuring = ruler.value != null;
        final a = measuring ? null : selected.value, port = a == null && !measuring ? chosenAirport.value : null;
        mainCamera.coveredBelow = a != null && !wide ? 320 : port != null && !wide ? 305 : measuring && !wide ? 210 : Replay.on != null && !wide ? 190 : 0;
        return Stack(children: [
          Positioned.fill(
              child: MapView(mainCamera,
                  selected: a,
                  onPlane: _pick,
                  follow: following.value,
                  onDragged: () => following.value = false,
                  onAirport: (p) {
                    selected.value = null;
                    following.value = false;
                    chosenAirport.value = p;
                  },
                  extra: mapExtra,
                  onGate: (p, g) => go(GateScreen(p, gate: g)),
                  onEmpty: () {
                    selected.value = null;
                    chosenAirport.value = null;
                    following.value = false;
                  },
                  onMoved: _moved)),
          Positioned(
              left: 16,
              right: 16,
              top: 0,
              child: SafeArea(
                  child: Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Align(
                          alignment: Alignment.topLeft,
                          child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 520),
                              child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(children: [
                                      Expanded(
                                          child: Material(
                                              color: pal.surface,
                                              elevation: 3,
                                              shadowColor: Colors.black45,
                                              borderRadius: BorderRadius.circular(16),
                                              child: InkWell(
                                                  borderRadius: BorderRadius.circular(16),
                                                  onTap: () => go(const FindScreen()),
                                                  child: Container(
                                                      height: 50,
                                                      padding: const EdgeInsets.symmetric(
                                                          horizontal: 16),
                                                      child: Row(children: [
                                                        Icon(Icons.search_rounded,
                                                            color: pal.muted),
                                                        const SizedBox(width: 12),
                                                        Expanded(
                                                            child: Text(
                                                                tr('Flight, airport or airline'),
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow.ellipsis,
                                                                style: txt(16,
                                                                    c: pal.muted)))
                                                      ]))))),
                                      const SizedBox(width: 10),
                                      SquareButton(Icons.layers_outlined, tr('Map options'),
                                          () => go(const MapOptions()), badge: filter.count),
                                    ]),
                                    const SizedBox(height: 10),
                                    // In the air one's own numbers matter more than those of the map.
                                    if (AloftNow.of(DateTime.now()) != null) ...[const AloftStrip(), const SizedBox(height: 6), _status(aloft: true)] else _status(),
                                    const GroundFilter(),
                                    if (mapExtra.value != null && Replay.on == null)
                                      Padding(
                                          padding: const EdgeInsets.only(top: 8),
                                          child: BigButton('Done', () => mapExtra.value = null,
                                              icon: Icons.close_rounded)),
                                  ])))))),
          if (a != null)
            Align(
                alignment: wide ? Alignment.bottomLeft : Alignment.bottomCenter,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Padding(
                        padding: EdgeInsets.all(wide ? 16 : 0),
                        child: FlightCard(a, rounded: wide)))),
          if (port != null)
            Align(
                alignment: wide ? Alignment.bottomLeft : Alignment.bottomCenter,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Padding(
                        padding: EdgeInsets.all(wide ? 16 : 0),
                        child: AirportCard(port, key: ValueKey(port.icao), rounded: wide)))),
          if (!measuring && a == null && port == null && Replay.on != null)
            Align(
                alignment: wide ? Alignment.bottomLeft : Alignment.bottomCenter,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: const Padding(padding: EdgeInsets.all(12), child: ReplayCard()))),
          if (measuring)
            Align(
                alignment: wide ? Alignment.bottomLeft : Alignment.bottomCenter,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Padding(padding: const EdgeInsets.all(12), child: RulerCard(globe: mainCamera.globe, turn: wide ? null : _turn)))),
          Positioned(
              right: 16,
              bottom: wide || (a == null && port == null)
                  ? 24
                  // The card is taller when the person reads large letters.
                  : (a == null ? 335 : 350) * MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 1.7),
              child: Column(children: [
                if (a == null && port == null && !measuring && Replay.on == null && (isPhone || meButton) && AloftNow.of(DateTime.now()) == null) ...[
                  SquareButton(me.on ? Icons.my_location_rounded : Icons.location_searching_rounded, tr('Where am I?'), _me, on: me.on),
                  const SizedBox(height: 8),
                ],
                if (a == null && port == null && (wide || !measuring && Replay.on == null)) ...[
                  SquareButton(mainCamera.globe ? Icons.map_outlined : Icons.public_rounded, tr(mainCamera.globe ? 'Flat map' : 'Globe'), _turn),
                  if (!measuring) ...[
                    const SizedBox(height: 8),
                    SquareButton(Icons.straighten_rounded, tr('Measure a distance'), () {
                      selected.value = null;
                      chosenAirport.value = null;
                      following.value = false;
                      ruler.value = const [];
                    }),
                  ],
                  if (wide) const SizedBox(height: 8),
                ],
                if (a != null) ...[
                  SquareButton(Icons.my_location_rounded,
                      following.value ? tr('Stop following on the map') : tr('Keep this plane in the middle'),
                      () {
                    following.value = !following.value;
                    if (following.value) mainCamera.show(a.atTime(DateTime.now()));
                  }, on: following.value),
                  const SizedBox(height: 8),
                ],
                if (wide) ...[
                  SquareButton(Icons.add_rounded, tr('Zoom in'), () {
                    mainCamera.look(mainCamera.mid, mainCamera.zoom + .8);
                    _moved();
                  }),
                  const SizedBox(height: 8),
                  SquareButton(Icons.remove_rounded, tr('Zoom out'), () {
                    mainCamera.look(mainCamera.mid, mainCamera.zoom - .8);
                    _moved();
                  }),
                ],
              ])),
        ]);
      });

  Widget _status({bool aloft = false}) {
    final fleet = filter.worldwide && filter.fleet.isNotEmpty
        ? tr('{0} {1}planes found{2}', [thousands(live.planes.values.where(filter.shows).length), filter.airlines.length == 1 ? '${offline.airlines[filter.airlines.first]?.name ?? ''} ' : '', live.fleetDone < live.fleetTotal ? tr(', still looking') : ''])
        : null;
    final String? s = live.problem ??
        fleet ??
        // Said only while there is nothing to see yet.
        (live.filling && live.planes.isEmpty
            ? tr('Loading planes')
            : live.partial && mainCamera.zoom < 5
                ? tr('Zoom in to see every plane')
                : null);
    final n = live.planes.values.where((a) => !a.onGround).length;
    final open = store.count;
    return ListenableBuilder(
        listenable: planet,
        builder: (_, __) => Semantics(
            button: true,
            expanded: open,
            child: Material(
                color: pal.surface,
                borderRadius: BorderRadius.circular(12),
                child: InkWell(
                    borderRadius: BorderRadius.circular(12),
                    onTap: () {
                      setState(() => store.count = !open);
                      store.soon();
                    },
                    child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
                          if (s != null && (!aloft || live.problem != null || fleet != null)) Text(s, style: txt(14, w: 600)),
                          // How many there are on the whole earth stands here always.
                          Row(mainAxisSize: MainAxisSize.min, children: [
                            Flexible(child: FittedBox(fit: BoxFit.scaleDown, child: Text(worldCount(DateTime.now()), maxLines: 1, style: txt(14, w: 700)))),
                            const SizedBox(width: 4),
                            Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded, size: 20, color: pal.muted),
                          ]),
                          if (open) ...[
                            if (fleet == null && n > 0) Text(tr('{0} planes in the air on your map', [thousands(n)]), style: txt(14, w: 600)),
                            const SizedBox(height: 2),
                            ConstrainedBox(constraints: const BoxConstraints(maxWidth: 360), child: Text(worldTruth(), style: txt(13.5, c: pal.muted))),
                          ],
                        ]))))));
  }
}

/// Buttons that leave only some signs on the map of an airport.
class GroundFilter extends StatelessWidget {
  const GroundFilter({super.key});

  static Airport? _here() {
    if (mainCamera.zoom < 13.6) return null;
    Airport? best;
    var near = 2.2e-4;
    for (final a in offline.airports) {
      if (a.size < 2 || !world.mapped.contains(a.icao)) continue;
      final d = (a.pos - mainCamera.mid).distance;
      if (d < near) {
        near = d;
        best = a;
      }
    }
    return best;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([mainCamera, mapRedraw, groundOnly]),
      builder: (_, __) {
        final a = _here(), m = a == null ? null : world.airMap(a.icao, () => mapRedraw.value++);
        final kinds = [
          for (final k in const ['wc', 'food', 'duty', 'exit', 'park', 'pass', 'check', 'bags', 'train', 'water', 'pray', 'lounge', 'help', 'cash', 'taxi'])
            if (m?.places.any((p) => p.kind == k) ?? false) k
        ];
        if (kinds.isEmpty) return const SizedBox.shrink();
        return Padding(
            padding: const EdgeInsets.only(top: 8),
            child: SizedBox(
                height: 46,
                child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: kinds.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final k = kinds[i], on = groundOnly.value.contains(k);
                      return Semantics(
                          button: true,
                          selected: on,
                          child: Material(
                              color: on ? groundColours[k] : pal.surface,
                              elevation: 2,
                              shadowColor: Colors.black45,
                              borderRadius: BorderRadius.circular(23),
                              child: InkWell(
                                  borderRadius: BorderRadius.circular(23),
                                  onTap: () => groundOnly.value = on ? ({...groundOnly.value}..remove(k)) : {...groundOnly.value, k},
                                  child: Padding(
                                      padding: const EdgeInsetsDirectional.fromSTEB(8, 0, 14, 0),
                                      child: Row(children: [
                                        KindDot(k, size: 30),
                                        const SizedBox(width: 8),
                                        Text(tr(groundKinds[k]!.$1), style: txt(15, w: 700, c: on ? Colors.white : pal.ink)),
                                      ])))));
                    })));
      });
}

class FlightCard extends StatelessWidget {
  final Aircraft a;
  final bool rounded;
  const FlightCard(this.a, {super.key, this.rounded = false});

  @override
  Widget build(BuildContext context) {
    final here = a.atTime(DateTime.now());
    final r = live.routeOf(a), line = offline.airlineOf(a.callsign);
    final left = r?.timeLeft(a, here);
    final title = a.callsign.isEmpty
        ? (a.reg.isEmpty ? tr('Unnamed aircraft') : a.reg)
        : [if (line != null) line.name, offline.flightLabel(a.callsign)].join(' ');
    return Material(
        color: pal.surface,
        elevation: 12,
        shadowColor: Colors.black,
        borderRadius: rounded
            ? BorderRadius.circular(28)
            : const BorderRadius.vertical(top: Radius.circular(28)),
        child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    PlaneIcon(offline.shapeFor(a.type, a.category),
                        size: 40, color: colorOf(a)),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: txt(19, w: 700, h: 1.2)),
                          Text(
                              [
                                if (classOf(a) != 'airliner') tr(planeClasses[classOf(a)]!.$1),
                                offline.typeName(a.type)
                              ].join(', '),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: txt(15, c: pal.muted)),
                        ])),
                    if (hasBadge(a.callsign) &&
                        MediaQuery.textScalerOf(context).scale(1) < 1.25)
                      AirlineFin(a.callsign, size: 36),
                    IconButton(
                        tooltip: tr('Close'),
                        onPressed: () => selected.value = null,
                        icon: Icon(Icons.close_rounded, color: pal.muted)),
                  ]),
                  const SizedBox(height: 12),
                  if (a.emergency != null) EmergencyNote(a.emergency!),
                  if (r != null) ...[
                    RouteLine(r, r.progress(here), offline.shapeFor(a.type, a.category),
                        size: 30),
                    const SizedBox(height: 12),
                  ],
                  Stats([
                    if (left != null) (tr('Lands in about'), leftText(left)),
                    (tr('Altitude'), a.onGround ? tr('On ground') : altText(a.altFt)),
                    (tr('Speed'), speedText(a.speedKt)),
                    if (left == null) (tr('Climb'), a.onGround ? '–' : climbText(a.climbFpm)),
                  ]),
                  const SizedBox(height: 14),
                  if (!a.onGround) ...[
                    BigButton('On board: look out of the window', () => go(OnboardScreen(plane: a)),
                        quiet: true, icon: Icons.airline_seat_recline_normal_rounded),
                    const SizedBox(height: 10),
                  ],
                  Row(children: [
                    Expanded(
                        child: BigButton('Details', () => go(FlightScreen(a)))),
                    if (favOf(a) case final f?) ...[
                      const SizedBox(width: 10),
                      Expanded(child: FollowButton(f.$1, f.$2)),
                    ]
                  ]),
                ])));
  }
}

/// What a tapped airport is called, where it is, and its weather.
class AirportCard extends StatefulWidget {
  final Airport a;
  final bool rounded;
  const AirportCard(this.a, {super.key, this.rounded = false});
  @override
  State<AirportCard> createState() => _AirportCardState();
}

class _AirportCardState extends State<AirportCard> {
  Weather? w;
  @override
  void initState() {
    super.initState();
    live.weather(widget.a).then((x) {
      if (mounted) setState(() => w = x);
    });
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.a, t = zoneTime(a, DateTime.now());
    return Material(
        color: pal.surface,
        elevation: 12,
        shadowColor: Colors.black,
        borderRadius: widget.rounded
            ? BorderRadius.circular(28)
            : const BorderRadius.vertical(top: Radius.circular(28)),
        child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 16),
            child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(a.code, style: figure(34, h: 1.1)),
                    const SizedBox(width: 14),
                    Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Text(a.shortName,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: txt(18, w: 700, h: 1.2)),
                      const SizedBox(height: 3),
                      Row(children: [
                        Flag(world.countryCode(a.country), width: 24),
                        const SizedBox(width: 8),
                        Expanded(
                            child: Text('${a.place}, ${world.country(a.country)}',
                                maxLines: 2, style: txt(15, c: pal.muted))),
                      ]),
                    ])),
                    IconButton(
                        tooltip: tr('Close'),
                        onPressed: () => chosenAirport.value = null,
                        icon: Icon(Icons.close_rounded, color: pal.muted)),
                  ]),
                  const SizedBox(height: 10),
                  Row(children: [
                    if (w != null) ...[
                      SymbolIcon(w!.icon, size: 30),
                      const SizedBox(width: 8),
                      Expanded(child: Text(weatherText(w!), style: txt(16, w: 600))),
                    ] else
                      const Spacer(),
                    if (t != null) Text(tr('{0} there', [clock(t)]), style: txt(15, c: pal.muted)),
                  ]),
                  const SizedBox(height: 14),
                  MapLevel(a),
                  const SizedBox(height: 10),
                  if (world.mapped.contains(a.icao)) ...[
                    BigButton('Find my gate', () => go(GateScreen(a)),
                        quiet: true, icon: Icons.door_front_door_outlined),
                    const SizedBox(height: 10),
                  ],
                  Row(children: [
                    Expanded(child: BigButton('Flights', () => go(AirportScreen(a)))),
                    const SizedBox(width: 10),
                    Expanded(child: FollowButton(FavKind.airport, a.icao)),
                  ]),
                ])));
  }
}
