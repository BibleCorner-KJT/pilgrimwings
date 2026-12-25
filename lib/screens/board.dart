// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import '../app.dart';
import '../i18n.dart';
import '../offline.dart';
import '../widgets.dart';

/// The airport's own page, and a board of its flights. Which gate a flight
/// uses is not free data, so the app shows the way to where it is written.
class Boards extends StatefulWidget {
  final Airport a;
  const Boards(this.a, {super.key});

  static Map? _sites;
  static Future<Map> sites() async =>
      _sites ??= jsonDecode(await rootBundle.loadString('assets/sites.json')) as Map;

  /// Works for every airport with a three-letter code.
  static String board(Airport a, bool leaving) =>
      'https://www.flightstats.com/v2/flight-tracker/${leaving ? 'departures' : 'arrivals'}/${a.iata}';

  @override
  State<Boards> createState() => _BoardsState();
}

class _BoardsState extends State<Boards> {
  String site = '';

  @override
  void initState() {
    super.initState();
    Boards.sites().then((m) { if (mounted) setState(() => site = '${m[widget.a.icao] ?? ''}'); });
  }

  @override
  Widget build(BuildContext context) {
    final a = widget.a;
    if (site.isEmpty && a.iata.length != 3) return const SizedBox.shrink();
    final host = Uri.tryParse(site)?.host.replaceFirst('www.', '') ?? '';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Heading(tr('Exact times and gates')),
      if (site.isNotEmpty)
        BigButton(tr('Official website of the airport'), () => leaveApp(context, site, host), icon: Icons.verified_outlined),
      if (a.iata.length == 3) ...[
        if (site.isNotEmpty) const SizedBox(height: 10),
        Row(children: [
          Expanded(
              child: BigButton('Departures', () => leaveApp(context, Boards.board(a, true), 'flightstats.com'),
                  quiet: true, icon: Icons.flight_takeoff_rounded)),
          const SizedBox(width: 10),
          Expanded(
              child: BigButton('Arrivals', () => leaveApp(context, Boards.board(a, false), 'flightstats.com'),
                  quiet: true, icon: Icons.flight_land_rounded)),
        ]),
      ],
      const SizedBox(height: 8),
      Text(
          tr('These open in your browser. Gates can change until the last minute, so the screens at the airport are always right.'),
          style: txt(14, c: pal.muted)),
    ]);
  }
}
