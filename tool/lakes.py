#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
"""The names of the great lakes and where to write them.

    lakes.py <ne_10m_lakes.geojson of Natural Earth> <assets/lakes.json>
"""
import json, sys

# name in the data | English | Spanish | French | Italian | German. A word alone
# in the middle ones gets its "Lago" or "Lac"; "=" is the whole name.
T = """Lake Superior||Superior|Supérieur|Superiore|Oberer See
Lake Michigan||Michigan|Michigan|Michigan|Michigansee
Lake Huron||Hurón|Huron|Huron|Huronsee
Lake Erie||Erie|Érié|Erie|Eriesee
Lake Ontario||Ontario|Ontario|Ontario|Ontariosee
Great Bear Lake||=Gran Lago del Oso|=Grand lac de l’Ours|=Grande Lago degli Orsi|Großer Bärensee
Great Slave Lake||=Gran Lago del Esclavo|=Grand lac des Esclaves|=Grande Lago degli Schiavi|Großer Sklavensee
Lake Winnipeg||Winnipeg|Winnipeg|Winnipeg|Winnipegsee
Lake Athabasca||Athabasca|Athabasca|Athabasca|Athabascasee
Reindeer Lake||=Lago Reindeer|=Lac Reindeer|=Lago Reindeer|Rentiersee
Lake of the Woods||=Lago de los Bosques|=Lac des Bois|=Lago dei Boschi|Lake of the Woods
Lake Nipigon||Nipigon|Nipigon|Nipigon|Nipigonsee
Lake Manitoba||Manitoba|Manitoba|Manitoba|Manitobasee
Lake Mistassini||Mistassini|Mistassini|Mistassini|Mistassinisee
Réservoir Manicouagan|Lake Manicouagan|Manicouagan|=Réservoir Manicouagan|Manicouagan|Manicouagan-Stausee
Lac Saint-Jean||Saint-Jean|Saint-Jean|Saint-Jean|Lac Saint-Jean
Lake Champlain||Champlain|Champlain|Champlain|Champlainsee
Great Salt Lake||=Gran Lago Salado|=Grand Lac Salé|=Gran Lago Salato|Großer Salzsee
Lake Tahoe||Tahoe|Tahoe|Tahoe|Tahoesee
Lake Okeechobee||Okeechobee|Okeechobee|Okeechobee|Okeechobeesee
Lago de Nicaragua|Lake Nicaragua|=Lago de Nicaragua|Nicaragua|Nicaragua|Nicaraguasee
Lago Titicaca|Lake Titicaca|Titicaca|Titicaca|Titicaca|Titicacasee
Lago Argentino|Lake Argentino|Argentino|Argentino|Argentino|Lago Argentino
Lago Buenos Aires|Lake General Carrera|General Carrera|General Carrera|General Carrera|Lago General Carrera
Lago Llanquihue|Lake Llanquihue|Llanquihue|Llanquihue|Llanquihue|Llanquihue-See
Lake Ladoga||Ladoga|Ladoga|Ladoga|Ladogasee
Lake Onega||Onega|Onega|Onega|Onegasee
Lake Peipus||Peipus|Peïpous|Peipus|Peipussee
Vänern||Vänern|Vänern|Vänern|Vänern
Vättern||Vättern|Vättern|Vättern|Vättern
Inarijrvi|Lake Inari|Inari|Inari|Inari|Inarisee
Lough Neagh||=Lough Neagh|=Lough Neagh|=Lough Neagh|Lough Neagh
Lake Geneva||=Lago Lemán|=Lac Léman|=Lago Lemano|Genfersee
Bodensee|Lake Constance|=Lago de Constanza|=Lac de Constance|=Lago di Costanza|Bodensee
Lago di Garda|Lake Garda|=Lago de Garda|=Lac de Garde|=Lago di Garda|Gardasee
Lago di Como|Lake Como|=Lago de Como|=Lac de Côme|=Lago di Como|Comer See
Sea of Galilee||=Mar de Galilea|=Lac de Tibériade|=Mare di Galilea|See Genezareth
Dead Sea||=Mar Muerto|=Mer Morte|=Mar Morto|Totes Meer
Lake Van||Van|=Lac de Van|Van|Vansee
Lake Urmia||Urmía|=Lac d’Ourmia|=Lago di Urmia|Urmiasee
Lake Sevan||Seván|Sevan|Sevan|Sewansee
Lake Tuz||Tuz|=Lac salé Tuz|Tuz|Tuzsee
Buhayrat ath Tharthar|Lake Tharthar|Tharthar|Tharthar|Tharthar|Tharthar-See
Lake Baikal||Baikal|Baïkal|Baikal|Baikalsee
Lake Balkhash||Baljash|Balkhach|Balqaš|Balchaschsee
Issyk-Kul||Issyk-Kul|Issyk-Koul|Issyk-Kul|Issyk-Kul
North Aral Sea||=Mar de Aral Norte|=Mer d’Aral Nord|=Mare d’Aral settentrionale|Nördlicher Aralsee
South Aral Sea||=Mar de Aral Sur|=Mer d’Aral Sud|=Mare d’Aral meridionale|Südlicher Aralsee
Lake Khanka||Janka|Khanka|Chanka|Chankasee
Khövsgöl Nuur|Lake Khovsgol|Hövsgöl|Khövsgöl|Hôvsgôl|Chöwsgöl-See
Uvs Nuur|Lake Uvs|Uvs|Uvs|Uvs|Uws-See
Qinghai Hu|Lake Qinghai|Qinghai|Qinghai|Qinghai|Qinghai-See
Poyang Hu|Lake Poyang|Poyang|Poyang|Poyang|Poyang-See
Tai Hu|Lake Tai|Tai|Tai|Tai|Tai Hu
Tonlé Sap||=Tonlé Sap|=Tonlé Sap|=Tonlé Sap|Tonle Sap
Lake Taymyr||Taimyr|Taïmyr|Tajmyr|Taimyrsee
Lake Victoria||Victoria|Victoria|=Lago Vittoria|Victoriasee
Lake Tanganyika||Tanganica|Tanganyika|=Lago Tanganica|Tanganjikasee
Lake Malawi||Malaui|Malawi|Malawi|Malawisee
Lake Albert||Alberto|Albert|Alberto|Albertsee
Lake Edward||Eduardo|Édouard|Edoardo|Eduardsee
Lake Kivu||Kivu|Kivu|Kivu|Kiwusee
Lake Turkana||Turkana|Turkana|Turkana|Turkanasee
Lake Tana||Tana|Tana|Tana|Tanasee
Lake Chad||Chad|Tchad|Ciad|Tschadsee
Lac Moeru|Lake Mweru|Mweru|Moero|Mweru|Mwerusee
Lake Bangweulu||Bangweulu|Bangwelo|Bangweulu|Bangweulusee
Lake Nasser||=Lago Nasser|Nasser|Nasser|Nassersee
Lake Eyre North|Lake Eyre|Eyre|Eyre|Eyre|Eyresee
Lake Taupo||Taupo|Taupo|Taupo|Lake Taupo"""
AR = {'Lake Van': 'بحيرة وان', 'Lake Urmia': 'بحيرة أرومية', 'Sea of Galilee': 'بحر الجليل', 'Dead Sea': 'البحر الميت', 'Lake Superior': 'بحيرة سوبيريور', 'Great Slave Lake': 'بحيرة العبيد العظمى',
      'Lake Eyre North': 'بحيرة آير', 'Réservoir Manicouagan': 'بحيرة مانيكواغان', 'Lake Geneva': 'بحيرة جنيف', 'Lago Buenos Aires': 'بحيرة خنرال كاريرا', 'Lake Huron': 'بحيرة هورون', 'Buhayrat ath Tharthar': 'بحيرة الثرثار', 'Lake Taupo': 'بحيرة تاوبو'}
