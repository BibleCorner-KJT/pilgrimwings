import 'package:flutter/material.dart';

import '../app.dart';
import '../map_view.dart';
import '../widgets.dart';
import '../world.dart';
import 'devices.dart';
import 'family.dart';
import 'find.dart';
import 'history.dart';
import 'onboard.dart';
import 'passport.dart';
import 'pilgrim.dart';
import 'planes.dart';
import 'privacy.dart';
import 'settings.dart';
import 'ticket.dart';
import 'trips.dart';

/// Everything that is not needed all the time, behind the three lines.
void openMenu(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    backgroundColor: pal.surface,
    showDragHandle: true,
    isScrollControlled: true,
    constraints: const BoxConstraints(maxWidth: 560),
    builder: (c) => SafeArea(
        child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              for (final (icon, name, note, page) in _items)
                ListTile(
                    minTileHeight: 60,
                    leading: Icon(icon, color: pal.accent, size: 26),
                    title: Text(name, style: txt(17, w: 700)),
                    subtitle: Text(note, style: txt(14, c: pal.muted)),
                    onTap: () {
                      Navigator.of(c).pop();
                      go(page());
                    }),
            ]))));

final _items = <(IconData, String, String, Widget Function())>[
  (Icons.confirmation_number_outlined, 'Read my ticket', 'From a PDF, a picture or a barcode', () => const TicketScreen()),
  (Icons.import_contacts_rounded, 'My passport', 'Stamps, travel story and history', () => const PassportScreen()),
  (Icons.church_rounded, 'Pilgrim Mode', 'Holy places and journeys of the Bible', () => const PilgrimScreen()),
  (Icons.menu_book_rounded, 'Prayers', 'Before leaving, on the way and on arrival', () => const PrayerScreen('')),
  (Icons.event_rounded, 'My coming flights', 'Add a flight from your ticket', () => const TripsScreen()),
  (Icons.door_front_door_outlined, 'Find my gate', 'Where it is, how far, and what is close', () => const PickAirport('Which airport?', gates: true)),
  (Icons.airline_seat_recline_normal_rounded, 'On board', 'Where you are, without internet', () => const OnboardScreen()),
  (Icons.history_rounded, 'My flights', 'Your history and travel map', () => const HistoryScreen()),
  (Icons.alt_route_rounded, 'Search by route', 'Which flights go from one city to another', () => const RouteScreen()),
  (Icons.format_list_bulleted_rounded, 'Planes on the map', 'As a list you can sort', () => const PlanesScreen()),
  (Icons.layers_outlined, 'Map look', 'Colours, landmarks, animals, weather, night', () => const LookScreen()),
  (Icons.devices_rounded, 'My devices', 'The same flights on phone and computer', () => const DevicesScreen()),
  (Icons.settings_outlined, 'Settings', 'Units, alerts, backup, lock', () => const SettingsScreen()),
  (Icons.shield_outlined, 'Privacy', 'What the app connects to', () => const PrivacyScreen()),
];

/// How the map looks, and which layers are drawn.
class LookScreen extends StatelessWidget {
  const LookScreen({super.key});

  static const _layers = [
    ('pilgrim', 'church', 'Holy places', 'Pilgrim Mode. Tap one to read about it'),
    ('landmarks', 'eiffel', 'Famous landmarks', 'Eiffel Tower, pyramids, Himalayas. Tap one for its name'),
    ('emblems', 'panda', 'A symbol for each country', 'Panda for China, cedar for Lebanon'),
    ('wildlife', 'elephant', 'Animals', 'Savannah, rainforest, seas and the poles'),
    ('hubs', 'burj', 'Large international airports', 'Shown from far away, with a ring'),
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
                  title: Text(name, style: txt(16, w: 700)),
                  subtitle: Text(
                      k == 'weather' && !store.weather
                          ? 'Weather is switched off on the Privacy page'
                          : note,
                      style: txt(14, c: pal.muted))),
            const Heading('Plane colours'),
            const ClassLegend(),
            SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: store.liveries,
                onChanged: (v) => store.change(() => store.liveries = v),
                title: Text('Airline colours', style: txt(16, w: 700)),
                subtitle: Text('For airline and cargo planes', style: txt(14, c: pal.muted))),
          ]));
}
