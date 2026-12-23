import 'dart:io';

import 'package:flutter/material.dart';

import '../app.dart';
import '../geo.dart';
import '../live.dart';
import '../offline.dart';
import '../store.dart';
import '../widgets.dart';
import '../world.dart';
import 'connect.dart';
import 'find.dart';
import 'flight.dart';
import 'gate.dart';
import 'history.dart';
import 'onboard.dart';
import 'ticket.dart';
import 'timeline.dart';

/// Flight numbers of the same airline that usually bring the aircraft in
/// from the other end. Only given when the flight leaves from the far end,
/// because at its home airport an airline can use any of its aircraft.
List<String> inboundFor(Trip t) {
  final line = t.callsign.length < 3 ? '' : t.callsign.substring(0, 3);
  final r = offline.routes;
  if (r.calls(line, t.from) * 2 > r.calls(line, t.to)) return const [];
  return r.between(t.to, t.from, line: line, limit: 60);
}

DateTime? departure(Trip t) {
  final a = offline.airport(t.from);
  return a == null ? null : airportMoment(a, t.day, t.dep);
}

/// From six hours before departure until well after a long flight.
bool activeTrip(Trip t, DateTime now) {
  final d = departure(t);
  return d != null &&
      now.isAfter(d.subtract(const Duration(hours: 6))) &&
      now.isBefore(d.add(const Duration(hours: 22)));
}

String tripWhen(Trip t) {
  final d = DateTime.parse(t.day);
  const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
  const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
  return '${days[d.weekday - 1]} ${d.day} ${months[d.month - 1]}${t.dep.isEmpty ? '' : ', ${t.dep}'}';
}

/// What is known today about a flight that has not left yet.
class TripNews {
  final Aircraft? own, inbound;

  /// How late the flight may leave because its plane still has to come in.
  final Duration? late;
  const TripNews(this.own, this.inbound, [this.late]);

  String get lateText => late == null ? '' : 'You may leave about ${leftText(late!)} late';

  String text(Trip t) {
    final here = offline.airport(t.from);
    if (here == null) return '';
    if (own != null) return 'Your plane is at ${here.place} (${own!.reg.isEmpty ? own!.type : own!.reg})';
    final a = inbound;
    if (a == null) return '';
    final n = offline.flightLabel(a.callsign);
    if (a.onGround) return 'Probably your plane: $n has landed at ${here.place}';
    final left = live.routeOf(a)?.timeLeft(a, a.atTime(DateTime.now()));
    return 'Probably your plane: $n${left == null ? '' : ', lands in about ${leftText(left)}'}${late == null ? '' : '. $lateText'}';
  }
}

/// The delay when the plane coming in lands too late to leave on time. Taxiing,
/// unloading, cleaning and boarding take some 50 minutes, or 80 for a large
/// aircraft. Small delays are not worth a warning.
Duration? lateBy(DateTime dep, DateTime landing, {bool large = false}) {
  final m = landing.add(Duration(minutes: large ? 80 : 50)).difference(dep).inMinutes;
  return m < 20 ? null : Duration(minutes: (m / 5).round() * 5);
}

