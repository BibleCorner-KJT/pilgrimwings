// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';

import '../app.dart';
import '../facts.dart';
import '../map_view.dart';
import '../live.dart';
import '../widgets.dart';
import '../world.dart';

/// The name of a picture on the map, in the chosen language when it is ready.
String spotName(Spot s, Facts? f) => f == null
    ? s.name
    : s.land >= 0
        ? (f.landmark(s.land).$1.isEmpty ? s.name : f.landmark(s.land).$1)
        : f.picture(s.name == 'Ghana' ? 'cocoa' : world.iconName(s.icon));

/// A country's picture, a landmark or an animal: what it is, why it is there
/// and what is special.
void showSpot(BuildContext context, Spot s) => showModalBottomSheet<void>(
    context: context,
    backgroundColor: pal.surface,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (_) => SafeArea(child: SingleChildScrollView(child: SpotCard(s))));

class SpotCard extends StatefulWidget {
  final Spot s;
  const SpotCard(this.s, {super.key});
  @override
  State<SpotCard> createState() => _SpotCardState();
}

class _SpotCardState extends State<SpotCard> {
  @override
  Widget build(BuildContext context) {
    final s = widget.s;
    final f = Facts.now(() { if (mounted) setState(() {}); });
    if (f == null) return const SizedBox(height: 160);
    final icon = world.iconName(s.icon);
    final code = s.emblem < 0 ? '' : world.codeOf(s.name);
    final animal = f.animal(icon);
    final text = s.land >= 0 ? f.landmark(s.land).$2 : s.emblem >= 0 ? f.emblem(s.emblem) : animal;
    return Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 26),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Row(children: [
            SymbolIcon(icon, size: 72),
            const SizedBox(width: 18),
            Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(spotName(s, f), style: txt(24, w: 700, h: 1.15)),
              if (code.isNotEmpty)
                Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(children: [
                      Flag(code, width: 28),
                      const SizedBox(width: 10),
                      Flexible(child: Text(world.country(code), style: txt(17, c: pal.muted))),
                    ])),
            ])),
          ]),
          const SizedBox(height: 16),
          Text(text, style: txt(18, h: 1.45)),
          if (s.emblem >= 0 && animal.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(animal, style: txt(16, h: 1.4, c: pal.muted)),
          ],
        ]));
  }
}

/// A small map in a page. A tap, or the button in its corner, opens it large;
/// two fingers zoom it where it is.
class SmallMap extends StatelessWidget {
  final MapCamera cam;
  final String title;
  final ValueNotifier<MapExtra?>? extra;
  final Aircraft? selected;
  final bool only;
  final double top;
  const SmallMap(this.cam, this.title, {super.key, this.extra, this.selected, this.only = false, this.top = 0});

  void _open() => go(BigMap(cam, title, extra: extra, selected: selected, only: only));

  @override
  Widget build(BuildContext context) => Stack(children: [
        Positioned.fill(
            child: MapView(cam, extra: extra, selected: selected, onlySelected: only, onEmpty: _open)),
        PositionedDirectional(
            end: 12, bottom: 12, child: SquareButton(Icons.open_in_full_rounded, 'Open the map large', _open)),
      ]);
}

/// The same map on the whole screen.
class BigMap extends StatefulWidget {
  final MapCamera from;
  final String title;
  final ValueNotifier<MapExtra?>? extra;
  final Aircraft? selected;
  final bool only;
  const BigMap(this.from, this.title, {super.key, this.extra, this.selected, this.only = false});
  @override
  State<BigMap> createState() => _BigMapState();
}

class _BigMapState extends State<BigMap> {
  // As much as was seen on the small map, on more screen.
  late final cam = MapCamera(widget.from.centre, widget.from.zoom + .4);

  void _back() {
    final a = widget.selected, pin = widget.extra?.value?.pins.firstOrNull;
    if (a != null) {
      cam.show(a.atTime(DateTime.now()));
    } else if (pin != null) {
      cam.look(pin.pos, cam.zoom);
    } else {
      cam.look(widget.from.mid, widget.from.zoom + .4);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: pal.sea,
      body: Stack(children: [
        Positioned.fill(
            child: MapView(cam, extra: widget.extra, selected: widget.selected, onlySelected: widget.only)),
        Positioned(
            left: 16, right: 16, top: 0,
            child: SafeArea(
                child: Padding(
                    padding: const EdgeInsets.only(top: 12),
                    child: Row(children: [
                      SquareButton(Icons.close_rounded, 'Close the map', () => Navigator.of(context).pop()),
                      const SizedBox(width: 12),
                      Flexible(
                          child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                              decoration: BoxDecoration(color: pal.surface, borderRadius: BorderRadius.circular(14)),
                              child: Text(widget.title, maxLines: 1, overflow: TextOverflow.ellipsis, style: txt(16, w: 700)))),
                    ])))),
        PositionedDirectional(
            end: 16, bottom: 24,
            child: Column(children: [
              SquareButton(Icons.my_location_rounded, 'Back to the middle', _back),
              const SizedBox(height: 8),
              SquareButton(Icons.add_rounded, 'Zoom in', () => cam.look(cam.mid, cam.zoom + .8)),
              const SizedBox(height: 8),
              SquareButton(Icons.remove_rounded, 'Zoom out', () => cam.look(cam.mid, cam.zoom - .8)),
            ])),
      ]));
}
