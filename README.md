# Safe Travels

A live flight map for Android and Linux. Native, open source, no account, no ads, no tracking.

- Live planes from volunteer receivers (adsb.lol, with adsb.fi as the fallback), no key needed
- Likely routes for over 600,000 flights built in, so route lookups send nothing
- 129 aircraft outlines matched to the real aircraft type
- Airports with real runway layouts, weather, and live arriving and leaving flights
- Planes in their airline's colours, and photos of the actual aircraft on request
- Follow and tag flights, aircraft and airports; filters by route, airline, aircraft and altitude
- Your data is encrypted on the device (AES-256-GCM; optional password through Argon2id), with encrypted backups
- The world map, airports and airlines are built in, so no map company sees where you look

Built with Flutter. `tool/prepare.sh` creates the platform folders, then `flutter run`.
GitHub Actions builds the APK and the Flatpaks (PC and ARM) and puts them in the `bundle` branch.

Licence: GPL-2.0-or-later. Aircraft outlines are partly from tar1090. Data credits are in the app under Settings.
Not for navigation.
