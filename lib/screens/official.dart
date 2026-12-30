// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';

import '../app.dart';
import '../i18n.dart';
import '../official.dart';
import '../store.dart';
import '../widgets.dart';
import 'lists.dart';
import 'timeline.dart';
import 'trips.dart';

/// The airport's own word on a flight: time, terminal, gate and belt.
class OfficialCard extends StatefulWidget {
  final Trip trip;
  const OfficialCard(this.trip, {super.key});
  @override
  State<OfficialCard> createState() => _OfficialCardState();
}

class _OfficialCardState extends State<OfficialCard> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => officials.maybe(widget.trip, departure(widget.trip), DateTime.now()));
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([officials, store]),
      builder: (context, _) {
        final t = widget.trip;
        if (store.dataKey.isEmpty) {
          return Padding(
              padding: const EdgeInsets.only(top: 10),
              child: BigButton('Official times and gate', () => go(const OfficialScreen()), quiet: true, icon: Icons.verified_outlined));
        }
        final o = officials.of(t), a = offline.airport(t.from), b = offline.airport(t.to);
        String time(DateTime? d, bool there) => d == null ? '' : clock(zoneTime((there ? b : a)!, d) ?? phoneTime(d));
        final late = o?.late?.inMinutes ?? 0;
        final lines = <(IconData, String, bool)>[
          if (o != null && a != null && b != null) ...[
            if (o.cancelled)
              (Icons.cancel_outlined, tr('Cancelled. Ask your airline.'), true)
            else if (o.leaves != null)
              (Icons.flight_takeoff_rounded, late >= 5
                  ? tr('Leaves at {0}, {1} late', [time(o.leaves, false), leftText(Duration(minutes: late))])
                  : tr('Leaves at {0}, on time', [time(o.leaves, false)]), late >= 5),
            if (o.terminal.isNotEmpty || o.gate.isNotEmpty || o.desk.isNotEmpty)
              (Icons.door_front_door_outlined, [
                if (o.terminal.isNotEmpty) tr('Terminal {0}', [o.terminal]),
                if (o.gate.isNotEmpty) tr('Gate {0}', [o.gate]),
                if (o.desk.isNotEmpty) tr('Desk {0}', [o.desk]),
              ].join(', '), false),
            if (o.lands != null && !o.cancelled) (Icons.flight_land_rounded, tr('Lands at {0}', [time(o.lands, true)]), false),
            if (o.terminalIn.isNotEmpty || o.belt.isNotEmpty)
              (Icons.luggage_rounded, [
                if (o.terminalIn.isNotEmpty) tr('Terminal {0}', [o.terminalIn]),
                if (o.belt.isNotEmpty) tr('Baggage belt {0}', [o.belt]),
              ].join(', '), false),
          ]
        ];
        final wrong = switch (officials.trouble) {
          OfficialTrouble.key => tr('Your key was not accepted. Check it.'),
          OfficialTrouble.limit => tr('Your free questions are used up for now.'),
          OfficialTrouble.unknown => tr('Nothing official about this flight yet. Try again closer to the day.'),
          OfficialTrouble.network => tr('No answer. Check your internet and try again.'),
          _ => '',
        };
        return Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            decoration: BoxDecoration(border: Border.all(color: pal.line), borderRadius: BorderRadius.circular(18)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Icon(Icons.verified_outlined, color: pal.accent),
                const SizedBox(width: 10),
                Expanded(child: Text(tr('From the airports'), style: txt(16, w: 700))),
                if (officials.busy.isNotEmpty)
                  const Padding(padding: EdgeInsets.all(12), child: SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 3)))
                else
                  IconButton(tooltip: tr('Ask now'), icon: Icon(Icons.refresh_rounded, color: pal.accent), onPressed: () => officials.ask(t)),
                IconButton(tooltip: tr('Your own key'), icon: Icon(Icons.key_rounded, color: pal.muted), onPressed: () => go(const OfficialScreen())),
              ]),
              for (final (icon, s, bad) in lines)
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      Icon(icon, size: 21, color: bad ? emergencyInk : pal.muted),
                      const SizedBox(width: 12),
                      Expanded(child: Text(s, style: txt(16, w: bad ? 700 : 600))),
                    ])),
              if (wrong.isNotEmpty) Text(wrong, style: txt(15, w: 600)),
              if (o != null)
                Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(tr('AeroDataBox, asked at {0}. The screens at the airport always come first.', [clock(o.asked)]), style: txt(13, c: pal.muted))),
            ]));
      });
}

/// How the flight will probably leave, for everybody and without a key: worked
/// out from where its plane is right now.
class DelayCard extends StatelessWidget {
  final Trip trip;
  final DateTime? now;
  const DelayCard(this.trip, {super.key, this.now});

