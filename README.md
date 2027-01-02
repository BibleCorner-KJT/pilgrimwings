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

The real KJT PilgrimWings comes only from [knowingjesus.today](https://knowingjesus.today) and this repository, and every Android file is signed with the same key ([how to check](TRADEMARK.md#the-real-app)). A changed version needs its own name and icon: see [TRADEMARK.md](TRADEMARK.md).

## Licence

The code is free to use. The KJT names and logos are not.

Texts, translations, icons, music, pictures and data from others keep their own licences.

**Live planes**

- adsb.lol contributors — ODbL 1.0
- adsb.fi — Their own terms: personal, non-commercial use

**Flight routes**

- Virtual Radar Server standing data — CC0 1.0
- AeroDataBox (aerodatabox.com) — Their own terms, only with your own key

**Airports and runways**

- OurAirports — Public domain
- OpenFlights — ODbL 1.0
- Aviation Weather Center, US National Weather Service — Public domain

**Airline and aircraft names**

- Mictronics aircraft database, through tar1090-db — ODC-By 1.0

**Aircraft photos**

- Planespotters.net and the photographers named under each photo — Their own terms: name and link shown, no photo kept

**Maps**

- © OpenStreetMap contributors (openstreetmap.org/copyright) — ODbL 1.0
- Overture Maps Foundation — ODbL 1.0
- Natural Earth, partly through world-atlas — Public domain
- OpenFreeMap — MIT
- © OpenMapTiles (openmaptiles.org) — CC BY 4.0
- GeoNames (geonames.org) — CC BY 4.0
- Routes by FOSSGIS (routing.openstreetmap.de) — ODbL 1.0
- Address search by Nominatim — ODbL 1.0

**Orthodox churches**

- © OpenStreetMap contributors (openstreetmap.org/copyright) — ODbL 1.0

**Trains and metro**

- © OpenStreetMap contributors (openstreetmap.org/copyright) — ODbL 1.0
- Germany: gtfs.de, DELFI e.V. — CC BY 4.0
- Netherlands: OVapi — CC0 1.0
- Switzerland: opentransportdata.swiss — Open use, source named
- England: Bus Open Data Service — Open Government Licence 3.0
- France: SNCF — ODbL 1.0
- Paris: Île-de-France Mobilités (prim.iledefrance-mobilites.fr/en/licences) — Licence Mobilités
- Lyon: TCL, SYTRAL Mobilités (data.grandlyon.com) — Licence Mobilités
- Marseille: RTM — Licence Ouverte 2.0
- Lille: Ilévia — Licence Ouverte 2.0
- Toulouse: Tisséo — ODbL 1.0
- Rome: Roma Servizi per la Mobilità — CC BY 3.0
- Milan: Comune di Milano — CC BY 4.0
- Turin: GTT S.p.A. – Gruppo Torinese Trasporti (gtt.to.it) — CC BY 4.0
- Naples: ANM — IODL 2.0
- Catania: AMTS — Open timetable, no licence stated
- Spain: Renfe Operadora — CC BY 4.0
- Madrid: EMT Madrid. Powered by CRTM (crtm.es) — Open use, source named
- Valencia: EMT València — CC BY 4.0
- Málaga: EMT Málaga — CC BY 4.0
- Bilbao: Bizkaibus. Powered by MITRAMS (transportes.gob.es) — Open use, source named
- Barcelona: AMB — CC BY 4.0
- Montreal: Société de transport de Montréal — CC BY 4.0
- Hong Kong: Transport Department, data.gov.hk — Open use, source named
- Tokyo: Toei Bus, ODPT — CC BY 4.0

**Scripture**

- English: King James Version — Public domain
- Español: Reina-Valera 1909 — Public domain
- Français : Version synodale 1921, Crampon 1923 — Public domain
- Italiano: Riveduta 1924 — Public domain
- Deutsch: Lutherbibel 1912 — Public domain
- العربية: فان دايك — Public domain
- Ελληνικά: Νεόφυτος Βάμβας 1850 — Public domain

**Pictures and symbols**

- City photographs, Wikimedia Commons — Each under its own free licence, see below
- Aircraft outlines: tar1090, Matthias Wirth and contributors — GPL-2.0-or-later
- Animals, plants and weather: Noto Emoji, Google — OFL 1.1
- Flags: flag-icons, Panayiotis Lipiridis — MIT
- Buttons: Material Icons, Google — Apache 2.0

**Typefaces**

- B612 — OFL 1.1
- Hanken Grotesk — OFL 1.1
- Noto Sans, Noto Sans Arabic — OFL 1.1

**Translations**

- Names of countries: Unicode CLDR — Unicode License v3

**Programs inside the app**

- Flutter and Dart, Google — BSD 3-Clause
- ffi, file_selector, path_provider, url_launcher — BSD 3-Clause
- cryptography — Apache 2.0
- timezone — BSD 2-Clause
- pdfrx — MIT
- PDFium, Google — BSD 3-Clause
- zxing_lib — Apache 2.0
- Tesseract, Tesseract4Android — Apache 2.0
- Leptonica — BSD 2-Clause
- Windows: Microsoft Visual C++ Runtime — Microsoft

Data and pictures were shortened, cut to size or recoloured for this app. Every city photograph is listed with its author and licence in [assets/city/cities.json](assets/city/cities.json), and the full licence texts are in the app under Settings, Data and licences.

<details><summary>Español, Français, Italiano, Deutsch, العربية, Ελληνικά</summary>

El código es de uso libre. Los nombres y logotipos de KJT no lo son.

Los textos, traducciones, iconos, música, imágenes y datos de terceros conservan sus propias licencias.

Le code est libre d’utilisation. Les noms et logos KJT ne le sont pas.

Les textes, traductions, icônes, musiques, images et données de tiers conservent leurs propres licences.

Il codice è di libero utilizzo. I nomi e i loghi KJT non lo sono.

Testi, traduzioni, icone, musica, immagini e dati di altri mantengono le proprie licenze.

Der Code darf frei genutzt werden. Die Namen und Logos von KJT nicht.

Texte, Übersetzungen, Symbole, Musik, Bilder und Daten von anderen behalten ihre eigenen Lizenzen.

<div dir="rtl">

الشيفرة البرمجية حرة الاستخدام. أما أسماء KJT وشعاراتها فليست كذلك.

النصوص والترجمات والأيقونات والموسيقى والصور والبيانات التي تعود لآخرين تبقى خاضعة لتراخيصها الخاصة.

</div>

Ο κώδικας είναι ελεύθερος για χρήση. Τα ονόματα και τα λογότυπα KJT δεν είναι.

Κείμενα, μεταφράσεις, εικονίδια, μουσική, εικόνες και δεδομένα τρίτων διατηρούν τις δικές τους άδειες.

</details>

Copyright (C) 2026 The KJT team, Knowing Jesus Today. GPL-2.0-or-later: [LICENSE](LICENSE), [NOTICE](NOTICE). Not for navigation.
