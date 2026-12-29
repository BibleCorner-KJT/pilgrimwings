// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';

import '../app.dart';
import '../i18n.dart';
import '../live.dart';
import '../net.dart';
import '../widgets.dart';
import 'map_screen.dart';

/// All planes on earth that send an emergency signal at this moment.
class EmergencyScreen extends StatefulWidget {
  /// What to show, for the test pictures.
  final List<Aircraft>? still;
  const EmergencyScreen({super.key, this.still});
  @override
  State<EmergencyScreen> createState() => _EmergencyScreenState();
}

class _EmergencyScreenState extends State<EmergencyScreen> {
  static const _kinds = {
    '7700': ('Emergency', 'Something is wrong on board: often a sick traveller or a technical problem. The plane is let through first.'),
    '7600': ('Radio failure', 'The pilots cannot speak with the ground. They land by fixed rules and light signals.'),
    '7500': ('Unlawful interference', 'The code for a hijacking. It is nearly always sent by mistake.'),
  };
  late List<Aircraft>? list = widget.still;
  late DateTime? at = widget.still == null ? null : DateTime.now();
  bool busy = false, failed = false;
  Timer? _t;

  @override
  void initState() {
    super.initState();
    if (widget.still != null) return;
    _look();
    // Only while the page is open and in front.
    _t = Timer.periodic(const Duration(seconds: 60), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed && (ModalRoute.of(context)?.isCurrent ?? false)) _look();
    });
  }

  @override
  void dispose() {
    _t?.cancel();
    super.dispose();
  }

  Future<void> _look() async {
    if (busy || Net.off) return;
    setState(() => busy = true);
    final l = await live.emergencies(first: at == null);
    if (!mounted) return;
    setState(() {
      busy = false;
      failed = l == null;
      if (l != null) {
        list = l;
        at = DateTime.now();
      }
    });
  }

  String _where(Aircraft a) {
    final p = offline.cityNear(a.at);
    return [
      if (a.onGround) tr('On the ground') else altText(a.altFt),
      if (p != null) tr('Near {0}', [p]),
    ].join(', ');
  }

  @override
  Widget build(BuildContext context) {
    final l = list ?? const <Aircraft>[];
    return Page2('Emergencies now', [
      Text(tr('A signal says that something is wrong, not what. It can be sent by mistake, and only planes that a volunteer hears are here.'), style: txt(16, h: 1.4)),
      const SizedBox(height: 14),
      if (Net.off)
        Text(tr('Private mode is on: the app asks nobody anything.'), style: txt(17, w: 700))
      else if (at == null && !failed)
        Row(children: [
          SizedBox.square(dimension: 22, child: CircularProgressIndicator(strokeWidth: 3, color: pal.accent)),
          const SizedBox(width: 12),
          Expanded(child: Text(tr('Asking the whole world'), style: txt(17, w: 700))),
        ])
      else if (at == null)
        Text(tr('No live data right now. Trying again.'), style: txt(17, w: 700))
      else if (l.isEmpty)
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(Icons.check_circle_outline_rounded, color: pal.accent, size: 28),
          const SizedBox(width: 12),
          Expanded(child: Text(tr('No plane sends an emergency signal now. Thanks be to God.'), style: txt(18, w: 700, h: 1.35))),
        ]),
      for (final MapEntry(key: code, value: (name, words)) in _kinds.entries)
        if ([for (final a in l) if (a.squawk == code) a] case final some when some.isNotEmpty) ...[
          Heading('${tr(name)} ($code)'),
          Text(tr(words), style: txt(15, c: pal.muted)),
          const SizedBox(height: 4),
          for (final a in some) PlaneRow(a, note: _where(a), onTap: () => showOnMap(a)),
        ],
      const SizedBox(height: 16),
      if (at case final t?) Text(tr('Asked at {0}, and again every minute while this page is open.', [clock(t)]), style: txt(14, c: pal.muted)),
      if (!Net.off && widget.still == null) ...[
        const SizedBox(height: 10),
        BigButton('Ask again', _look, quiet: true, icon: Icons.refresh_rounded),
      ],
    ]);
  }
}
