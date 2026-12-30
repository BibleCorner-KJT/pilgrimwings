// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'airline_colors.dart';
import 'app.dart';
import 'i18n.dart';
import 'live.dart';
import 'looks.dart';
import 'offline.dart';
import 'screens/airport.dart';
import 'screens/flight.dart';
import 'store.dart';
import 'world.dart';

class PlaneIcon extends StatelessWidget {
  final PlaneShape shape;
  final double size, turn;
  final Color color;
  const PlaneIcon(this.shape, {super.key, this.size = 28, this.turn = 0, required this.color});

  @override
  Widget build(BuildContext context) => SizedBox.square(
      dimension: size,
      child: CustomPaint(painter: _PlanePainter(shape, turn, color, size)));
}

class _PlanePainter extends CustomPainter {
  final PlaneShape s;
  final double turn, size;
  final Color c;
  _PlanePainter(this.s, this.turn, this.c, this.size);

  @override
  void paint(Canvas canvas, Size sz) {
    canvas.translate(sz.width / 2, sz.height / 2);
    canvas.rotate(turn * 3.14159265 / 180);
    canvas.scale(size / s.size);
    canvas.drawPath(s.path, Paint()..color = c);
  }

  @override
  bool shouldRepaint(_PlanePainter o) =>
      o.s != s || o.turn != turn || o.c != c || o.size != size;
}

/// Whether an airline badge can be shown for this flight.
bool hasBadge(String callsign) => offline.airlineOf(callsign) != null;

/// A plain tail fin in the airline's two colours with its code, and the flag
/// of its country. Drawn here; no airline logos.
class AirlineFin extends StatelessWidget {
  final String callsign;
  final double size;
  const AirlineFin(this.callsign, {super.key, this.size = 40});

  @override
  Widget build(BuildContext context) => hasBadge(callsign)
      ? AirlineBadge(callsign.substring(0, 3), size: size)
      : const SizedBox.shrink();
}

/// Airlines whose fin simply shows their country's flag.
const _flagFins = {'MEA', 'QTR'};

class AirlineBadge extends StatelessWidget {
  final String line;
  final double size;
  const AirlineBadge(this.line, {super.key, this.size = 40});

  @override
  Widget build(BuildContext context) {
    final a = offline.airlines[line];
    final flag = world.countryOfAirline(a);
    final c = airlineColors('${line}1') ??
        world.flagColors(flag) ??
        (const Color(0xFF5B7D85), const Color(0xFFA3BCBE));
    if (_flagFins.contains(line) && flag != null) {
      return Semantics(
          label: a?.name ?? line,
          child: CustomPaint(
              size: Size(size * 1.2, size),
              painter: _FinPainter(c.$1, c.$2, pal.edge, flag: world.flagRect(flag))));
    }
    return SizedBox(
        width: size * 1.36,
        height: size * 1.08,
        child: Stack(children: [
          _fin(a, c),
          if (flag != null)
            Positioned(right: 0, bottom: 0, child: Flag(flag, width: size * .52)),
        ]));
  }

  Widget _fin(Airline? a, (Color, Color) c) {
    final light = c.$1.computeLuminance() > .4;
    return Semantics(
        label: a?.name ?? line,
        child: CustomPaint(
            painter: _FinPainter(c.$1, c.$2, pal.edge),
            child: SizedBox(
                width: size * 1.2,
                height: size,
                child: Align(
                    alignment: const Alignment(.45, -.35),
                    child: ExcludeSemantics(
                        child: Text(a == null || a.iata.isEmpty ? line : a.iata,
                            textScaler: TextScaler.noScaling,
                            style: figure(size * .34,
                                c: light ? const Color(0xFF101010) : Colors.white)))))));
  }
}

class _FinPainter extends CustomPainter {
  final Color main, second, edge;
  final Rect? flag;
  _FinPainter(this.main, this.second, this.edge, {this.flag});

  @override
  void paint(Canvas canvas, Size s) {
    final w = s.width, h = s.height;
    final fin = Path()
      ..moveTo(w * .02, h)
      ..quadraticBezierTo(w * .2, h * .86, w * .34, h * .3)
      ..quadraticBezierTo(w * .4, h * .04, w * .54, 0)
      ..lineTo(w * .97, 0)
      ..lineTo(w * .91, h)
      ..close();
    canvas.save();
    canvas.clipPath(fin);
    canvas.drawRect(Offset.zero & s, Paint()..color = main);
    if (flag case final r?) {
      // The flag fills the fin, wide enough to keep its proportions.
      final fw = h * 4 / 3;
      canvas.drawImageRect(world.flags, r, Rect.fromLTWH(w * .6 - fw / 2, 0, fw, h),
          Paint()..filterQuality = FilterQuality.medium);
    }
    if (flag == null) {
      canvas.drawPath(
          Path()
            ..moveTo(0, h * .84)
            ..lineTo(w, h * .7)
            ..lineTo(w, h)
            ..lineTo(0, h)
            ..close(),
          Paint()..color = second);
    }
    canvas.restore();
    canvas.drawPath(
        fin,
        Paint()
          ..color = edge
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1);
  }

