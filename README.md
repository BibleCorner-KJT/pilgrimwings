# KJT PilgrimWings™

*by Knowing Jesus Today*

Until version 0.11.2 this app was called Safe Travels.

**Follow the planes, plan the journey, find your gate. Nobody follows you.**

KJT PilgrimWings goes with you from your front door to the baggage belt. Watch the planes live, keep every trip in one place, find your gate on the map of the airport, and know what lies below your window. There is no account, no advertising, no subscription and no tracking: the only things it follows are planes.

Native and open source, for Android and Linux.

- Live planes from volunteer receivers (adsb.lol and adsb.fi), no key needed
- Likely routes for over 600,000 flights built in, so route lookups send nothing
- 150 aircraft outlines matched to the real aircraft type; cargo, private, small, helicopter and military each in their own colour
- One airline, or all military aircraft, all over the world
- A colourful map with countries, mountains, deserts, landmarks and animals; day and night; every layer can be switched off
- Ground maps of large airports: terminals, taxiways and gates
- Coming flights from your ticket, with reminders, and late or early by your ticket
- Prayers for travellers
- Airports with real runway layouts, weather, and live arriving and leaving flights
- Planes in their airline's colours, and photos of the actual aircraft on request
- Follow and tag flights, aircraft and airports; filters by route, airline, aircraft and altitude
- Your data is encrypted on the device (AES-256-GCM; optional password through Argon2id), with encrypted backups
- Optional sync between your own devices with a key the server never gets
- The world map, airports and airlines are built in, so no map company sees where you look

Built with Flutter. `tool/prepare.sh` creates the platform folders, then `flutter run`.
GitHub Actions builds the APK and the Flatpaks (PC and ARM) and puts them in the `bundle` branch.

## The real app, and copies

The real KJT PilgrimWings comes only from [knowingjesus.today](https://knowingjesus.today) and this repository, and every Android file is signed with the same key ([how to check](TRADEMARK.md#the-real-app)). The code is free for everybody under the GPL. The name, the KJT name and the icon are not: a changed version needs its own name and icon. See [TRADEMARK.md](TRADEMARK.md).

Copyright (C) 2026 The KJT team, Knowing Jesus Today. Licence: GPL-2.0-or-later. Aircraft outlines are partly from tar1090; animal and weather symbols from Noto Emoji; flags from flag-icons; airport ground maps © OpenStreetMap contributors (ODbL). Data credits are in the app under Settings.
Not for navigation.
