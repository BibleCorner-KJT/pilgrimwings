// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';

import '../app.dart';
import '../i18n.dart';
import '../store.dart';
import '../version.dart';
import '../widgets.dart';
import 'timeline.dart' show emergencyInk;

/// Where the original comes from, and whether this is it.
class RealApp extends StatefulWidget {
  /// Who signed it, for the test pictures.
  final String? signer;
  const RealApp({super.key, this.signer});
  @override
  State<RealApp> createState() => _RealAppState();
}

class _RealAppState extends State<RealApp> {
  late String signer = widget.signer ?? '';

  @override
  void initState() {
    super.initState();
    if (widget.signer == null) {
      Native.signer().then((s) {
        if (mounted) setState(() => signer = s);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final real = signer == realSigner;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      const Heading('The real app'),
      if (signer.isNotEmpty)
        Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(real ? Icons.verified_rounded : Icons.warning_amber_rounded, color: real ? pal.accent : emergencyInk),
              const SizedBox(width: 12),
              Expanded(
                  child: Text(
                      real
                          ? tr('Genuine: signed by the KJT team')
                          : tr('This copy was not signed by the KJT team. It may have been changed. Get the real one from knowingjesus.today.'),
                      style: txt(16, w: 700))),
            ])),
      Text(tr('The real KJT Safe Travels™ comes only from knowingjesus.today and from github.com/BibleCorner-KJT/safe-travels.'), style: txt(15)),
      const SizedBox(height: 8),
      Text(tr('The code is free for everybody under the GPL. The name KJT Safe Travels™, the KJT name and the app icon are not: a changed copy needs a name and an icon of its own.'),
          style: txt(15, c: pal.muted)),
    ]);
  }
}
