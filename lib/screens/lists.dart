import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';

import '../app.dart';
import '../geo.dart';
import '../live.dart';
import '../store.dart';
import '../widgets.dart';
import 'family.dart';
import 'find.dart';
import 'flight.dart';
import 'map_screen.dart';

class AirportsScreen extends StatelessWidget {
  const AirportsScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([store, tab]),
      builder: (context, _) {
        final favs = [
          for (final f in store.favs)
            if (f.kind == FavKind.airport)
              if (offline.airport(f.id) case final a?) a
        ];
        final c = mainCamera.centre;
        final near = offline.airports
            .where((a) => a.size == 3 && !favs.contains(a))
            .toList()
          ..sort((x, y) => distanceKm(x.at, c).compareTo(distanceKm(y.at, c)));
        return Page2('Airports', [
          const SizedBox(height: 8),
          BigButton('Find an airport', () => go(const FindScreen()),
              quiet: true, icon: Icons.search_rounded),
          if (favs.isNotEmpty) const Heading('Your airports'),
          for (final a in favs) AirportRow(a),
          const Heading('Near the middle of the map'),
          for (final a in near.take(15))
            AirportRow(a, note: distText(distanceKm(a.at, c))),
        ], back: false);
      });
}

/// Keeps track of followed flights and planes, and raises the alerts.
class Watcher extends ChangeNotifier {
  final Map<String, Aircraft> found = {};
  final Map<String, bool> _wasFlying = {};
  final Map<String, DateTime> _other = {};
  final List<String> said = [];
  String _handed = '';

  /// Gives Android the flights with an alert, whenever that list changes.
  void hand() {
    if (!Platform.isAndroid || store.state != StoreState.ready) return;
    final l = <Map<String, dynamic>>[];
    if (store.background) {
      for (final f in store.favs) {
        if (!f.alert || f.kind == FavKind.airport) continue;
        final a = of(f), r = a == null ? null : live.routeOf(a);
        final flight = f.kind == FavKind.flight;
        l.add({
          'what': flight ? 'callsign' : 'reg',
          'id': f.id,
          'name': f.who.isNotEmpty ? f.who : flight ? offline.flightLabel(f.id) : f.id,
          if (r != null && r.sure) ...{'place': r.to.place, 'lat': r.to.lat, 'lon': r.to.lon}
        });
      }
    }
    final now = '$l${store.backup}';
    if (now == _handed) return;
    if (l.isEmpty && _handed.isEmpty) return;
    _handed = now;
    Native.watch(l, store.backup);
  }

  final Set<String> checked = {};
  Timer? _t;
  int _i = 0;
  bool _busy = false;

  void start() {
    live.useBackup = store.backup;
    live.useWeather = store.weather;
    _t ??= Timer.periodic(const Duration(seconds: 10), (_) => step());
    store.addListener(hand);
    hand();
  }

  void stop() {
    store.removeListener(hand);
    _t?.cancel();
    _t = null;
  }

  Future<void> step() async {
    live.useBackup = store.backup;
    live.useWeather = store.weather;
    hand();
    final l = [for (final f in store.favs) if (f.kind != FavKind.airport) f];
    if (l.isEmpty || _busy || store.state != StoreState.ready) return;
    // Flights with an alert are asked about first and more often.
    final eager = [for (final f in l) if (f.alert) f];
    final from = eager.isNotEmpty && _i.isEven ? eager : l;
    final f = from[(_i ~/ 2) % from.length];
    _i++;
    _busy = true;
    try {
      final a = f.kind == FavKind.flight
          ? await live.byCallsign(f.id)
          : await live.byReg(f.id);
      take(f, a);
    } finally {
      _busy = false;
    }
  }

  @visibleForTesting
  void take(Favourite f, Aircraft? a) {
    final k = '${f.kind.name}:${f.id}';
    if (live.problem == null) checked.add(k);
    if (a == null) {
      final old = found[k];
      if (old != null && DateTime.now().difference(old.seen).inMinutes > 5) found.remove(k);
      notifyListeners();
      return;
    }
    found[k] = a;
    final flying = !a.onGround, was = _wasFlying[k];
    if (was == null) {
      _wasFlying[k] = flying;
    } else if (was != flying) {
      // One wrong signal is not enough: two in a row are.
      if (_other[k] == a.seen) {
        // The same message again says nothing new.
      } else if (_other.containsKey(k)) {
        _other.remove(k);
        _wasFlying[k] = flying;
        if (f.alert) {
          final name = f.who.isNotEmpty
              ? f.who
              : f.kind == FavKind.flight ? offline.flightLabel(f.id) : f.id;
          final s = flying ? '$name has taken off' : '$name has landed';
          said.add(s);
          say(s);
          // On Android the background watcher sends the notification itself.
          if (!(Platform.isAndroid && store.background)) Native.notify('Safe Travels', s);
        }
      } else {
        _other[k] = a.seen;
      }
    } else {
      _other.remove(k);
    }
    notifyListeners();
  }

  Aircraft? of(Favourite f) => found['${f.kind.name}:${f.id}'];
  bool looked(Favourite f) => checked.contains('${f.kind.name}:${f.id}');
}

final watcher = Watcher();

class FavouritesScreen extends StatefulWidget {
  const FavouritesScreen({super.key});
  @override
  State<FavouritesScreen> createState() => _FavouritesScreenState();
}