  @override
  bool shouldRepaint(_FinPainter o) => o.main != main || o.second != second || o.flag != flag;
}

class SquareButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool on;
  final int badge;
  const SquareButton(this.icon, this.label, this.onTap,
      {super.key, this.on = false, this.badge = 0});

  @override
  Widget build(BuildContext context) => Semantics(
      button: true,
      label: tr(label),
      child: Tooltip(
          message: tr(label),
          child: Material(
              color: on ? pal.accent : pal.surface,
              borderRadius: BorderRadius.circular(16),
              elevation: 3,
              shadowColor: Colors.black45,
              child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: onTap,
                  child: SizedBox.square(
                      dimension: 50,
                      child: Badge(
                          isLabelVisible: badge > 0,
                          label: Text('$badge'),
                          backgroundColor: pal.accent,
                          textColor: pal.onAccent,
                          offset: const Offset(-8, 8),
                          child: Center(
                              child: Icon(icon,
                                  color: on ? pal.onAccent : pal.ink))))))));
}

class Chip2 extends StatelessWidget {
  final String text;
  final bool on;
  final VoidCallback onTap;
  final VoidCallback? onLong;
  const Chip2(this.text, this.on, this.onTap, {super.key, this.onLong});

  @override
  Widget build(BuildContext context) => Semantics(
      selected: on,
      button: true,
      child: Material(
          color: on ? pal.accent : Colors.transparent,
          shape: StadiumBorder(
              side: BorderSide(color: on ? pal.accent : pal.edge, width: 1.5)),
          child: InkWell(
              customBorder: const StadiumBorder(),
              onTap: onTap,
              onLongPress: onLong,
              child: Container(
                  constraints: const BoxConstraints(minHeight: 44),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(mainAxisSize: MainAxisSize.min, children: [
                    Text(tr(text),
                        style: txt(15, w: 600, c: on ? pal.onAccent : pal.ink))
                  ])))));
}

class BigButton extends StatelessWidget {
  final String text;
  final VoidCallback? onTap;
  final bool quiet;
  final IconData? icon;
  const BigButton(this.text, this.onTap, {super.key, this.quiet = false, this.icon});

  @override
  Widget build(BuildContext context) {
    final ink = quiet ? pal.ink : pal.onAccent;
    return Material(
        color: quiet ? Colors.transparent : pal.accent,
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: quiet ? BorderSide(color: pal.edge, width: 1.5) : BorderSide.none),
        child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: onTap,
            child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 50),
                child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          if (icon != null) ...[
                            Icon(icon, color: ink, size: 21),
                            const SizedBox(width: 8)
                          ],
                          Flexible(
                              child: FittedBox(
                                  fit: BoxFit.scaleDown,
                                  child: Text(tr(text),
                                      maxLines: 1,
                                      style: txt(16, w: 700, c: ink))))
                        ])))));
  }
}

class FollowButton extends StatelessWidget {
  final FavKind kind;
  final String id;
  const FollowButton(this.kind, this.id, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (_, __) {
        final on = store.fav(kind, id) != null;
        return BigButton(on ? tr('Following') : tr('Follow'), () => toggleFav(kind, id),
            quiet: !on, icon: on ? Icons.star_rounded : Icons.star_outline_rounded);
      });
}

/// The same as [FollowButton], as a star beside a row.
class StarButton extends StatelessWidget {
  final FavKind kind;
  final String id;
  const StarButton(this.kind, this.id, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (_, __) {
        final on = store.fav(kind, id) != null;
        return IconButton(
            tooltip: on ? tr('Following') : tr('Follow'),
            onPressed: () => toggleFav(kind, id),
            icon: Icon(on ? Icons.star_rounded : Icons.star_outline_rounded, color: pal.accent, size: 28));
      });
}

