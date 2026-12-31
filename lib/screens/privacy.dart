// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'dart:io';

import 'package:flutter/material.dart';

import '../i18n.dart';
import '../app.dart';
import '../net.dart';
import '../widgets.dart';

/// Every outside service, what it can see, and a switch for each that the
/// app can do without.
class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  Widget _service(String name, String why, String sees, [bool? on, ValueChanged<bool>? set, bool? shown]) =>
      Container(
          margin: const EdgeInsets.only(top: 12),
          padding: const EdgeInsets.fromLTRB(16, 12, 12, 14),
          decoration: BoxDecoration(
              border: Border.all(color: pal.line), borderRadius: BorderRadius.circular(18)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Text(name, style: txt(17, w: 700))),
              if (on != null)
                Semantics(label: name, child: Switch(value: on, onChanged: set))
              else
                Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(shown != null ? (shown ? tr('On') : tr('Off')) : name == 'knowingjesus.today' ? (store.syncKey.isEmpty ? tr('Off') : tr('On')) : tr('Needed'), style: txt(14, c: pal.muted))),
            ]),
            Text(why, style: txt(15)),
            const SizedBox(height: 4),
            Text(tr('It can see: {0}', [sees]), style: txt(14, c: pal.muted)),
          ]));

  @override
  Widget build(BuildContext context) => ListenableBuilder(
      listenable: store,
      builder: (context, _) => Page2('Privacy', [
            const SizedBox(height: 8),
            Text(
                tr('PilgrimWings has no account, no ads and no tracking. Names, tags, favourites, tickets and coming flights stay on this device, encrypted, and are never sent to anyone, unless you turn on My devices, which locks them first.'),
                style: txt(16)),
            const SizedBox(height: 8),
            Text(
                tr('Live data has to come from somewhere. Like any website, each service below sees your internet address and what is asked for.'),
                style: txt(15, c: pal.muted)),
            SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: store.private,
                onChanged: store.setPrivate,
                title: Text(tr('Private mode'), style: txt(17, w: 700)),
                subtitle: Text(tr('One switch for all of them: the app asks nobody anything, also not in the background. Live planes, weather, photos and updates then stand still.'), style: txt(15, c: pal.muted))),
            if (Net.asked.isNotEmpty) ...[
              Heading(tr('Asked since the app opened')),
              for (final e in Net.asked.entries)
                Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(children: [
                      Expanded(child: Text(e.key, style: txt(15))),
                      Text('${e.value.$1} ×   ${clock(e.value.$2)}', style: figure(15, bold: false)),
                    ])),
              Text(tr('This list is only in the memory of this device and is gone when you close the app.'), style: txt(14, c: pal.muted)),
              const SizedBox(height: 8),
            ],
            _service('adsb.lol', tr('Live planes.'),
                tr('the part of the map you look at, and the flights you search for or follow.')),
            _service('adsb.fi', tr('Live planes, for speed and as a backup.'),
                tr('the same as adsb.lol.'), store.backup,
                (v) => store.network(v)),
            _service('US National Weather Service', tr('Weather at airports and below a plane.'),
                tr('which airports you open, and with the weather layer on, the large airports on your screen.'), store.weather,
                (v) => store.change(() => store.weather = v)),
            _service('Planespotters.net',
                tr('Aircraft photos. When off, a photo is fetched only if you tap the button.'),
                tr('which aircraft you open.'), store.photos,
                (v) => store.change(() => store.photos = v)),
            _service('GitHub', tr('Looks for a new version of the app, and reads how many planes are flying worldwide.'),
                tr('that somebody read these two small files.'), store.updates,
                (v) => store.change(() => store.updates = v)),
            _service('OpenStreetMap', tr('How long the way to the airport takes. Off unless you allow it.'),
                tr('your area, blurred to about 1 km, the airport, and car, bike or foot. No name and no flight.'), store.roads,
                (v) => store.change(() => store.roads = v)),
            _service('${tr('Street map of OpenStreetMap')} (OpenFreeMap)', tr('To choose where you start on the way to the airport. Off unless you open that map.'),
                tr('which part of a town you look at there, in pieces about 2 km wide. Not where your pin stands.'), store.streets,
                (v) => store.change(() => store.streets = v)),
            _service('${tr('Address search of OpenStreetMap')} (Nominatim)', tr('Finds a street address in a city, for Take me there. Off unless you allow it.'),
                tr('the address you type and the city, when you tap the button. Never where you are.'), store.addresses,
                (v) => store.change(() => store.addresses = v)),
            _service('AeroDataBox', tr('Official times, gates and baggage belts. Off unless you save your own key.'),
                tr('the flights you ask about and their day, and the account you made there. No name, seat or booking reference.'), null, null, store.dataKey.isNotEmpty),
            _service('knowingjesus.today', tr('Keeps your devices the same. Off unless you turn it on under My devices.'),
                tr('a locked copy that it cannot open, and when it was changed. No email and no name.')),
            const Heading('What stays yours'),
            Text(
                '${tr('Your location. It is asked for only when you tap Use my location under On board or Sky view, Take me there, or Go with me and Where am I on a train map. Once you have allowed it, Sky view finds it by itself when you open it. It is used only on those pages, is saved only on your own flights, as described below, and is never sent to anyone. Under Sky view, the plane networks are asked about the planes around a place rounded to about 10 km, never your exact place. For the way to the airport, only the area is sent, blurred to about 1 km, and only if you allow it. If you use a time from there, that blurred area is kept on this device, locked, until you tap Forget this place. Without it, everything else works the same.')} ${tr('Near me, under Find an Orthodox church, and the location sign on the map work the same way: only when you tap them, and only on this device.')}',
                style: txt(15)),
            const SizedBox(height: 10),
            Text(tr('The way you flew. While you are on your own flight, the places where your plane was are kept with the trip, so that the map can show your way. When you tap the location sign, this goes on with the screen off, with a notification that lets you stop it; in the settings you can switch it off for good. They stay on this device, locked like everything else, are never synced or shared, and go away when you delete the trip. A backup that you make contains them.'), style: txt(15)),
            const SizedBox(height: 10),
            Text(tr('Your past flights, the travellers you added with their passports, the stamps and the holy places you visited. Only My devices, if you turn it on, brings them to your other devices, locked so that nobody else can open them.'), style: txt(15)),
            const SizedBox(height: 10),
            Text(tr('When you share a trip, only its flights go out, by the app you choose. Seat and booking reference go along only if you turn that on.'), style: txt(15)),
            const SizedBox(height: 10),
            Text(
                tr('Your tickets. They are read on this device. Only the flight, day, times, seat and booking reference are kept; the file is not. A name on it is kept only when you add that person as a traveller. Printed words in a photo are read by the app itself. A photo is taken with your phone\'s own camera app and deleted right after reading.'),
                style: txt(15)),
            const SizedBox(height: 10),
            Text(
                Platform.isIOS
                    ? tr('The iPhone itself keeps the moments to remind you. No server is asked, and none knows of them.')
                    : tr('On Android, the moments to remind you are also kept locked on the phone, so that your alerts come back by themselves after a restart.'),
                style: txt(15)),
            const SizedBox(height: 10),
            Text(
                tr('Routes, airports, airport maps, airlines, flags and the world map are built in, so looking them up tells nobody anything.'),
                style: txt(15)),
          ]));
}
