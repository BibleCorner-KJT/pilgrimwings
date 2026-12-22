import 'dart:async';

import 'package:flutter/material.dart';

import '../airline_colors.dart';
import '../app.dart';
import '../geo.dart';
import '../live.dart';
import '../map_view.dart';
import '../widgets.dart';
import '../update.dart';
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
  return MapCamera(LatLon(43, lon.clamp(-170, 170).toDouble()), 6);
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
  Timer? _soon;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    mainCamera.addListener(_looking);
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    mainCamera.removeListener(_looking);
    _soon?.cancel();
    live.rest();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    if (s == AppLifecycleState.resumed) {
      _load();
    } else if (s == AppLifecycleState.paused || s == AppLifecycleState.hidden) {
      live.rest();
    }
  }

  void _load() {
    if (!mounted) return;
    final (w, h) = mainCamera.halfKm;
    live.watch(mainCamera.centre, w, h);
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
    store.save();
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
                                    const UpdateNote(),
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
        (live.filling
            ? 'Loading planes'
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

class UpdateNote extends StatelessWidget {
  const UpdateNote({super.key});
  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: updater,
      builder: (_, __) => updater.version == null
          ? const SizedBox.shrink()
          : Padding(
              padding: const EdgeInsets.only(top: 8),
              child: BigButton(
                  updater.progress == null
                      ? 'Update to ${updater.version}'
                      : 'Downloading ${(updater.progress! * 100).round()}%',
                  updater.progress == null ? updater.install : null,
                  icon: Icons.system_update_rounded)));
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
                    if (airlineColors(a.callsign) != null &&
                        MediaQuery.textScalerOf(context).scale(1) < 1.25)
                      AirlineFin(a.callsign, size: 36),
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