/// The star of a trip: all its flights at once. Without a flight number there
/// is nothing to follow yet, so it leads to where the number is typed in.
class TripStar extends StatelessWidget {
  final List<Trip> l;
  final VoidCallback edit;
  const TripStar(this.l, this.edit, {super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (_, __) {
        final ids = {for (final t in l) if (t.callsign.isNotEmpty) t.callsign};
        final on = ids.isNotEmpty && ids.every((c) => store.fav(FavKind.flight, c) != null);
        return IconButton(
            tooltip: on ? tr('Following') : tr('Follow'),
            onPressed: () {
              if (ids.isEmpty) {
                edit();
                say(tr('Add the flight number first, then tap the star.'));
              } else if (ids.length == 1) {
                toggleFav(FavKind.flight, ids.first);
              } else {
                final was = [...store.favs];
                store.change(() {
                  for (final c in ids) {
                    if ((store.fav(FavKind.flight, c) != null) == on) store.toggle(FavKind.flight, c);
                  }
                });
                on
                    ? sayUndo(tr('Removed from your favourites'), () => store.change(() => store.favs
                        ..clear()
                        ..addAll(was)))
                    : say(tr('Added to your favourites'));
              }
            },
            icon: Icon(on ? Icons.star_rounded : Icons.star_outline_rounded, color: pal.accent, size: 28));
      });
}

class Segments extends StatelessWidget {
  final List<String> names;
  final int at;
  final ValueChanged<int> pick;
  const Segments(this.names, this.at, this.pick, {super.key});

  @override
  Widget build(BuildContext context) => Container(
      padding: const EdgeInsets.all(4),
      decoration:
          BoxDecoration(color: pal.sea, borderRadius: BorderRadius.circular(16)),
      child: Row(children: [
        for (var i = 0; i < names.length; i++)
          Expanded(
              child: Semantics(
                  selected: i == at,
                  button: true,
                  child: Material(
                      color: i == at ? pal.ink : Colors.transparent,
                      borderRadius: BorderRadius.circular(12),
                      child: InkWell(
                          borderRadius: BorderRadius.circular(12),
                          onTap: () => pick(i),
                          child: SizedBox(
                              height: 44,
                              child: Center(
                                  child: FittedBox(
                                      fit: BoxFit.scaleDown,
                                      child: Text(tr(names[i]),
                                          style: txt(15,
                                              w: 700,
                                              c: i == at ? pal.surface : pal.muted)))))))))
      ]));
}

class Stat extends StatelessWidget {
  final String label, value;
  const Stat(this.label, this.value, {super.key});

  @override
  Widget build(BuildContext context) => Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(tr(label), style: txt(14, c: pal.muted)),
            FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(value, style: figure(17)))
          ]);
}

class Stats extends StatelessWidget {
  final List<(String, String)> items;
  const Stats(this.items, {super.key});

  @override
  Widget build(BuildContext context) => Row(children: [
        for (final (i, s) in items.indexed) ...[
          if (i > 0) const SizedBox(width: 10),
          Expanded(child: Stat(s.$1, s.$2))
        ]
      ]);
}

/// ATH ——✈—— LHR
class RouteLine extends StatelessWidget {
  final FlightRoute r;
  final double progress;
  final PlaneShape shape;
  final double size;
  const RouteLine(this.r, this.progress, this.shape, {super.key, this.size = 34});

  @override
  Widget build(BuildContext context) => Directionality(
      // From left to right in every language, as on a ticket.
      textDirection: TextDirection.ltr,
      child: Column(children: [
        Row(children: [
          Text(r.from.code, style: figure(size, h: 1.1)),
          const SizedBox(width: 12),
          Expanded(
              child: SizedBox(
                  height: 34,
                  child: LayoutBuilder(builder: (_, b) {
                    final x = b.maxWidth * progress;
                    return Stack(clipBehavior: Clip.none, children: [
                      Positioned(
                          left: 0, right: 0, top: 15,
                          child: Container(
                              height: 4,
                              decoration: BoxDecoration(
                                  color: pal.shore,
                                  borderRadius: BorderRadius.circular(2)))),
                      Positioned(
                          left: 0, width: x, top: 15,
                          child: Container(
                              height: 4,
                              decoration: BoxDecoration(
                                  color: pal.accent,
                                  borderRadius: BorderRadius.circular(2)))),
                      Positioned(
                          left: (x - 15).clamp(-4.0, b.maxWidth - 26), top: 2,
                          child: PlaneIcon(shape, size: 30, turn: 90, color: pal.accent)),
                    ]);
                  }))),
          const SizedBox(width: 12),
          Text(r.to.code, style: figure(size, h: 1.1)),
        ]),
        const SizedBox(height: 4),
        Row(children: [
          Expanded(child: Text(r.from.place, style: txt(14, c: pal.muted))),
          const SizedBox(width: 12),
          Expanded(
              child: Text(r.to.place,
                  textAlign: TextAlign.right, style: txt(14, c: pal.muted))),
        ])
      ]));
}

