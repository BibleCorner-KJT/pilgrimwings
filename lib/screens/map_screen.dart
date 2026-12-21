import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../geo.dart';
import '../live.dart';
import '../map_view.dart';
import '../widgets.dart';
import 'airport.dart';
import 'find.dart';
import 'flight.dart';

/// Shared so other screens can point the map somewhere.
late MapCamera mainCamera;
final selected = ValueNotifier<Aircraft?>(null);
final tab = ValueNotifier<int>(0);

MapCamera firstCamera() {
  if (store.viewLat != null) {
    return MapCamera(LatLon(store.viewLat!, store.viewLon!), store.viewZoom!);
  }
  // The clock's time zone gives a fair first guess without asking for location.
  final lon = DateTime.now().timeZoneOffset.inMinutes / 4;
  return MapCamera(LatLon(43, lon.clamp(-170, 170).toDouble()), 4.6);
}

void showOnMap(Aircraft a) {
  selected.value = a;
  tab.value = 0;
  nav.currentState!.popUntil((r) => r.isFirst);
  mainCamera.coveredBelow = 260;
  mainCamera.show(a.at, zoom: mainCamera.zoom < 6 ? 6 : mainCamera.zoom);
}

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});
  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> with WidgetsBindingObserver {
  Timer? _timer, _soon;
  int _round = 0, _goOn = 0;
  bool _awake = true, _busy = false;
  DateTime _next = DateTime.fromMillisecondsSinceEpoch(0);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _timer = Timer.periodic(const Duration(seconds: 3), (_) => _load(timed: true));
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _soon?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    _awake = s == AppLifecycleState.resumed || s == AppLifecycleState.inactive;
    if (s == AppLifecycleState.resumed) _load();
  }

  /// A timed refresh never interrupts one that is still running, and wide
  /// views are refreshed less often, to stay within what the networks allow.
  Future<void> _load({bool timed = false}) async {
    if (!_awake || !mounted) return;
    if (timed && (_busy || DateTime.now().isBefore(_next))) return;
    final mine = ++_round;
    _busy = true;
    final from = timed ? _goOn : 0;
    var left = 0;
    final (w, h) = mainCamera.halfKm;
    try {
      left = await live.refresh(
          mainCamera.centre, w, h, () => mounted && mine == _round,
          from: from);
    } finally {
      if (mine == _round) {
        _busy = false;
        _goOn = left;
        final n = Live.circles(mainCamera.centre, w, h).length.clamp(1, Live.maxCircles);
        _next = DateTime.now().add(Duration(seconds: left > 0 ? 10 : 8 + n * 4));
      }
    }
  }

  void _moved() {
    _soon?.cancel();
    _soon = Timer(const Duration(milliseconds: 600), () {
      final c = mainCamera.centre;
      store.viewLat = c.lat;
      store.viewLon = c.lon;
      store.viewZoom = mainCamera.zoom;
      store.save();
      _load();
    });
  }

  void _pick(Aircraft a) => selected.value = a;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([selected, live, filter]),
      builder: (context, _) {
        final wide = MediaQuery.sizeOf(context).width > 760;
        final a = selected.value;
        mainCamera.coveredBelow = a != null && !wide ? 260 : 0;
        return Stack(children: [
          Positioned.fill(
              child: MapView(mainCamera,
                  selected: a,
                  onPlane: _pick,
                  onAirport: (p) => go(AirportScreen(p)),
                  onEmpty: () => selected.value = null,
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
                                                                'Flight, airport or airline',
                                                                maxLines: 1,
                                                                overflow:
                                                                    TextOverflow.ellipsis,
                                                                style: txt(16,
                                                                    c: pal.muted)))
                                                      ]))))),
                                      const SizedBox(width: 10),
                                      SquareButton(Icons.tune_rounded, 'Filters',
                                          () => go(const FilterScreen()),
                                          badge: filter.count),
                                    ]),
                                    const SizedBox(height: 10),
                                    _status(),
                                  ])))))),
          if (a != null)
            Align(
                alignment: wide ? Alignment.bottomLeft : Alignment.bottomCenter,
                child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 460),
                    child: Padding(
                        padding: EdgeInsets.all(wide ? 16 : 0),
                        child: FlightCard(a, rounded: wide)))),
          Positioned(
              right: 16,
              bottom: wide || a == null ? 24 : 290,
              child: Column(children: [
                if (wide) ...[
                  SquareButton(Icons.add_rounded, 'Zoom in', () {
                    mainCamera.look(mainCamera.mid, mainCamera.zoom + .8);
                    _moved();
                  }),
                  const SizedBox(height: 8),
                  SquareButton(Icons.remove_rounded, 'Zoom out', () {
                    mainCamera.look(mainCamera.mid, mainCamera.zoom - .8);
                    _moved();
                  }),
                ],
              ])),
        ]);
      });

  Widget _status() {
    final String? s = live.problem ??
        (live.lastUpdate == null
            ? 'Getting live planes'
            : live.partial && mainCamera.zoom < 5
                ? 'Zoom in to see every plane'
                : null);
    if (s == null) return const SizedBox.shrink();
    return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
            color: pal.surface, borderRadius: BorderRadius.circular(12)),
        child: Text(s, style: txt(14, w: 600)));
  }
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
        ? (a.reg.isEmpty ? 'Unnamed aircraft' : a.reg)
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
                        size: 40, color: pal.accent),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: txt(19, w: 700, h: 1.2)),
                          Text(offline.typeName(a.type),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: txt(15, c: pal.muted)),
                        ])),
                    IconButton(
                        tooltip: 'Close',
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
                    if (left != null) ('Lands in about', leftText(left)),
                    ('Altitude', a.onGround ? 'On ground' : altText(a.altFt)),
                    ('Speed', speedText(a.speedKt)),
                    if (left == null) ('Climb', a.onGround ? '–' : climbText(a.climbFpm)),
                  ]),
                  const SizedBox(height: 14),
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
