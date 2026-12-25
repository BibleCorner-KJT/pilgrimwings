// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../app.dart';
import '../geo.dart';
import '../live.dart';
import '../widgets.dart';
import 'map_screen.dart';

/// The planes that are on the map right now, as a list.
class PlanesScreen extends StatefulWidget {
  const PlanesScreen({super.key});
  @override
  State<PlanesScreen> createState() => _PlanesScreenState();
}

class _PlanesScreenState extends State<PlanesScreen> {
  int by = 0;

  bool _seen(Aircraft a) {
    final s = mainCamera.size, c = mainCamera.toScreen(project(a.lat, a.lon));
    return (Offset.zero & s).contains(c);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: Listenable.merge([live, filter]),
      builder: (context, _) {
        final mid = mainCamera.centre;
        final l = [
          for (final a in live.planes.values)
            if (filter.shows(a) && _seen(a)) a
        ];
        final far = {for (final a in l) a: distanceKm(a.at, mid)};
        String name(Aircraft a) => offline.airlineOf(a.callsign)?.name ?? '~${a.callsign}';
        l.sort((x, y) => switch (by) {
              0 => far[x]!.compareTo(far[y]!),
              1 => (y.altFt ?? 0).compareTo(x.altFt ?? 0),
              2 => (y.speedKt ?? 0).compareTo(x.speedKt ?? 0),
              _ => name(x).compareTo(name(y)),
            });
        return Page2('Planes on the map', [
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final (i, n) in const ['Nearest', 'Highest', 'Fastest', 'Airline'].indexed)
              Chip2(n, by == i, () => setState(() => by = i)),
          ]),
          Heading(tr('{0} planes', [thousands(l.length)])),
          for (final a in l.take(150))
            PlaneRow(a,
                right: switch (by) {
                  1 => altText(a.altFt),
                  2 => speedText(a.speedKt),
                  _ => distText(far[a]!),
                }),
          if (l.length > 150)
            Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(tr('The first 150 are shown. Zoom in for a shorter list.'),
                    style: txt(14, c: pal.muted))),
          if (l.isEmpty)
            Text(tr('No planes on this part of the map.'), style: txt(16, c: pal.muted)),
        ]);
      });
}