/// Looks at the departure airport for the aircraft of a coming flight.
Future<TripNews> lookForPlane(Trip t, Set<String> inbound) async {
  final a = offline.airport(t.from)!;
  final l = await live.around(a.at, 220);
  Aircraft? own, coming;
  for (final p in l) {
    final near = distanceKm(p.at, a.at) < 9;
    if (p.callsign == t.callsign && p.onGround && near) own = p;
    if (inbound.contains(p.callsign) && (!p.onGround || near)) {
      final r = live.routeOf(p);
      if (r != null && r.to.icao != t.from && !p.onGround) continue;
      if (coming == null || distanceKm(p.at, a.at) < distanceKm(coming.at, a.at)) coming = p;
    }
  }
  if (own != null || coming?.onGround == true || inbound.isEmpty) return TripNews(own, coming);
  // Not close yet: the numbers that can bring the plane are looked for everywhere.
  final now = DateTime.now(), dep = departure(t);
  final far = <(Aircraft, DateTime)>[];
  for (final p in await live.byCallsigns(inbound)) {
    final r = live.routeOf(p);
    if (p.onGround || r == null || !r.sure || r.to.icao != t.from) continue;
    final left = r.timeLeft(p, p.atTime(now));
    if (left != null && dep != null && left < dep.difference(now) + const Duration(hours: 5)) {
      far.add((p, now.add(left)));
    }
  }
  if (far.isEmpty) return TripNews(own, coming);
  far.sort((x, y) => x.$2.compareTo(y.$2));
  // With two on the way it is unknown which one it will be, so no warning.
  return TripNews(null, far.first.$1,
      far.length > 1 ? null : lateBy(dep!, far.first.$2, large: far.first.$1.category == 'A5'));
}

class TripsScreen extends StatelessWidget {
  const TripsScreen({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) => Page2('My coming flights', [
            const SizedBox(height: 8),
            Text(
                'Add a flight from your ticket. You are reminded the evening before, and told when your plane is at the airport.',
                style: txt(16, c: pal.muted)),
            const SizedBox(height: 14),
            BigButton('Read my ticket', () => go(const TicketScreen()), icon: Icons.confirmation_number_outlined),
            const SizedBox(height: 10),
            BigButton('Type a flight in', () => go(const TripEdit()), quiet: true, icon: Icons.add_rounded),
            const SizedBox(height: 8),
            ...tripRows((t) => TripRow(t)),
            const SizedBox(height: 18),
            BigButton('Flights that are over', () => go(const HistoryScreen()),
                quiet: true, icon: Icons.history_rounded),
          ]));
}

/// All coming flights in order, with the change of planes between them.
List<Widget> tripRows(Widget Function(Trip) row) {
  final l = [...store.trips]..sort((a, b) => '${a.day}${a.dep}'.compareTo('${b.day}${b.dep}'));
  final change = {for (final (a, b) in connectionsOf(l)) a.key: b};
  return [
    for (final t in l) ...[
      row(t),
      if (change[t.key] case final b?) ChangeRow(t, b),
    ]
  ];
}

class TripRow extends StatelessWidget {
  final Trip t;

  /// What is known today, on the day itself.
  final String news;
  const TripRow(this.t, {super.key, this.news = ''});

  @override
  Widget build(BuildContext context) {
    final a = offline.airport(t.from), b = offline.airport(t.to);
    return InkWell(
        onTap: () => go(TripEdit(trip: t)),
        child: Container(
            padding: const EdgeInsets.symmetric(vertical: 12),
            decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
            child: Row(children: [
              Icon(Icons.event_rounded, color: pal.accent),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(
                    [if (t.who.isNotEmpty) '${t.who}:', offline.flightLabel(t.callsign)].join(' '),
                    style: txt(17, w: 700)),
                Text('${a?.place ?? t.from} to ${b?.place ?? t.to}', style: txt(15)),
                Text([tripWhen(t), if (t.seat.isNotEmpty) 'seat ${t.seat}'].join(', '), style: txt(14, c: pal.muted)),
                if (news.isNotEmpty) Text(news, style: txt(15, w: 700, c: pal.accent)),
                if (a != null) ...[
                  const SizedBox(height: 8),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    Chip2('Step by step', false, () => go(TimelineScreen(t.key))),
                    if (world.mapped.contains(a.icao))
                      Chip2(t.gate.isEmpty ? 'Find my gate' : 'Gate ${t.gate}', false,
                          () => go(GateScreen(a, gate: t.gate,
                              keep: (s) => store.setTrip(t.withGates(gate: s, gateIn: t.gateIn))))),
                    if (activeTrip(t, DateTime.now())) Chip2('On board', false, () => go(OnboardScreen(trip: t))),
                  ]),
                ],
              ])),
              if (world.countryCode(b?.country) case final c?) Flag(c, width: 34),
            ])));
  }
}