EL = {'Lake Van': 'Λίμνη Βαν', 'Sea of Galilee': 'Θάλασσα της Γαλιλαίας', 'Dead Sea': 'Νεκρά Θάλασσα', 'Lake Superior': 'Λίμνη Σουπίριορ', 'Lake Ladoga': 'Λίμνη Λάντογκα', 'Lake Baikal': 'Λίμνη Βαϊκάλη',
      'Lake Tanganyika': 'Λίμνη Τανγκανίκα', 'Lake Victoria': 'Λίμνη Βικτώρια', 'Lake Tana': 'Λίμνη Τάνα', 'Lago Titicaca': 'Λίμνη Τιτικάκα', 'Lake Turkana': 'Λίμνη Τουρκάνα', 'Lake Chad': 'Λίμνη Τσαντ',
      'Lake Eyre North': 'Λίμνη Έιρ', 'Lake Sevan': 'Λίμνη Σεβάν', 'Lago di Como': 'Λίμνη Κόμο', 'Lake Peipus': 'Λίμνη Πέιπους', 'Lac Moeru': 'Λίμνη Μουέρου', 'Réservoir Manicouagan': 'Λίμνη Μανικουαγκάν',
      'Lac Saint-Jean': 'Λίμνη Σεν-Ζαν', 'Inarijrvi': 'Λίμνη Ίναρι', 'Vänern': 'Λίμνη Βένερν', 'Vättern': 'Λίμνη Βέτερν', 'Buhayrat ath Tharthar': 'Λίμνη Θαρθάρ', 'Lago Buenos Aires': 'Λίμνη Χενεράλ Καρέρα',
      'Tai Hu': 'Λίμνη Τάι', 'Poyang Hu': 'Λίμνη Πογιάνγκ', 'Uvs Nuur': 'Λίμνη Ουβς', 'Issyk-Kul': 'Λίμνη Ισσύκ-Κουλ', 'Lough Neagh': 'Λοχ Νέι', 'Lago Argentino': 'Λίμνη Αρχεντίνο', 'North Aral Sea': 'Βόρεια Αράλη', 'South Aral Sea': 'Νότια Αράλη',
      'Bodensee': 'Λίμνη Κωνσταντίας', 'Lake of the Woods': 'Λίμνη των Δασών'}
