// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:io';

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../app.dart';
import '../live.dart';
import '../store.dart';
import '../widgets.dart';
import '../facts.dart';
import 'way.dart';
import '../world.dart';

/// When to leave home so that you and the traveller arrive together.
DateTime leaveHomeAt(DateTime landing, int waitMin, int driveMin) =>
    landing.add(Duration(minutes: waitMin - driveMin));

String pickupText(Favourite f, Aircraft a, DateTime now) {
  final left = live.routeOf(a)?.timeLeft(a, a.atTime(now));
  if (f.drive == null || left == null) return '';
  final t = leaveHomeAt(now.add(left), f.wait, f.drive!);
  final m = t.difference(now).inMinutes;
  return m <= 0
      ? tr('Leave now to be there in time')
      : tr('Leave home at about {0} (in {1})', [clock(t), leftText(Duration(minutes: m))]);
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
                  final t = await askText(context, tr('Who is travelling?'),
                      hint: tr('Mum'), body: tr('Kept only on this device, encrypted. Leave empty to remove.'));
                  if (t != null) store.change(() => f.who = t.trim());
                },
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: Row(children: [
                      Icon(Icons.person_outline_rounded, color: pal.accent),
                      const SizedBox(width: 12),
                      Expanded(
                          child: Text(f.who.isEmpty ? tr('Who is travelling?') : f.who,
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
                title: Text(tr('Tell me when it takes off and lands'), style: txt(16, w: 700)),
                subtitle: Text(
                    Platform.isAndroid && store.background
                        ? tr('Also when the app is closed, until it lands')
                        : tr('Works while PilgrimWings is open'),
                    style: txt(14, c: pal.muted))),
            SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: f.drive != null,
                onChanged: (v) => store.change(() => f.drive = v ? 45 : null),
                title: Text(tr('I am collecting them'), style: txt(16, w: 700)),
                subtitle: Text(tr('Works out when to leave home'), style: txt(14, c: pal.muted))),
            InkWell(
                onTap: () async {
                  if (f.arr.isNotEmpty) return store.change(() => f.arr = '');
                  final t = await showTimePicker(
                      context: context,
                      helpText: tr('Arrival time on the ticket'),
                      initialTime: const TimeOfDay(hour: 12, minute: 0));
                  if (t == null) return;
                  store.change(() => f.arr =
                      '${'${t.hour}'.padLeft(2, '0')}:${'${t.minute}'.padLeft(2, '0')}');
                },
                child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 56),
                    child: Row(children: [
                      Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text(tr('Arrival time on the ticket'), style: txt(16, w: 700)),
                        Text(tr('Shows whether it is late or early'), style: txt(14, c: pal.muted)),
                      ])),
                      Text(f.arr.isEmpty ? tr('Add') : f.arr,
                          style: txt(16, w: 700, c: pal.accent)),
                      if (f.arr.isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Icon(Icons.close_rounded, size: 20, color: pal.muted),
                      ],
                    ]))),
            if (f.drive != null) ...[
              _minutes(tr('Drive to the airport'), f.drive!, 240,
                  (v) => store.change(() => f.drive = v)),
              _minutes(tr('Landing to the exit door'), f.wait, 150,
                  (v) => store.change(() => f.wait = v)),
            ],
            if (store.prayers && f.who.isNotEmpty)
              Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: BigButton(tr('Pray for {0}', [f.who]), () => go(PrayerScreen(f.who)),
                      quiet: true)),
          ]);
}

/// Scripture only, King James Version. Open to everyone at any time; with a
/// name when it is opened from the flight of somebody who was named.
class PrayerScreen extends StatelessWidget {
  final String who;
  const PrayerScreen(this.who, {super.key});