class _FavouritesScreenState extends State<FavouritesScreen> {
  String? tag;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([store, watcher, live]),
      builder: (context, _) {
        final used = {for (final f in store.favs) ...f.tags};
        if (tag != null && !used.contains(tag)) tag = null;
        bool ok(Favourite f) => tag == null || f.tags.contains(tag);
        List<Favourite> of(FavKind k) =>
            [for (final f in store.favs) if (f.kind == k && ok(f)) f];
        final flights = of(FavKind.flight), planes = of(FavKind.plane);
        final ports = of(FavKind.airport);
        return Page2('Favourites', [
          if (used.isNotEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Wrap(spacing: 8, runSpacing: 8, children: [
                  Chip2('All', tag == null, () => setState(() => tag = null)),
                  for (final t in used)
                    Chip2(t, tag == t, () => setState(() => tag = t)),
                ])),
          if (store.favs.isEmpty)
            Padding(
                padding: const EdgeInsets.only(top: 24),
                child: Text(
                    'Tap a plane on the map and choose Follow. Flights, aircraft and airports you follow are kept here, only on this phone.',
                    style: txt(17, c: pal.muted))),
          if (flights.isNotEmpty) const Heading('Flights'),
          for (final f in flights) _fav(context, f),
          if (planes.isNotEmpty) const Heading('Planes'),
          for (final f in planes) _fav(context, f),
          if (ports.isNotEmpty) const Heading('Airports'),
          for (final f in ports)
            if (offline.airport(f.id) case final a?)
              AirportRow(a, note: f.tags.isEmpty ? null : f.tags.first),
        ],
            back: false,
            action: SquareButton(
                Icons.add_rounded, 'Add a favourite', () => go(const FindScreen()),
                on: true));
      });

  Widget _fav(BuildContext context, Favourite f) {
    final a = watcher.of(f);
    final r = a == null ? null : live.routeOf(a);
    final left = a == null ? null : r?.timeLeft(a, a.atTime(DateTime.now()));
    final line = f.kind == FavKind.flight ? offline.airlineOf(f.id) : null;
    final title = f.kind == FavKind.flight
        ? '${line?.name ?? ''} ${offline.flightLabel(f.id)}'.trim()
        : f.id;
    final pickup = a == null ? '' : pickupText(f, a, DateTime.now());
    final status = a == null
        ? (watcher.looked(f) ? 'Not in the air' : 'Checking')
        : a.onGround ? 'On the ground'
        : left == null ? 'In the air' : 'Lands in about ${leftText(left)}';
    return Dismissible(
        key: ValueKey('${f.kind.name}${f.id}'),
        direction: DismissDirection.endToStart,
        background: Container(
            alignment: Alignment.centerRight,
            child: Text('Remove', style: txt(16, w: 700))),
        onDismissed: (_) {
          final at = store.favs.indexOf(f);
          store.change(() => store.favs.remove(f));
          final m = ScaffoldMessenger.of(context);
          m.clearSnackBars();
          m.showSnackBar(SnackBar(
              behavior: SnackBarBehavior.floating,
              backgroundColor: pal.ink,
              content: Text('Removed', style: txt(15, w: 600, c: pal.surface)),
              action: SnackBarAction(
                  label: 'Undo',
                  textColor: pal.surface,
                  onPressed: () => store.change(
                      () => store.favs.insert(at.clamp(0, store.favs.length), f)))));
        },
        child: InkWell(
            onTap: () => a == null ? _edit(context, f) : go(FlightScreen(a)),
            onLongPress: () => _edit(context, f),
            child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                    border: Border(bottom: BorderSide(color: pal.line))),
                child: Column(children: [
                  Row(children: [
                    PlaneIcon(offline.shapeFor(a?.type ?? '', a?.category ?? 'A3'),
                        size: 34, color: a == null ? pal.edge : pal.accent),
                    const SizedBox(width: 12),
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text(f.who.isNotEmpty ? f.who : title, style: txt(17, w: 700)),
                          if (f.who.isNotEmpty) Text(title, style: txt(14, c: pal.muted)),
                          Text([status, ...f.tags].join(', '),
                              style: txt(14, c: a == null ? pal.muted : pal.accent, w: 600)),
                        ])),
                    if (f.alert)
                      Icon(Icons.notifications_active_rounded, size: 20, color: pal.muted),
                  ]),
                  if (a != null && r != null)
                    Padding(
                        padding: const EdgeInsets.only(top: 10),
                        child: RouteLine(r, r.progress(a.atTime(DateTime.now())),
                            offline.shapeFor(a.type, a.category),
                            size: 26)),
                  if (pickup.isNotEmpty) PickupNote(pickup),
                ]))));
  }

  void _edit(BuildContext context, Favourite f) => showModalBottomSheet<void>(
      context: context,
      backgroundColor: pal.surface,
      showDragHandle: true,
      builder: (_) => ListenableBuilder(
          listenable: store,
          builder: (_, __) => SafeArea(
              child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(f.kind == FavKind.flight ? offline.flightLabel(f.id) : f.id,
                            style: txt(22, w: 700)),
                        const Heading('Your tags'),
                        TagPicker(f),
                        const SizedBox(height: 8),
                        JourneySettings(f),
                      ])))));
}
