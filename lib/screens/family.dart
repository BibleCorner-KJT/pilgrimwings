import 'dart:io';

import 'package:flutter/material.dart';

import '../app.dart';
import '../live.dart';
import '../store.dart';
import '../widgets.dart';

/// When to leave home so that you and the traveller arrive together.
DateTime leaveHomeAt(DateTime landing, int waitMin, int driveMin) =>
    landing.add(Duration(minutes: waitMin - driveMin));

String pickupText(Favourite f, Aircraft a, DateTime now) {
  final left = live.routeOf(a)?.timeLeft(a, a.atTime(now));
  if (f.drive == null || left == null) return '';
  final t = leaveHomeAt(now.add(left), f.wait, f.drive!);
  final m = t.difference(now).inMinutes;
  return m <= 0
      ? 'Leave now to be there in time'
      : 'Leave home at about ${clock(t)} (in ${leftText(Duration(minutes: m))})';
}

class PickupNote extends StatelessWidget {
  final String s;
  const PickupNote(this.s, {super.key});
  @override
  Widget build(BuildContext context) => Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration:
          BoxDecoration(color: pal.accent, borderRadius: BorderRadius.circular(14)),
      child: Row(children: [
        Icon(Icons.directions_car_filled_outlined, color: pal.onAccent),
        const SizedBox(width: 10),
        Expanded(child: Text(s, style: txt(16, w: 700, c: pal.onAccent))),
      ]));
}

/// Everything that can be set for a followed flight or plane.
class JourneySettings extends StatelessWidget {
  final Favourite f;
  const JourneySettings(this.f, {super.key});

  Widget _minutes(String label, int v, int max, ValueChanged<int> set) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Expanded(child: Text(label, style: txt(15))),
              Text(leftText(Duration(minutes: v)), style: figure(15)),
            ]),
            Slider(
                value: v.toDouble().clamp(0, max.toDouble()),
                max: max.toDouble(),
                divisions: max ~/ 5,
                label: leftText(Duration(minutes: v)),
                onChanged: (x) => set(x.round())),
          ]);

  @override
  Widget build(BuildContext context) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InkWell(
                onTap: () async {
                  final t = await askText(context, 'Who is travelling?',
                      hint: 'Mum', body: 'Kept only on this device, encrypted. Leave empty to remove.');
                  if (t != null) store.change(() => f.who = t.trim());
                },
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: Row(children: [
                      Icon(Icons.person_outline_rounded, color: pal.accent),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Text(f.who.isEmpty ? 'Who is travelling?' : f.who,
                              style: txt(16, w: 700))),
                      Icon(Icons.edit_outlined, size: 20, color: pal.muted),
                    ]))),
            SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: f.alert,
                onChanged: (v) {
                  store.change(() => f.alert = v);
                  if (v) Native.askNotify();
                },
                title: Text('Tell me when it takes off and lands', style: txt(16, w: 700)),
                subtitle: Text(
                    Platform.isAndroid && store.background
                        ? 'Also when the app is closed, until it lands'
                        : 'Works while Safe Travels is open',
                    style: txt(14, c: pal.muted))),
            SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: f.drive != null,
                onChanged: (v) => store.change(() => f.drive = v ? 45 : null),
                title: Text('I am collecting them', style: txt(16, w: 700)),
                subtitle: Text('Works out when to leave home', style: txt(14, c: pal.muted))),
            if (f.drive != null) ...[
              _minutes('Drive to the airport', f.drive!, 240,
                  (v) => store.change(() => f.drive = v)),
              _minutes('Landing to the exit door', f.wait, 150,
                  (v) => store.change(() => f.wait = v)),
            ],
            if (store.prayers && f.who.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: BigButton('Pray for ${f.who}', () => go(PrayerScreen(f.who)),
                      quiet: true)),
          ]);
}

/// Scripture only, King James Version.
class PrayerScreen extends StatelessWidget {
  final String who;
  const PrayerScreen(this.who, {super.key});

  static const _items = [
    ('On the way', 'Psalm 121 (120 in the Greek numbering)', [
      'I will lift up mine eyes unto the hills, from whence cometh my help.',
      'My help cometh from the LORD, which made heaven and earth.',
      'He will not suffer thy foot to be moved: he that keepeth thee will not slumber.',
      'Behold, he that keepeth Israel shall neither slumber nor sleep.',
      'The LORD is thy keeper: the LORD is thy shade upon thy right hand.',
      'The sun shall not smite thee by day, nor the moon by night.',
      'The LORD shall preserve thee from all evil: he shall preserve thy soul.',
      'The LORD shall preserve thy going out and thy coming in from this time forth, and even for evermore.',
    ]),
    ('A blessing', 'Numbers 6:24-26', [
      'The LORD bless thee, and keep thee:',
      'The LORD make his face shine upon thee, and be gracious unto thee:',
      'The LORD lift up his countenance upon thee, and give thee peace.',
    ]),
    ('Thanksgiving after a safe arrival', 'Psalm 107:1, 29-30 (106 in the Greek numbering)', [
      'O give thanks unto the LORD, for he is good: for his mercy endureth for ever.',
      'He maketh the storm a calm, so that the waves thereof are still.',
      'Then are they glad because they be quiet; so he bringeth them unto their desired haven.',
    ]),
  ];

  @override
  Widget build(BuildContext context) => Page2('For $who', [
        for (final (t, ref, lines) in _items) ...[
          Heading(t),
          for (final l in lines)
            Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(l, style: txt(18, h: 1.5))),
          Text('$ref, King James Version', style: txt(14, c: pal.muted)),
          const SizedBox(height: 8),
        ],
      ]);
}
