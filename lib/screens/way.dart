// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';

import '../app.dart';
import '../facts.dart';
import '../geo.dart';
import '../i18n.dart';
import '../offline.dart';
import '../people.dart';
import '../store.dart';
import '../widgets.dart';
import 'family.dart';
import 'pilgrim.dart';

/// One short line for a step of the journey. With the prayers switched on, a
/// tap opens the verse behind it, a thought and a short prayer. It invites
/// and never presses; without them it is simply a friendly line.
class WayLine extends StatefulWidget {
  final String step, seed;
  const WayLine(this.step, {super.key, this.seed = ''});
  @override
  State<WayLine> createState() => _WayLineState();
}

class _WayLineState extends State<WayLine> {
  @override
  Widget build(BuildContext context) {
    final f = Facts.now(() { if (mounted) setState(() {}); });
    final l = f?.way(widget.step) ?? const [];
    if (l.isEmpty) return const SizedBox.shrink();
    // The same journey keeps its line; the next one gets another.
    final n = '${widget.seed}${DateTime.now().day}'.codeUnits.fold(0, (a, b) => a + b);
    final w = l[n % l.length], deep = store.prayers;
    return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: !deep ? null : () => showStep(context, w, f!.wayPrayer(widget.step)),
        child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                  child: Text.rich(TextSpan(children: [
                TextSpan(text: w.line, style: txt(16, w: 600, h: 1.35)),
                if (deep) TextSpan(text: '  ${w.ref}', style: txt(14, w: 700, c: pal.accent)),
              ]))),
              if (deep) Icon(Icons.chevron_right_rounded, size: 20, color: pal.muted),
            ])));
  }
}

void showStep(BuildContext context, Way w, String prayer) => showModalBottomSheet<void>(
    context: context,
    backgroundColor: pal.surface,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => SafeArea(
        child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 28),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(w.line, style: txt(24, w: 700, h: 1.2)),
              const SizedBox(height: 16),
              Text(w.verse, style: txt(19, h: 1.5)),
              const SizedBox(height: 4),
              Text(w.ref, style: txt(15, w: 700, c: pal.accent)),
              const SizedBox(height: 16),
              Text(w.thought, style: txt(17, h: 1.45, c: pal.muted)),
              const SizedBox(height: 18),
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const CrossIcon(size: 26),
                const SizedBox(width: 12),
                Expanded(child: Text(prayer, style: txt(17, w: 600, h: 1.4))),
              ]),
            ]))));

/// Orthodox Easter on the civil calendar, 1900 to 2099.
DateTime pascha(int y) {
  final d = (19 * (y % 19) + 15) % 30, e = (2 * (y % 4) + 4 * (y % 7) + 6 * d + 6) % 7;
  return DateTime(y, 3, 22 + d + e + 13);
}

String? _feast(DateTime d) {
  if (d == pascha(d.year)) return tr('Pascha');
  return switch ((d.month, d.day)) {
    (12, 25) => tr('the Nativity of Christ'),
    (1, 6) => tr('Theophany'),
    (3, 25) => tr('the Annunciation'),
    (8, 6) => tr('the Transfiguration'),
    (8, 15) => tr('the Dormition of the Mother of God'),
    _ => null,
  };
}

/// The first Sunday or feast that is spent at the destination, in words.
String churchText(List<Trip> journey) {
  if (journey.isEmpty) return '';
  final t = journey.last, b = offline.airport(t.to), come = DateTime.tryParse(t.day);
  if (b == null || come == null) return '';
  // Until the next flight out of there, or a week.
  var end = come.add(const Duration(days: 7));
  for (final x in store.trips) {
    final d = DateTime.tryParse(x.day);
    if (x.who == t.who && x.from == t.to && d != null && d.isAfter(come) && d.isBefore(end)) end = d;
  }
  for (var d = DateTime(come.year, come.month, come.day + 1); !d.isAfter(end); d = DateTime(d.year, d.month, d.day + 1)) {
    final f = _feast(d);
    if (f == null && d.weekday != DateTime.sunday) continue;
    return f == null
        ? tr('You are in {0} on a Sunday, {1}. Look for a church near you.', [b.place, dayText(d)])
        : tr('{1} is {2}, and you are in {0}. Look for a church near you.', [b.place, dayText(d), f]);
  }
  return '';
}

/// Somebody to remember before the wheels leave the ground.
class PrayFor extends StatelessWidget {
  const PrayFor({super.key});
  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Heading(tr('Pray for someone')),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final n in store.names) Chip2(n, false, () => go(PrayerScreen(n))),
          Chip2(tr('Another name'), false, () async {
            final s = await askText(context, tr('Who would you like to pray for?'), ok: tr('Next'),
                body: tr('The name is not kept.'));
            if (s != null && s.trim().isNotEmpty) go(PrayerScreen(s.trim()));
          }),
        ]),
      ]);
}

/// What there is to know about a way: worked out from the lists in the app.
List<String> wayFacts(Airport a, Airport b) {
  final km = distanceKm(a.at, b.at);
  final l = offline.routes.between(a.icao, b.icao);
  final lines = {for (final c in l) if (c.length > 3) c.substring(0, 3)}.length;
  final now = DateTime.now(), za = zoneTime(a, now), zb = zoneTime(b, now);
  final out = <String>[
    if (lines > 1) tr('{0} airlines fly this way without a stop, with {1} flight numbers.', [lines, l.length]),
    if (lines == 1) tr('Only one airline is listed on this way without a stop.'),
    if (km > 4000) tr('It is {0} percent of the way around the earth.', [(km / 40075 * 100).round()]),
  ];
  if (za != null && zb != null) {
    final m = zb.timeZoneOffset.inMinutes - za.timeZoneOffset.inMinutes;
    if (m != 0) {
      final d = Duration(minutes: m.abs());
      final s = d.inMinutes % 60 == 0 ? tr('{0} h', [d.inHours]) : leftText(d);
      out.add(m > 0
          ? tr('The clock in {0} is {1} ahead of {2}.', [b.place, s, a.place])
          : tr('The clock in {0} is {1} behind {2}.', [b.place, s, a.place]));
    }
  }
  if (a.lat * b.lat < 0) out.add(tr('You cross the equator.'));
  if ((a.lon - b.lon).abs() > 180) out.add(tr('You cross the date line, where the day changes.'));
  return out;
}

String personName(String who) => nameOf(who);