  static const _parts = <(String, List<(String, List<String>)>)>[
    ('Leaving on a trip', [
      ('Psalm 139:9-10', [
        'If I take the wings of the morning, and dwell in the uttermost parts of the sea;',
        'Even there shall thy hand lead me, and thy right hand shall hold me.',
      ]),
      ('Isaiah 40:31', [
        'But they that wait upon the LORD shall renew their strength; they shall mount up with wings as eagles; they shall run, and not be weary; and they shall walk, and not faint.',
      ]),
      ('Psalm 121', [
        'I will lift up mine eyes unto the hills, from whence cometh my help.',
        'My help cometh from the LORD, which made heaven and earth.',
        'He will not suffer thy foot to be moved: he that keepeth thee will not slumber.',
        'Behold, he that keepeth Israel shall neither slumber nor sleep.',
        'The LORD is thy keeper: the LORD is thy shade upon thy right hand.',
        'The sun shall not smite thee by day, nor the moon by night.',
        'The LORD shall preserve thee from all evil: he shall preserve thy soul.',
        'The LORD shall preserve thy going out and thy coming in from this time forth, and even for evermore.',
      ]),
      ('Numbers 6:24-26', [
        'The LORD bless thee, and keep thee:',
        'The LORD make his face shine upon thee, and be gracious unto thee:',
        'The LORD lift up his countenance upon thee, and give thee peace.',
      ]),
    ]),
    ('On the way', [
      ('Psalm 107:23-24', [
        'They that go down to the sea in ships, that do business in great waters;',
        'These see the works of the LORD, and his wonders in the deep.',
      ]),
      ('Luke 24:15, 29', [
        'And it came to pass, that, while they communed together and reasoned, Jesus himself drew near, and went with them.',
        'But they constrained him, saying, Abide with us: for it is toward evening, and the day is far spent. And he went in to tarry with them.',
      ]),
      ('Matthew 10:16-20', [
        'Behold, I send you forth as sheep in the midst of wolves: be ye therefore wise as serpents, and harmless as doves.',
        'But beware of men: for they will deliver you up to the councils, and they will scourge you in their synagogues;',
        'And ye shall be brought before governors and kings for my sake, for a testimony against them and the Gentiles.',
        'But when they deliver you up, take no thought how or what ye shall speak: for it shall be given you in that same hour what ye shall speak.',
        'For it is not ye that speak, but the Spirit of your Father which speaketh in you.',
      ]),
      ('Matthew 28:18-20', [
        'And Jesus came and spake unto them, saying, All power is given unto me in heaven and in earth.',
        'Go ye therefore, and teach all nations, baptizing them in the name of the Father, and of the Son, and of the Holy Ghost:',
        'Teaching them to observe all things whatsoever I have commanded you: and, lo, I am with you alway, even unto the end of the world. Amen.',
      ]),
    ]),
    ('After a safe arrival', [
      ('Psalm 107:1, 29-30', [
        'O give thanks unto the LORD, for he is good: for his mercy endureth for ever.',
        'He maketh the storm a calm, so that the waves thereof are still.',
        'Then are they glad because they be quiet; so he bringeth them unto their desired haven.',
      ]),
    ]),
    ('For the journey of life', [
      ('Luke 6:38', [
        'Give, and it shall be given unto you; good measure, pressed down, and shaken together, and running over, shall men give into your bosom. For with the same measure that ye mete withal it shall be measured to you again.',
      ]),
      ('Matthew 13:31-32', [
        'Another parable put he forth unto them, saying, The kingdom of heaven is like to a grain of mustard seed, which a man took, and sowed in his field:',
        'Which indeed is the least of all seeds: but when it is grown, it is the greatest among herbs, and becometh a tree, so that the birds of the air come and lodge in the branches thereof.',
      ]),
      ('Matthew 25:14, 21', [
        'For the kingdom of heaven is as a man travelling into a far country, who called his own servants, and delivered unto them his goods.',
        'His lord said unto him, Well done, thou good and faithful servant: thou hast been faithful over a few things, I will make thee ruler over many things: enter thou into the joy of thy lord.',
      ]),
      ('Genesis 41:48, 56', [
        'And he gathered up all the food of the seven years, which were in the land of Egypt, and laid up the food in the cities: the food of the field, which was round about every city, laid he up in the same.',
        'And the famine was over all the face of the earth: And Joseph opened all the storehouses, and sold unto the Egyptians; and the famine waxed sore in the land of Egypt.',
      ]),
    ]),
  ];

  @override
  Widget build(BuildContext context) => Page2(who.isEmpty ? tr('Prayers') : tr('For {0}', [who]), [
        if (who.isEmpty)
          Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(tr('For you, and for everyone who travels.'),
                  style: txt(16, c: pal.muted))),
        _Longer(who.isEmpty ? const ['before'] : const ['for'], who),
        for (final (t, l) in _parts) ...[
          Padding(
              padding: const EdgeInsets.only(top: 26, bottom: 4),
              child: Semantics(header: true, child: Text(tr(t), style: txt(22, w: 700)))),
          for (final (ref, lines) in [
            for (final (r, v) in l)
              if (world.verses(r) case final x?) (x.first, x.sublist(1)) else (r, v)
          ]) ...[
            Padding(
                padding: const EdgeInsets.only(top: 14, bottom: 6),
                child: Text(ref, style: txt(15, w: 700, c: pal.accent))),
            for (final v in lines)
              Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(v, style: txt(18, h: 1.5))),
          ],
        ],
        if (who.isEmpty) ...[
          const _Longer(['after'], ''),
          const PrayFor(),
        ],
        const SizedBox(height: 16),
        Text(
            world.verses('note')?.first ??
            'King James Version. In Bibles that follow the Greek numbering these are Psalms 138, 120 and 106.',
            style: txt(14, c: pal.muted)),
      ]);
}

/// The prayers of the Church for travellers, in plain words of today.
class _Longer extends StatefulWidget {
  final List<String> which;
  final String who;
  const _Longer(this.which, this.who);
  @override
  State<_Longer> createState() => _LongerState();
}

class _LongerState extends State<_Longer> {
  @override
  Widget build(BuildContext context) {
    final f = Facts.now(() { if (mounted) setState(() {}); });
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final w in widget.which) ...[
        Padding(
            padding: const EdgeInsets.only(top: 26, bottom: 8),
            child: Semantics(
                header: true,
                child: Text(
                    tr(switch (w) { 'before' => 'Prayer before a journey', 'after' => 'Thanks after a journey', _ => 'A short prayer' }),
                    style: txt(22, w: 700)))),
        Text((f?.prayer(w) ?? '').replaceAll('{0}', widget.who), style: txt(18, h: 1.5)),
      ],
    ]);
  }
}