class TripEdit extends StatefulWidget {
  final Trip? trip;

  /// For a flight that is over.
  final bool past;
  /// What was read from a ticket; not saved yet.
  final Trip? draft;
  const TripEdit({super.key, this.trip, this.past = false, this.draft});
  @override
  State<TripEdit> createState() => _TripEditState();
}

class _TripEditState extends State<TripEdit> {
  Trip? get _t => widget.trip ?? widget.draft;
  late final seat = TextEditingController(text: _t?.seat ?? '');
  late final number = TextEditingController(
      text: _t == null ? '' : offline.flightLabel(_t!.callsign));
  late final who = TextEditingController(text: _t?.who ?? '');
  late String callsign = _t?.callsign ?? '';
  late DateTime day = DateTime.tryParse(_t?.day ?? '') ??
      DateTime.now().add(Duration(days: widget.past ? -1 : 1));
  late String dep = _t?.dep ?? '', arr = _t?.arr ?? '';
  late Airport? from = _t == null ? null : offline.airport(_t!.from);
  late Airport? to = _t == null ? null : offline.airport(_t!.to);
  late bool alert = _t?.alert ?? true;

  @override
  void dispose() {
    number.dispose();
    who.dispose();
    seat.dispose();
    super.dispose();
  }

  /// The built-in list usually knows where a flight number goes.
  void _number(String s) => setState(() {
        final l = offline.callsignsFor(s);
        callsign = l.isEmpty ? '' : l.first;
        for (final c in l) {
          final stops = offline.routes.find(c);
          if (stops.length < 2) continue;
          callsign = c;
          from = offline.airport(stops.first);
          // An out-and-back number is taken for its first leg.
          to = offline.airport(stops.last == stops.first ? stops[1] : stops.last);
          return;
        }
      });

  Future<void> _time(bool leaving) async {
    final now = leaving ? dep : arr;
    final m = RegExp(r'^(\d+):(\d+)$').firstMatch(now);
    final t = await showTimePicker(
        context: context,
        initialTime: m == null
            ? const TimeOfDay(hour: 12, minute: 0)
            : TimeOfDay(hour: int.parse(m[1]!), minute: int.parse(m[2]!)));
    if (t == null) return;
    final s = '${'${t.hour}'.padLeft(2, '0')}:${'${t.minute}'.padLeft(2, '0')}';
    setState(() => leaving ? dep = s : arr = s);
  }

  Widget _row(IconData i, String label, String value, VoidCallback tap) => InkWell(
      onTap: tap,
      child: Container(
          constraints: const BoxConstraints(minHeight: 58),
          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
          child: Row(children: [
            Icon(i, color: pal.accent),
            const SizedBox(width: 12),
            Expanded(child: Text(label, style: txt(16))),
            const SizedBox(width: 12),
            Flexible(
                child: Text(value.isEmpty ? 'Choose' : value,
                    textAlign: TextAlign.right,
                    style: txt(16, w: 700, c: value.isEmpty ? pal.muted : pal.ink))),
          ])));

  Future<void> _port(bool leaving) async {
    final a = await Navigator.of(context).push(MaterialPageRoute<Airport>(
        builder: (_) => PickAirport(leaving ? 'Leaves from' : 'Goes to')));
    if (a != null) setState(() => leaving ? from = a : to = a);
  }

