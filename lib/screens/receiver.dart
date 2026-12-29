// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';

import '../app.dart';
import '../i18n.dart';
import '../widgets.dart';

/// How anybody can hear the planes over his own house and share them.
class ReceiverScreen extends StatelessWidget {
  const ReceiverScreen({super.key});

  static const _need = [
    (Icons.settings_input_antenna_rounded, 'An antenna for 1090 MHz', 'It stands upright, best outside or at a window with a wide view of the sky'),
    (Icons.usb_rounded, 'A small radio stick', 'It looks like a USB stick; the antenna is plugged into it'),
    (Icons.memory_rounded, 'A small computer', 'For example a Raspberry Pi with its power supply and memory card. It stays on day and night'),
  ];
  static const _steps = [
    'Load the free ADSB Feeder Image from adsb.im and write it to the memory card with the program Raspberry Pi Imager.',
    'Plug the antenna and the radio stick in, put the card in and switch the computer on.',
    'Open the page adsb-feeder.local in your home network and type in where the antenna stands.',
    'Choose who may get your planes. PilgrimWings listens to adsb.lol and adsb.fi.',
  ];

  Widget _row(Widget lead, String title, [String note = '']) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 9),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        SizedBox(width: 40, child: lead),
        Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(tr(title), style: txt(17, w: note.isEmpty ? 500 : 700, h: 1.35)),
          if (note.isNotEmpty) Text(tr(note), style: txt(15, c: pal.muted)),
        ])),
      ]));

  @override
  Widget build(BuildContext context) => Page2('A receiver at home', [
        Text(tr('Every plane calls out where it is. Volunteers hear this with a small antenna and share it with everybody; that is where the planes on your map come from.'), style: txt(17, h: 1.4)),
        const SizedBox(height: 12),
        Text(tr('Where nobody listens, the map stays empty. One new receiver in South America, Africa or on an island can show hundreds of planes a day, as far as 300 km around it.'), style: txt(17, w: 650, h: 1.4)),
        const Heading('What you need'),
        for (final (i, t, n) in _need) _row(Icon(i, color: pal.accent, size: 26), t, n),
        Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(tr('Together often 80 to 180 euros. Ready-made sets can be bought as well.'), style: txt(16, c: pal.muted))),
        const Heading('How it is done'),
        for (final (i, s) in _steps.indexed) _row(Text('${i + 1}', style: figure(20, c: pal.accent)), s),
        const SizedBox(height: 14),
        BigButton('Open the guide at adsb.im', () => leaveApp(context, 'https://adsb.im/howto', 'adsb.im'), icon: Icons.open_in_new_rounded),
        const SizedBox(height: 10),
        BigButton('Open adsb.lol', () => leaveApp(context, 'https://www.adsb.lol/docs/get-started/introduction/', 'adsb.lol'), quiet: true, icon: Icons.open_in_new_rounded),
        const Heading('Good to know'),
        Text(tr('The networks learn about where your antenna stands. Switch on the privacy setting there if it should not be shown on their maps. In a few countries listening to planes is not allowed: ask first.'), style: txt(16, h: 1.4)),
      ]);
}