class AirportRow extends StatelessWidget {
  final Airport a;
  final VoidCallback? onTap;
  final String? note;
  const AirportRow(this.a, {super.key, this.onTap, this.note});

  @override
  Widget build(BuildContext context) => InkWell(
      onTap: onTap ?? () => go(AirportScreen(a)),
      child: Container(
          constraints: const BoxConstraints(minHeight: 62),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration:
              BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
          child: Row(children: [
            SizedBox(width: 62, child: Text(a.code, style: figure(18))),
            Flag(world.countryCode(a.country), width: 26),
            const SizedBox(width: 12),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                  Text('${a.place}, ${world.country(a.country)}',
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: txt(16, w: 700)),
                  Text(a.shortName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: txt(14, c: pal.muted)),
                ])),
            if (note != null) Text(note!, style: txt(14, w: 600, c: pal.accent)),
          ])));
}

class PlaneRow extends StatelessWidget {
  final Aircraft a;
  final String? right;

  /// A second line under the name, for a reason.
  final String? note;
  final VoidCallback? onTap;
  const PlaneRow(this.a, {super.key, this.right, this.note, this.onTap});

  @override
  Widget build(BuildContext context) {
    final line = offline.airlineOf(a.callsign);
    return InkWell(
        onTap: onTap ?? () => go(FlightScreen(a)),
        child: Container(
            constraints: const BoxConstraints(minHeight: 66),
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration:
                BoxDecoration(border: Border(bottom: BorderSide(color: pal.line))),
            child: Row(children: [
              Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                      color: pal.raised, borderRadius: BorderRadius.circular(14)),
                  child: Center(
                      child: PlaneIcon(offline.shapeFor(a.type, a.category),
                          size: 32, turn: a.track ?? 0, color: colorOf(a)))),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                    Text(
                        a.callsign.isEmpty
                            ? (a.reg.isEmpty ? a.hex.toUpperCase() : a.reg)
                            : offline.flightLabel(a.callsign),
                        style: txt(16, w: 700)),
                    Text([if (line != null) line.name, offline.typeName(a.type)].join(', '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: txt(14, c: pal.muted)),
                    if (note != null) Text(note!, style: txt(14, w: 600)),
                  ])),
              if (hasBadge(a.callsign)) ...[
                AirlineFin(a.callsign, size: 28),
                const SizedBox(width: 10),
              ],
              if (right != null)
                Text(right!, style: txt(14, w: 700, c: pal.accent)),
            ])));
  }
}

/// Pages that belong to this one, as small buttons at its top.
class AlsoHere extends StatelessWidget {
  final List<(String, VoidCallback)> l;
  const AlsoHere(this.l, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Wrap(spacing: 8, runSpacing: 8, children: [for (final (name, on) in l) Chip2(tr(name), false, on)]));
}

class Heading extends StatelessWidget {
  final String s;
  const Heading(this.s, {super.key});
  @override
  Widget build(BuildContext context) => Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 8),
      child: Semantics(header: true, child: Text(tr(s), style: txt(17, w: 700))));
}

/// Page with a back button and a width that stays readable on a computer.
/// The first page of the app has nothing to go back to.
bool _first(BuildContext c) => ModalRoute.of(c)?.isFirst ?? true;

class Page2 extends StatelessWidget {
  final String title;
  final List<Widget> children;
  final Widget? action;
  final bool back;
  const Page2(this.title, this.children, {super.key, this.action, this.back = true});

  @override
  Widget build(BuildContext context) => Scaffold(
      backgroundColor: pal.surface,
      body: SafeArea(
          // The list is as wide as the window, so that the wheel of the mouse
          // works everywhere; only what it holds stays in the middle.
          child: LayoutBuilder(
              builder: (_, b) => ListView(
                      padding: EdgeInsets.fromLTRB(pageSide(b.maxWidth), 16, pageSide(b.maxWidth), 28),
                      children: [
                        Row(children: [
                          if (back && !_first(context)) ...[
                            SquareButton(Icons.arrow_back_rounded, tr('Back'),
                                () => Navigator.of(context).pop()),
                            const SizedBox(width: 14)
                          ],
                          Expanded(
                              child: Semantics(
                                  header: true,
                                  child: Text(tr(title),
                                      style: txt(back && !_first(context) ? 26 : 32, w: 700, h: 1.15)))),
                          if (action != null) action!,
                        ]),
                        const SizedBox(height: 8),
                        ...children
                      ]))));
}

