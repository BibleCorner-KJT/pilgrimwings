# KJT PilgrimWings™

*by Knowing Jesus Today*

Until version 0.11.2 this app was called Safe Travels.

**Follow the planes, plan the journey, find your gate. Nobody follows you.**

KJT PilgrimWings goes with you from your front door to the baggage belt. Watch the planes live, keep every trip in one place, find your gate on the map of the airport, and know what lies below your window. There is no account, no advertising, no subscription and no tracking: the only things it follows are planes.

Trains, metro and buses in 98 cities are inside too, with trains between cities, your place by GPS even in flight mode, holy places and Orthodox churches, and a shelf of games for the wait.

Native and open source, for Android phones, Linux PCs, Linux phones, the Mac and Windows. In seven languages: English, Arabic, French, German, Greek, Italian and Spanish.

![Live planes over Europe and the Mediterranean](flatpak/screens/1-map.png)

| Your next trip | The way to your gate |
|---|---|
| ![Home, with the next trip](flatpak/screens/2-home.png) | ![A gate on the map of the airport](flatpak/screens/3-gate.png) |
| **The sky above you** | **Holy places of the Bible** |
| ![The sky view](flatpak/screens/5-sky.png) | ![The journeys of Saint Paul on the map](flatpak/screens/6-holy.png) |
| **Sail with Saint Paul** | **The way by bus and metro** |
| ![The sailing game](flatpak/screens/4-sail.png) | ![Bus and metro in Montreal](flatpak/screens/7-way.png) |
| **Control Tower** | |
| ![Planes landing at Sydney](flatpak/screens/8-tower.png) | |

**Planes**
- Live planes from volunteer receivers (adsb.lol and adsb.fi), no key needed
- Aircraft outlines matched to the real type, airline colours, and special planes explained
- Sky view: hold up the phone and see which plane that is (with the camera on Android)
- Follow and tag flights, aircraft and airports; filters by route, airline, aircraft and altitude

**On board**
- The app finds your own plane, also when it uses another number on the radio, and says how long it still takes
- GPS on Android: where you are, also in flight mode and with the screen off, and the way you really flew, kept only on your phone, which you can watch again on the map
- What lies below your window, a cockpit for each kind of plane, and Wake me before landing

**Trips**
- Read a ticket from a PDF, a photo, a boarding pass code or an email, on the device itself
- Prepare the Way: every step from packing to arriving, with a verse for each
- When to leave home, with the estimated time to the airport from the place you choose on a street map, with its names in your language
- Official times, gates and baggage belts, if you add a key of your own
- Photographs of the cities you fly between, a digital passport, and trips to share with the family
- Trains beside the flights of the same journey, with the time you have to change

**Trains, metro and buses**
- Trains and metro of 98 cities, offline: which line, which direction, where to change, and the way to the airport
- Take me there: the best way from where you are, on foot, by bus, metro and train, offline; every city bus in Montreal, and the buses of 31 more cities
- From city to city by train in ten places of Europe and Asia, with the way through both cities
- The way as a little film, and a companion that counts the stations with you

**Airports**
- Ground maps of large airports in colours: gates, exits, parking, passport control, toilets and more
- Find my gate: how long it takes from where you are, and the nearest toilet or food
- Runways, weather, arriving and leaving flights, and links to the official boards

**Faith and play**
- Prayers and Scripture for travellers, and Pilgrim Mode with the holy places of the Bible, their feast days and walks for pilgrims; Catholic holy places too, with a switch
- More than 65,000 Orthodox churches, close to you, to a town or to the end of your trip, without internet
- Games for the journey, offline: The Missing Traveller, Sail with Saint Paul, Control Tower, Chess against the app or for two, Nine Men's Morris, Sudoku, Word search and Solitaire

**Private and secure**
- Private mode: one switch, and the app asks nobody anything. One button deletes everything
- Your data is encrypted on the device (AES-256-GCM), with a PIN, password or fingerprint lock and encrypted backups
- Optional sync between your own devices with a key the server never gets
- The world map, airports, airlines and likely routes are built in, so looking around tells no map company where you look

Built with Flutter. `tool/prepare.sh` creates the platform folders, then `flutter run`.
GitHub Actions builds the APK and the Flatpaks (PC and ARM) and puts them in the `bundle` branch.

## The real app, and copies

The real KJT PilgrimWings comes only from [knowingjesus.today](https://knowingjesus.today) and this repository, and every Android file is signed with the same key ([how to check](TRADEMARK.md#the-real-app)). The code is free for everybody under the GPL. The name, the KJT name and the icon are not: a changed version needs its own name and icon. See [TRADEMARK.md](TRADEMARK.md).

Copyright (C) 2026 The KJT team, Knowing Jesus Today. Licence: GPL-2.0-or-later. Aircraft outlines are partly from tar1090; animal and weather symbols from Noto Emoji; flags from flag-icons; airport ground maps, train maps and the church directory © OpenStreetMap contributors (ODbL); buses and trains from open timetables. Data credits are in the app under Settings.
Not for navigation.