  void _save() {
    if (callsign.isEmpty && !widget.past) return say('Type the flight number first');
    if (from == null || to == null) return say('Choose both airports');
    if (dep.isEmpty && !widget.past) return say('Choose the departure time on your ticket');
    final d = '${day.year}-${'${day.month}'.padLeft(2, '0')}-${'${day.day}'.padLeft(2, '0')}';
    final t = Trip(callsign, d, dep, arr, from!.icao, to!.icao,
        who: who.text.trim(), alert: alert,
        gate: widget.trip?.gate ?? '', gateIn: widget.trip?.gateIn ?? '',
        seat: seat.text.trim().toUpperCase(), home: _t?.home);
    store.change(() {
      (widget.past ? store.past : store.trips)
        ..removeWhere((x) => x.key == widget.trip?.key || x.key == t.key)
        ..add(t);
    });
    if (alert && !widget.past) Native.askNotify();
    Navigator.of(context).pop(t);
  }

  @override
  Widget build(BuildContext context) =>
      Page2(widget.draft != null ? 'Check your flight' : widget.trip == null ? 'Add a flight' : 'Flight', [
        const SizedBox(height: 10),
        TextField(
            controller: number,
            autofocus: _t == null,
            autocorrect: false,
            enableSuggestions: false,
            textCapitalization: TextCapitalization.characters,
            onChanged: _number,
            style: figure(22),
            decoration: InputDecoration(
                labelText: widget.past ? 'Flight number (optional)' : 'Flight number', labelStyle: txt(15, c: pal.muted), hintText: 'ME 212')),
        const SizedBox(height: 8),
        _row(Icons.calendar_today_rounded, 'Day',
            widget.past ? dayText(day) : tripWhen(Trip('', day.toIso8601String().substring(0, 10), '', '', '', ''))
                .replaceAll(', ', ''), () async {
          final now = DateTime.now();
          final d = await showDatePicker(
              context: context,
              initialDate: widget.past ? (day.isAfter(now) ? now : day) : day.isBefore(now) ? now : day,
              firstDate: widget.past ? DateTime(1950) : now.subtract(const Duration(days: 1)),
              lastDate: widget.past ? now : now.add(const Duration(days: 400)));
          if (d != null) setState(() => day = d);
        }),
        _row(Icons.flight_takeoff_rounded, 'Leaves from',
            from == null ? '' : '${from!.place} (${from!.code})', () => _port(true)),
        _row(Icons.flight_land_rounded, 'Goes to',
            to == null ? '' : '${to!.place} (${to!.code})', () => _port(false)),
        if (!widget.past) _row(Icons.schedule_rounded, 'Departure on the ticket', dep, () => _time(true)),
        if (!widget.past) _row(Icons.schedule_rounded, 'Arrival on the ticket', arr, () => _time(false)),
        const SizedBox(height: 8),
        TextField(
            controller: seat,
            autocorrect: false,
            textCapitalization: TextCapitalization.characters,
            style: txt(16),
            decoration: InputDecoration(
                labelText: 'Seat (optional)', labelStyle: txt(15, c: pal.muted), hintText: '14A')),
        const SizedBox(height: 8),
        TextField(
            controller: who,
            style: txt(16),
            decoration: InputDecoration(
                labelText: 'Who is travelling, if not you', labelStyle: txt(15, c: pal.muted))),
        const SizedBox(height: 8),
        if (!widget.past) SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: alert,
            onChanged: (v) => setState(() => alert = v),
            title: Text('Remind and alert me', style: txt(16, w: 700)),
            subtitle: Text(
                Platform.isAndroid && store.background
                    ? 'The evening before, when your plane is at the airport, at take-off and at landing.'
                    : 'Works while Safe Travels is open',
                style: txt(14, c: pal.muted))),
        const SizedBox(height: 6),
        if (!widget.past) Text(
            'Kept only on this device, encrypted. Which aircraft will fly is not public in advance, so the app tells you when it really sees your flight number at the airport. Always follow the airline and the airport screens for changes.',
            style: txt(14, c: pal.muted)),
        const SizedBox(height: 18),
        BigButton('Save', _save),
        if (widget.trip != null) ...[
          const SizedBox(height: 10),
          BigButton('Remove this flight', () {
            final t = widget.trip!;
            store.change(() => (widget.past ? store.past : store.trips).removeWhere((x) => x.key == t.key));
            Navigator.of(context).pop();
          }, quiet: true),
        ],
      ]);
}

