// SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
// SPDX-License-Identifier: GPL-2.0-or-later

import 'package:flutter/material.dart';

import '../app.dart';
import '../i18n.dart';
import '../shell.dart';
import '../version.dart';
import '../widgets.dart';
import 'city.dart';
import 'real.dart';

/// The same two sentences in every KJT app and in every README, word for word.
const licenceText = 'The code is free to use. The KJT names and logos are not.';
const othersText = 'Texts, translations, icons, music, pictures and data from others keep their own licences.';

const _own = 'Their own terms: personal, non-commercial use';
const _osm = ('© OpenStreetMap contributors (openstreetmap.org/copyright)', 'ODbL 1.0');

/// What this app really uses from others: the work, then its licence. The
/// README has the same list (test/credits_test.dart compares them).
const others = <(String, List<(String, String)>)>[
  ('Live planes', [
    ('adsb.lol contributors', 'ODbL 1.0'),
    ('adsb.fi', _own),
  ]),
  ('Flight routes', [
    ('Virtual Radar Server standing data', 'CC0 1.0'),
    ('AeroDataBox (aerodatabox.com)', 'Their own terms, only with your own key'),
  ]),
  ('Airports and runways', [
    ('OurAirports', 'Public domain'),
    ('OpenFlights', 'ODbL 1.0'),
    ('Aviation Weather Center, US National Weather Service', 'Public domain'),
  ]),
  ('Airline and aircraft names', [
    ('Mictronics aircraft database, through tar1090-db', 'ODC-By 1.0'),
  ]),
  ('Aircraft photos', [
    ('Planespotters.net and the photographers named under each photo', 'Their own terms: name and link shown, no photo kept'),
  ]),
  ('Maps', [
    _osm,
    ('Overture Maps Foundation', 'ODbL 1.0'),
    ('Natural Earth, partly through world-atlas', 'Public domain'),
    ('OpenFreeMap', 'MIT'),
    ('© OpenMapTiles (openmaptiles.org)', 'CC BY 4.0'),
    ('GeoNames (geonames.org)', 'CC BY 4.0'),
    ('Routes by FOSSGIS (routing.openstreetmap.de)', 'ODbL 1.0'),
    ('Address search by Nominatim', 'ODbL 1.0'),
  ]),
  ('Orthodox churches', [_osm]),
  ('Trains and metro', [
    _osm,
    ('Germany: gtfs.de, DELFI e.V.', 'CC BY 4.0'),
    ('Netherlands: OVapi', 'CC0 1.0'),
    ('Switzerland: opentransportdata.swiss', 'Open use, source named'),
    ('England: Bus Open Data Service', 'Open Government Licence 3.0'),
    ('France: SNCF', 'ODbL 1.0'),
    ('Paris: Île-de-France Mobilités (prim.iledefrance-mobilites.fr/en/licences)', 'Licence Mobilités'),
    ('Lyon: TCL, SYTRAL Mobilités (data.grandlyon.com)', 'Licence Mobilités'),
    ('Marseille: RTM', 'Licence Ouverte 2.0'),
    ('Lille: Ilévia', 'Licence Ouverte 2.0'),
    ('Toulouse: Tisséo', 'ODbL 1.0'),
    ('Rome: Roma Servizi per la Mobilità', 'CC BY 3.0'),
    ('Milan: Comune di Milano', 'CC BY 4.0'),
    ('Turin: GTT S.p.A. – Gruppo Torinese Trasporti (gtt.to.it)', 'CC BY 4.0'),
    ('Naples: ANM', 'IODL 2.0'),
    ('Catania: AMTS', 'Open timetable, no licence stated'),
    ('Spain: Renfe Operadora', 'CC BY 4.0'),
    ('Madrid: EMT Madrid. Powered by CRTM (crtm.es)', 'Open use, source named'),
    ('Valencia: EMT València', 'CC BY 4.0'),
    ('Málaga: EMT Málaga', 'CC BY 4.0'),
    ('Bilbao: Bizkaibus. Powered by MITRAMS (transportes.gob.es)', 'Open use, source named'),
    ('Barcelona: AMB', 'CC BY 4.0'),
    ('Montreal: Société de transport de Montréal', 'CC BY 4.0'),
    ('Hong Kong: Transport Department, data.gov.hk', 'Open use, source named'),
    ('Tokyo: Toei Bus, ODPT', 'CC BY 4.0'),
  ]),
  ('Scripture', [
    ('English: King James Version', 'Public domain'),
    ('Español: Reina-Valera 1909', 'Public domain'),
    ('Français : Version synodale 1921, Crampon 1923', 'Public domain'),
    ('Italiano: Riveduta 1924', 'Public domain'),
    ('Deutsch: Lutherbibel 1912', 'Public domain'),
    ('العربية: فان دايك', 'Public domain'),
    ('Ελληνικά: Νεόφυτος Βάμβας 1850', 'Public domain'),
  ]),
  ('Pictures and symbols', [
    ('City photographs, Wikimedia Commons', 'Each under its own free licence, see below'),
    ('Aircraft outlines: tar1090, Matthias Wirth and contributors', 'GPL-2.0-or-later'),
    ('Animals, plants and weather: Noto Emoji, Google', 'OFL 1.1'),
    ('Flags: flag-icons, Panayiotis Lipiridis', 'MIT'),
    ('Buttons: Material Icons, Google', 'Apache 2.0'),
  ]),
  ('Typefaces', [
    ('B612', 'OFL 1.1'),
    ('Hanken Grotesk', 'OFL 1.1'),
    ('Noto Sans, Noto Sans Arabic', 'OFL 1.1'),
  ]),
  ('Translations', [
    ('Names of countries: Unicode CLDR', 'Unicode License v3'),
  ]),
  ('Programs inside the app', [
    ('Flutter and Dart, Google', 'BSD 3-Clause'),
    ('ffi, file_selector, path_provider, url_launcher', 'BSD 3-Clause'),
    ('cryptography', 'Apache 2.0'),
    ('timezone', 'BSD 2-Clause'),
    ('pdfrx', 'MIT'),
    ('PDFium, Google', 'BSD 3-Clause'),
    ('zxing_lib', 'Apache 2.0'),
    ('Tesseract, Tesseract4Android', 'Apache 2.0'),
    ('Leptonica', 'BSD 2-Clause'),
    ('Windows: Microsoft Visual C++ Runtime', 'Microsoft'),
  ]),
];