# Seen from farther away than their size says, for what happened there.
SOONER = {'Sea of Galilee': 6.4, 'Dead Sea': 5.6}


def area(r):
    return abs(sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(r, r[1:] + r[:1]))) / 2


def inside(rings, x, y):
    on = False
    for r in rings:
        for a, b in zip(r, r[1:] + r[:1]):
            if (a[1] > y) != (b[1] > y) and x < (b[0] - a[0]) * (y - a[1]) / (b[1] - a[1]) + a[0]:
                on = not on
    return on


def middle(rings):
    """The place in the water that is furthest from every shore."""
    xs, ys = [p[0] for p in rings[0]], [p[1] for p in rings[0]]
    best = (-1, 0, 0)
    pts = [p for r in rings for p in r]
    for i in range(1, 24):
        for j in range(1, 24):
            x, y = min(xs) + (max(xs) - min(xs)) * i / 24, min(ys) + (max(ys) - min(ys)) * j / 24
            if inside(rings, x, y):
                d = min((p[0] - x) ** 2 + (p[1] - y) ** 2 for p in pts)
                best = max(best, (d, x, y))
    return best


def main(src, out):
    found = {}
    for f in json.load(open(src))['features']:
        g, p = f['geometry'], f['properties']
        for poly in g['coordinates'] if g['type'] == 'MultiPolygon' else [g['coordinates']]:
            a = area(poly[0])
            if a > found.get(p['name'], (0,))[0]:
                found[p['name']] = (a, poly, p)
    rows = []
    for l in T.split('\n'):
        k, en, es, fr, it, de = l.split('|')
        if k not in found:
            print('not there:', k)
            continue
        a, poly, p = found[k]
        _, x, y = middle(poly)
        whole = lambda s, w: s[1:] if s.startswith('=') else f'{w} {s}'
        # The larger it is, the sooner its name comes.
        z = SOONER.get(k) or (3.6 if a > 3 else 4.4 if a > 1.2 else 5.2 if a > .45 else 6.2 if a > .1 else 7.2)
        rows.append([round(x, 3), round(y, 3), z, en or k, whole(es, 'Lago'), whole(fr, 'Lac'), whole(it, 'Lago'), de, AR.get(k) or p['name_ar'], EL.get(k) or p['name_el']])
    rows.sort(key=lambda r: r[2])
    json.dump({'langs': ['en', 'es', 'fr', 'it', 'de', 'ar', 'el'], 'lakes': rows}, open(out, 'w'), ensure_ascii=False, separators=(',', ':'))
    print(len(rows), 'lakes')
    return rows


if __name__ == '__main__':
    for r in main(*sys.argv[1:3]):
        print(r)
