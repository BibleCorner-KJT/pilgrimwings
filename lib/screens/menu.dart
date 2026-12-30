// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'metro.dart';
import 'take_me.dart';
import '../app.dart';
import '../i18n.dart';
import '../map_view.dart';
import '../pilgrim.dart';
import '../widgets.dart';
import '../world.dart';
import 'devices.dart';
import 'family.dart';
import 'find.dart';
import 'games.dart';
import 'lists.dart';
import 'note.dart';
import 'onboard.dart';
import 'passport.dart';
import 'people.dart';
import 'pilgrim.dart';
import 'emergency.dart';
import 'planes.dart';
import 'receiver.dart';
import 'privacy.dart';
import 'seats.dart';
import 'facts.dart';
import 'settings.dart';
import 'trips.dart';
import 'sky.dart';

/// An Orthodox prayer rope: knots in a ring, a cross and a tassel.
class RopeIcon extends StatelessWidget {
  final double size;
  final Color? color;
  const RopeIcon({super.key, this.size = 28, this.color});
  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _RopePainter(color ?? pal.accent));
}

class _RopePainter extends CustomPainter {
  final Color c;
  _RopePainter(this.c);

  @override
  void paint(Canvas canvas, Size z) {
    final s = z.width, p = Paint()..color = c;
    // The ring hangs a little pointed towards the cross.
    const n = 17;
    for (var i = 0; i < n; i++) {
      final a = math.pi / 2 + 2 * math.pi * (i + .5) / n;
      final y = math.sin(a);
      canvas.drawCircle(Offset(s * (.5 + .27 * math.cos(a) * (1 - .12 * y)), s * (.29 + .245 * y)), s * .047, p);
    }
    canvas.drawCircle(Offset(s * .5, s * .565), s * .058, p);
    // paintCross raises the slanted bar on the viewer's left.
    paintCross(canvas, Offset(s * .5, s * .745), s * .33, c);
    final t = Paint()..color = c..strokeWidth = s * .035..strokeCap = StrokeCap.round;
    for (final d in const [-.06, 0.0, .06]) {
      canvas.drawLine(Offset(s * .5, s * .895), Offset(s * (.5 + d), s * .985), t);
    }
  }

  @override
  bool shouldRepaint(_RopePainter o) => o.c != c;
}

/// Everything that has no place of its own in the bar below, in four groups.
class MoreScreen extends StatefulWidget {
  const MoreScreen({super.key});
  @override
  State<MoreScreen> createState() => _MoreScreenState();
}

class _MoreScreenState extends State<MoreScreen> {
  final c = TextEditingController();

  @override
  void dispose() {
    c.dispose();
    super.dispose();
  }

  // Made anew each time, so that it follows a change of language.
  static List<(String, List<(Object, String, String, void Function())>)> get _groups => [
    (tr('Travel'), [
      (Icons.import_contacts_rounded, tr('My passport'), tr('Stamps and travel story, for you and your family'), () => go(const PassportScreen())),
      (Icons.history_rounded, tr('My history'), tr('Travel map and flights'), () => openTrips(past: true)),
      (Icons.groups_rounded, tr('Travellers'), tr('Family and friends, and when their passports end'), () => go(const PeopleScreen())),
      (Icons.door_front_door_outlined, tr('Find my gate'), tr('Where it is, how far, and what is close'), () => go(const PickAirport('Which airport?', gates: true))),
      (Icons.near_me_rounded, tr('Take me there'), tr('The best way from where you are, by bus, metro, train or on foot'), () => go(const TakeMe())),
      (Icons.directions_subway_rounded, tr('Trains and metro'), tr('Which line, which direction, where to change, in {0} cities', [98]), () => go(const MetrosScreen())),
      (Icons.airline_seat_recline_normal_rounded, tr('Where to sit'), tr('Classes, exits and toilets in each aircraft'), () => go(const SeatScreen())),
      (Icons.public_rounded, tr('On board'), tr('Out of the window: your flight, or that of somebody you love'), () => go(const OnboardScreen())),
      (Icons.extension_rounded, tr('Games'), tr('Saint Paul at sea, Control Tower, Chess, Sudoku, Solitaire and more'), () => go(const GamesScreen())),
    ]),
    (tr('Look around'), [
      (Icons.view_in_ar_rounded, tr('Sky view'), tr('Hold up the phone: which plane is that?'), () => go(const SkyScreen())),
      (Icons.warning_amber_rounded, tr('Emergencies now'), tr('Planes in the whole world that send an emergency signal'), () => go(const EmergencyScreen())),
      (Icons.lightbulb_outline_rounded, tr('Facts about planes'), tr('The first, the fastest, the largest'), () => go(const CoolFacts())),
      (Icons.alt_route_rounded, tr('Search by route'), tr('Every flight from one city to another'), () => go(const RouteScreen())),
      (Icons.connecting_airports_rounded, tr('Airports'), tr('Arrivals, departures, weather and maps'), () => go(const AirportsScreen())),
      (Icons.format_list_bulleted_rounded, tr('Planes on the map'), tr('As a list you can sort'), () => go(const PlanesScreen())),
      (Icons.tune_rounded, tr('Filters'), tr('Show only some planes on the map'), () => go(const FilterScreen())),
      (Icons.settings_input_antenna_rounded, tr('A receiver at home'), tr('Hear the planes over your house and share them with everybody'), () => go(const ReceiverScreen())),
      (Icons.layers_outlined, tr('Map look'), tr('Colours, landmarks, animals, weather, night'), () => go(const LookScreen())),
    ]),
    (tr('Faith'), [
      (const CrossIcon(size: 28), tr('Pilgrim Mode'), tr('All holy places in a list, feasts, walks and journeys of the Bible'), () => go(const PilgrimScreen())),
      (const RopeIcon(size: 32), tr('Prayers'), tr('Before leaving, on the way and on arrival'), () => go(const PrayerScreen(''))),
    ]),
    (tr('The app'), [
      (Icons.settings_outlined, tr('Settings'), tr('Language, units, bar below, alerts, backup, lock'), () => go(const SettingsScreen())),
      (Icons.devices_rounded, tr('My devices'), tr('The same trips and travellers on phone and computer'), () => go(const DevicesScreen())),
      (Icons.shield_outlined, tr('Privacy'), tr('What the app connects to'), () => go(const PrivacyScreen())),
    ]),
  ];