class CreditsScreen extends StatelessWidget {
  const CreditsScreen({super.key});
  @override
  Widget build(BuildContext context) => Page2('Data and licences', [
        const SizedBox(height: 8),
        Row(children: [
          ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: Image.asset('assets/icon.png', width: 72)),
          Padding(padding: const EdgeInsets.only(left: 3, bottom: 58), child: Text('™', style: txt(12, c: pal.muted, h: 1))),
          const SizedBox(width: 10),
          Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('KJT PilgrimWings™\u200E $appVersion', style: txt(20, w: 700)),
            Text(tr('Made by the KJT team'), style: txt(16, c: pal.muted)),
            Text('© 2026 KJT · GPL-2.0-or-later', textDirection: TextDirection.ltr, style: txt(15, c: pal.muted)),
          ])),
        ]),
        const SizedBox(height: 18),
        Text(tr(licenceText), style: txt(17, w: 700)),
        const SizedBox(height: 8),
        Text(tr(othersText), style: txt(16)),
        for (final (title, works) in others) ...[
          Heading(title),
          for (final (work, licence) in works)
            Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(tr(work), style: txt(15)),
                  Text(tr(licence), style: txt(14, w: 600, c: pal.muted)),
                ])),
        ],
        const SizedBox(height: 12),
        Text(tr('Data and pictures were shortened, cut to size or recoloured for this app.'), style: txt(15, c: pal.muted)),
        const SizedBox(height: 20),
        BigButton('City photographs', () => go(const CityCredits()), quiet: true, icon: Icons.photo_library_outlined),
        const SizedBox(height: 10),
        BigButton('Full licence texts',
            () => showLicensePage(context: context, applicationName: 'KJT PilgrimWings', applicationVersion: appVersion),
            quiet: true),
        const RealApp(),
        const SizedBox(height: 16),
        Text(tr('Not for navigation: positions can be late, missing or wrong.'), style: txt(15, c: pal.muted)),
      ]);
}