  /// The words, a reason, and whether it is bad; null when it is not the day.
  static (String, String, bool)? words(Trip t, TripNews? n, DateTime now) {
    final d = departure(t);
    if (d == null || !activeTrip(t, now)) return null;
    final gone = now.difference(d), why = n?.text(t) ?? '';
    if (n?.own != null && gone.inMinutes >= 10) return (tr('Not left yet, {0} after its time', [leftText(gone)]), why, true);
    if (gone.inMinutes > 10) return null;
    if (n?.late case final l?) return (tr('Probably about {0} late', [leftText(l)]), why, true);
    if (n?.own != null || n?.inbound?.onGround == true || (n?.fine ?? false)) return (tr('Probably on time'), why, false);
    return (tr('Not known yet'), why.isEmpty ? tr('The app looks for the plane that will fly you, and tells you here when it is found.') : why, false);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([watcher, officials]),
      builder: (context, _) {
        // What the airport says itself comes first.
        if (officials.of(trip) != null || watcher.of(watcher.asFav(trip))?.onGround == false) return const SizedBox.shrink();
        final w = words(trip, watcher.news[trip.key], now ?? DateTime.now());
        if (w == null) return const SizedBox.shrink();
        final (say, why, bad) = w;
        return Container(
            margin: const EdgeInsets.only(top: 10),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(color: pal.raised, borderRadius: BorderRadius.circular(18)),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(bad ? Icons.schedule_rounded : say == tr('Not known yet') ? Icons.search_rounded : Icons.check_circle_outline_rounded, color: bad ? emergencyInk : pal.accent, size: 28),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(say, style: txt(19, w: 750, c: bad ? emergencyInk : pal.ink)),
                if (why.isNotEmpty) Text(why, style: txt(15)),
                const SizedBox(height: 4),
                Text(tr('Worked out from where your plane is, not told by the airport. The screens at the airport always come first.'), style: txt(13.5, c: pal.muted)),
              ])),
            ]));
      });
}

/// Where the person puts their own key, and what the service then sees.
class OfficialScreen extends StatefulWidget {
  const OfficialScreen({super.key});
  @override
  State<OfficialScreen> createState() => _OfficialScreenState();
}

class _OfficialScreenState extends State<OfficialScreen> {
  final field = TextEditingController();

  @override
  void dispose() {
    field.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final rapid = store.dataFrom == 'rapid', have = store.dataKey.isNotEmpty;
        return Page2('Official flight data', [
          const SizedBox(height: 6),
          Text(tr('Gate, terminal, delay and baggage belt, as the airports publish them. This information costs money, so the app cannot give it to everybody. But you can try it with a key of your own, and decide later whether you pay for it.'), style: txt(16)),
          const Heading('How to get it'),
          for (final (i, s) in [
            tr('Open the page below and make an account.'),
            tr('Choose the free plan. At API.market it was a free week in December 2026, with about 200 questions and without a credit card. Read the price page before you give a card anywhere.'),
            tr('Copy your key and paste it here.'),
          ].indexed)
            Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  SizedBox(width: 28, child: Text('${i + 1}', style: figure(17, c: pal.accent))),
                  Expanded(child: Text(s, style: txt(16))),
                ])),
          Text(tr('Tip: begin the free week just before a journey. Without a key the app still works out the likely delay by itself.'), style: txt(15, c: pal.muted)),
          const SizedBox(height: 12),
          Segments(const ['API.market', 'RapidAPI'], rapid ? 1 : 0, (i) => store.change(() => store.dataFrom = i == 1 ? 'rapid' : 'market')),
          const SizedBox(height: 10),
          BigButton('Open the page', () => rapid
              ? leaveApp(context, 'https://rapidapi.com/aedbx-aedbx/api/aerodatabox', 'rapidapi.com')
              : leaveApp(context, 'https://api.market/store/aedbx/aerodatabox', 'api.market'), quiet: true, icon: Icons.open_in_new_rounded),
          const SizedBox(height: 16),
          if (have) ...[
            Row(children: [
              Icon(Icons.check_circle_rounded, color: pal.accent),
              const SizedBox(width: 10),
              Expanded(child: Text(tr('Your key is saved, locked on this device'), style: txt(16, w: 700))),
            ]),
            const SizedBox(height: 10),
            BigButton('Remove the key', () => store.change(() => store.dataKey = ''), quiet: true),
          ] else ...[
            TextField(
                controller: field,
                obscureText: true,
                autocorrect: false,
                enableSuggestions: false,
                style: txt(17),
                decoration: InputDecoration(
                    hintText: tr('Your key'),
                    hintStyle: txt(17, c: pal.muted),
                    prefixIcon: Icon(Icons.key_rounded, color: pal.muted),
                    filled: true,
                    fillColor: pal.raised,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(16), borderSide: BorderSide.none))),
            const SizedBox(height: 10),
            BigButton('Save the key', () {
              final k = field.text.trim();
              if (!RegExp(r'^[\x21-\x7E]{16,200}$').hasMatch(k)) return say(tr('That does not look like a whole key.'));
              store.change(() => store.dataKey = k);
              field.clear();
              say(tr('Saved. Open a trip to see its official times.'));
            }),
          ],
          const Heading('What it sees'),
          Text(tr('The number and day of the flight you ask about, your internet address, and the account you made there. So this is less private than the rest of the app, and it is off until you save a key. Your name, seat and booking reference are never sent.'), style: txt(16)),
          const SizedBox(height: 8),
          Text(tr('The key is not in your backups and not on your other devices. The app asks when you tap, and on the day of the flight at most twice an hour.'), style: txt(15, c: pal.muted)),
        ]);
      });
}