/// The empty space beside a page that is 680 wide at most.
double pageSide(double width) => width > 680 ? (width - 640) / 2 : 20;

/// Asks before anything opens outside the app.
Future<void> leaveApp(BuildContext context, String link, String site) async {
  final u = Uri.tryParse(link);
  if (u == null || !u.isScheme('https') && !u.isScheme('http')) return;
  final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
              backgroundColor: pal.raised,
              title: Text(tr('Open {0}?', [site]), style: txt(20, w: 700)),
              content: Text(tr('This leaves PilgrimWings and opens your web browser.'), style: txt(16)),
              actions: [
                TextButton(onPressed: () => Navigator.pop(c, false), child: Text(tr('Stay here'), style: txt(16, w: 700))),
                TextButton(onPressed: () => Navigator.pop(c, true), child: Text(tr('Open'), style: txt(16, w: 700, c: pal.accent))),
              ]));
  if (yes == true) await launchUrl(u, mode: LaunchMode.externalApplication);
}

Future<String?> askText(BuildContext context, String title,
    {String hint = '', bool secret = false, String ok = 'Save', String? body}) {
  final c = TextEditingController();
  return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
              backgroundColor: pal.raised,
              title: Text(title, style: txt(20, w: 700)),
              content: Column(mainAxisSize: MainAxisSize.min, children: [
                if (body != null)
                  Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: Text(body, style: txt(15, c: pal.muted))),
                TextField(
                    controller: c,
                    autofocus: true,
                    obscureText: secret,
                    enableSuggestions: !secret,
                    autocorrect: !secret,
                    style: txt(16),
                    decoration: InputDecoration(hintText: hint),
                    onSubmitted: (v) => Navigator.pop(ctx, v)),
              ]),
              actions: [
                TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: Text(tr('Cancel'), style: txt(16, w: 600))),
                TextButton(
                    onPressed: () => Navigator.pop(ctx, c.text),
                    child: Text(tr(ok), style: txt(16, w: 700, c: pal.accent))),
              ]));
}

/// The colours that tell groups of planes apart.
class ClassLegend extends StatelessWidget {
  const ClassLegend({super.key});
  @override
  Widget build(BuildContext context) => Wrap(spacing: 18, runSpacing: 10, children: [
        for (final e in planeClasses.entries)
          Row(mainAxisSize: MainAxisSize.min, children: [
            PlaneIcon(offline.shapes[e.value.$2]!, size: 28, color: classColor(e.key)),
            const SizedBox(width: 6),
            Text(tr(e.value.$1), style: txt(15, w: 600)),
          ])
      ]);
}

/// A suitcase that nobody takes for a waste bin: wide, with a handle on top,
/// two straps and corners.
class SuitcaseIcon extends StatelessWidget {
  final Color color;
  final double size;
  final bool full;
  const SuitcaseIcon(this.color, {super.key, this.size = 24, this.full = false});
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _SuitcasePainter(color, full));
}

class _SuitcasePainter extends CustomPainter {
  final Color c;
  final bool full;
  _SuitcasePainter(this.c, this.full);

  @override
  void paint(Canvas canvas, Size s) {
    final k = s.width / 24;
    canvas.save();
    canvas.scale(k);
    final line = Paint()
      ..color = c
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final box = RRect.fromLTRBR(1.6, 7.4, 22.4, 20.2, const Radius.circular(2.8));
    canvas.drawPath(Path()..moveTo(8.4, 7.2)..lineTo(8.4, 5.4)..quadraticBezierTo(8.4, 3.9, 9.9, 3.9)..lineTo(14.1, 3.9)..quadraticBezierTo(15.6, 3.9, 15.6, 5.4)..lineTo(15.6, 7.2), line);
    if (full) {
      canvas.saveLayer(null, Paint());
      canvas.drawRRect(box.inflate(.95), Paint()..color = c);
      final cut = Paint()
        ..blendMode = BlendMode.clear
        ..strokeWidth = 1.7;
      canvas.drawLine(const Offset(6.6, 6), const Offset(6.6, 22), cut);
      canvas.drawLine(const Offset(17.4, 6), const Offset(17.4, 22), cut);
      canvas.restore();
    } else {
      canvas.drawRRect(box, line);
      canvas.drawLine(const Offset(6.6, 7.6), const Offset(6.6, 20), line);
      canvas.drawLine(const Offset(17.4, 7.6), const Offset(17.4, 20), line);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_SuitcasePainter o) => o.c != c || o.full != full;
}