  @override
  Widget build(BuildContext context) {
    final q = c.text.trim().toLowerCase();
    bool fits(String s) => s.toLowerCase().contains(q);
    final l = [
      for (final (title, items) in _groups)
        if ([for (final x in items) if (q.isEmpty || fits(x.$2) || fits(x.$3)) x] case final some when some.isNotEmpty) (title, some)
    ];
    return Page2('More', [
        const UpdateNote(),
        const SizedBox(height: 4),
        SearchField(c, tr('Find something in the app'), (_) => setState(() {}), focus: false),
        if (l.isEmpty)
          Padding(
              padding: const EdgeInsets.only(top: 16),
              child: BigButton(tr('Look for "{0}" among flights and airports', [c.text.trim()]), () => go(FindScreen(start: c.text.trim())),
                  quiet: true, icon: Icons.search_rounded)),
        for (final (title, items) in l) ...[
          Heading(title),
          Material(
              color: pal.raised,
              borderRadius: BorderRadius.circular(20),
              clipBehavior: Clip.antiAlias,
              child: Column(children: [
                for (final (icon, name, note, on) in items)
                  ListTile(
                      minTileHeight: 62,
                      leading: SizedBox(
                          width: 32,
                          child: Center(child: icon is IconData ? Icon(icon, color: pal.accent, size: 27) : icon as Widget)),
                      title: Text(tr(name), style: txt(17, w: 700)),
                      subtitle: Text(tr(note), style: txt(14, c: pal.muted)),
                      onTap: on),
              ])),
        ],
      ]);
  }
}

/// How the map looks, and which layers are drawn.
class LookScreen extends StatelessWidget {
  const LookScreen({super.key});

  static const _layers = [
    ('landmarks', 'eiffel', 'Famous landmarks', 'Eiffel Tower, pyramids, Himalayas. Tap one for its name'),
    ('rivers', 'lake', 'Rivers', 'Nile, Jordan, Tigris, Euphrates and the other great ones'),
    ('emblems', 'panda', 'A symbol for each country', 'Panda for China, cedar for Lebanon'),
    ('wildlife', 'elephant', 'Animals', 'Savannah, rainforest, seas and the poles'),
    ('hubs', 'burj', 'Large international airports', 'Shown from far away, with a ring'),
    ('radio', 'radio', 'Radio', 'Beacons with their frequencies. Those of an airport are on its page'),
    ('metro', 'train', 'Trains and metro', 'The lines of the great cities, when you look at them closely'),
    ('night', 'pine', 'Day and night', 'The dark side of the earth, as it is now'),
    ('weather', 'partly', 'Weather at airports', 'Asks the US weather service about the airports you can see'),
  ];

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) => Page2('Map look', [
            const Heading('Theme'),
            const ThemePicker(),
            const Heading('On the map'),
            ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const SizedBox(width: 38, child: Center(child: CrossIcon(size: 30))),
                title: Text(tr('Holy places'), style: txt(16, w: 700)),
                subtitle: Text(tr('Choose in Pilgrim Mode which ones are on the map'), style: txt(14, c: pal.muted)),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  Text(tr(store.layers.contains('pilgrim') || store.layers.contains('catholic') ? 'Shown' : 'Not shown'), style: txt(15, w: 700, c: pal.accent)),
                  Icon(Icons.chevron_right_rounded, color: pal.muted),
                ]),
                onTap: () => go(const PilgrimScreen())),
            for (final (k, icon, name, note) in _layers)
              SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: SymbolIcon(icon, size: 38),
                  value: store.layers.contains(k),
                  onChanged: k == 'weather' && !store.weather
                      ? null
                      : (v) {
                          store.change(() => v ? store.layers.add(k) : store.layers.remove(k));
                          mapRedraw.value++;
                        },
                  title: Text(tr(name), style: txt(16, w: 700)),
                  subtitle: Text(
                      k == 'weather' && !store.weather
                          ? tr('Weather is switched off on the Privacy page')
                          : tr(note),
                      style: txt(14, c: pal.muted))),
            const Heading('Plane colours'),
            const ClassLegend(),
            SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: store.liveries,
                onChanged: (v) => store.change(() => store.liveries = v),
                title: Text(tr('Airline colours'), style: txt(16, w: 700)),
                subtitle: Text(tr('For airline and cargo planes'), style: txt(14, c: pal.muted))),
          ]));
}