/// Every listed flight from one airport to another, and which are flying now.
class RouteScreen extends StatefulWidget {
  final Airport? from, to;
  const RouteScreen({super.key, this.from, this.to});
  @override
  State<RouteScreen> createState() => _RouteScreenState();
}

class _RouteScreenState extends State<RouteScreen> {
  late Airport? from = widget.from, to = widget.to;
  List<String> found = const [];
  bool all = false;

  @override
  void initState() {
    super.initState();
    _look();
  }

  void _look() {
    found = from == null || to == null
        ? const []
        : offline.routes.between(from!.icao, to!.icao);
    all = false;
  }

  Future<void> _pick(bool leaving) async {
    final a = await Navigator.of(context).push(MaterialPageRoute<Airport>(
        builder: (_) => PickAirport(leaving ? 'From' : 'To')));
    if (a == null) return;
    setState(() {
      leaving ? from = a : to = a;
      _look();
    });
  }

  Widget _end(String label, Airport? a, bool leaving) => Expanded(
      child: Material(
          color: pal.raised,
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _pick(leaving),
              child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(label, style: txt(14, c: pal.muted)),
                    Text(a?.code ?? '···', style: figure(26)),
                    Text(a?.place ?? 'Choose an airport',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: txt(14, c: pal.muted)),
                  ])))));

  Future<void> _open(String cs) async {
    say('Looking for ${offline.flightLabel(cs)}');
    final a = await live.byCallsign(cs);
    if (!mounted) return;
    if (a != null) {
      go(FlightScreen(a));
    } else {
      say('${offline.flightLabel(cs)} is not in the air right now');
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([live, store]),
      builder: (context, _) {
        final flying = {for (final a in live.planes.values) if (!a.onGround) a.callsign: a};
        final byLine = <String, List<String>>{};
        for (final c in found) {
          (byLine[c.substring(0, 3)] ??= []).add(c);
        }
        final lines = byLine.keys.toList()
          ..sort((a, b) => byLine[b]!.length.compareTo(byLine[a]!.length));
        return Page2('Search by route', [
          const SizedBox(height: 12),
          Row(children: [
            _end('From', from, true),
            const SizedBox(width: 8),
            _end('To', to, false),
          ]),
          const SizedBox(height: 10),
          BigButton('Turn around', () => setState(() {
                final t = from;
                from = to;
                to = t;
                _look();
              }), quiet: true, icon: Icons.swap_horiz_rounded),
          if (from != null && to != null) ...[
            Heading(found.isEmpty
                ? 'No direct flight in the list'
                : '${lines.length} ${lines.length == 1 ? 'airline' : 'airlines'}, ${distText(distanceKm(from!.at, to!.at))}'),
            Text(
                'From the built-in public list${world.routesFrom == null ? '' : ' of ${dayText(world.routesFrom!)}'}, which may include seasonal or ended flights. Nothing is sent. Tap a number to see whether it is flying now.',
                style: txt(14, c: pal.muted)),
            for (final l in lines.take(all ? 100 : 12)) ...[
              const SizedBox(height: 14),
              Row(children: [
                AirlineBadge(l, size: 30),
                const SizedBox(width: 10),
                Expanded(
                    child: Text(offline.airlines[l]?.name ?? l, style: txt(16, w: 700))),
              ]),
              const SizedBox(height: 8),
              Wrap(spacing: 8, runSpacing: 8, children: [
                for (final c in byLine[l]!.take(all ? 200 : 14))
                  Chip2(offline.flightLabel(c), flying.containsKey(c), () => _open(c)),
              ]),
            ],
            if (lines.length > 12 || byLine.values.any((v) => v.length > 14))
              Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: BigButton(all ? 'Show fewer' : 'Show all',
                      () => setState(() => all = !all), quiet: true)),
          ],
        ]);
      });
}
