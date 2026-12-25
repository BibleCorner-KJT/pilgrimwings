// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';
import 'package:zxing_lib/common.dart';
import 'package:zxing_lib/qrcode.dart';
import 'package:zxing_lib/zxing.dart';

import '../app.dart';
import '../i18n.dart';
import '../share_trip.dart';
import '../store.dart';
import '../widgets.dart';

BitMatrix? _code(String s) {
  try {
    return QRCodeWriter().encode(s, BarcodeFormat.qrCode, 0, 0, const EncodeHint(margin: 2));
  } catch (_) {
    return null;
  }
}

class _Qr extends CustomPainter {
  final BitMatrix m;
  const _Qr(this.m);
  @override
  void paint(Canvas canvas, Size s) {
    canvas.drawRect(Offset.zero & s, Paint()..color = Colors.white);
    final k = s.width / m.width, p = Paint()..color = Colors.black..isAntiAlias = false;
    for (var y = 0; y < m.height; y++) {
      for (var x = 0; x < m.width; x++) {
        if (m.get(x, y)) canvas.drawRect(Rect.fromLTWH(x * k, y * k, k + .4, k + .4), p);
      }
    }
  }

  @override
  bool shouldRepaint(_Qr o) => o.m != m;
}

/// Hands flights to somebody else: as a message, or as a code to photograph.
class ShareTrips extends StatefulWidget {
  final List<Trip> trips;
  const ShareTrips(this.trips, {super.key});
  @override
  State<ShareTrips> createState() => _ShareTripsState();
}

class _ShareTripsState extends State<ShareTrips> {
  bool details = false;

  @override
  Widget build(BuildContext context) {
    // One line for each flight, however many people sit in it.
    final l = <Trip>[];
    for (final t in widget.trips) {
      if (!l.any((x) => x.together(t))) l.add(t);
    }
    final secret = l.any((t) => t.ref.isNotEmpty || t.seat.isNotEmpty);
    final code = _code(tripCode(l, details: details));
    return Page2(tr('Share'), [
      for (final t in l)
        Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
                [
                  offline.flightLabel(t.callsign),
                  tr('{0} to {1}', [offline.airport(t.from)?.place ?? t.from, offline.airport(t.to)?.place ?? t.to]),
                  dayText(DateTime.parse(t.day))
                ].where((s) => s.isNotEmpty).join(', '),
                style: txt(17, w: 700))),
      if (secret)
        SwitchListTile(
            contentPadding: EdgeInsets.zero,
            value: details,
            onChanged: (v) => setState(() => details = v),
            title: Text(tr('With seat and booking reference'), style: txt(16, w: 700)),
            subtitle: Text(tr('Only for people you trust: with it and your last name, somebody can change your booking'),
                style: txt(14, c: pal.muted))),
      const SizedBox(height: 14),
      BigButton(tr('Send as a message'), () async {
        final menu = await Native.share(tripMessage(l, details: details));
        if (!menu) say(tr('Copied. Paste it in a message'));
      }, icon: Icons.share_rounded),
      if (code != null) ...[
        Heading(tr('Or side by side')),
        Text(tr('On the other phone: Trips, Add, Take a photo.'), style: txt(16)),
        const SizedBox(height: 12),
        Center(
            child: ClipRRect(
                borderRadius: BorderRadius.circular(14),
                child: Semantics(
                    label: tr('Code of the trip'),
                    child: CustomPaint(size: const Size(270, 270), painter: _Qr(code))))),
      ],
      const SizedBox(height: 16),
      Text(tr('Names, passports and your other trips are never part of it.'), style: txt(14, c: pal.muted)),
    ]);
  }
}
