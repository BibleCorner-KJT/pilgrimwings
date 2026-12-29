#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
"""Known places of the cities with trains, for assets/places: museums, sights,
hospitals, universities, stadiums, markets, parks and Orthodox churches. From
OpenStreetMap (ODbL). They are looked for on the device, without internet."""
import importlib.util, json, math, pathlib, re, sys, unicodedata

ROOT = pathlib.Path(__file__).resolve().parent.parent
spec = importlib.util.spec_from_file_location('metro', ROOT / 'tool/metro.py')
metro = importlib.util.module_from_spec(spec)
spec.loader.exec_module(metro)
OUT = ROOT / 'assets/places'


def orthodox(t):
    # Synagogues carry the same word.
    return 'orthodox' in t.get('denomination', '') and t.get('religion') == 'christian'


def kind(t):
    if orthodox(t):
        return 'c'
    if t.get('amenity') == 'hospital':
        return 'h'
    if t.get('amenity') in ('university', 'college'):
        return 'u'
    if t.get('leisure') == 'stadium':
        return 't'
    if t.get('shop') == 'mall' or t.get('amenity') == 'marketplace':
        return 'l'
    if t.get('leisure') in ('park', 'garden'):
        return 'p'
    return 'm' if t.get('tourism') in ('museum', 'gallery') else 's'


def city(c):
    name, _, la, lo, half, *_ = c
    la, lo, half = float(la), float(lo), min(26, float(half))
    d, e = half / 111.2, half / 111.2 / math.cos(math.radians(la))
    box = f'{la - d:.3f},{lo - e:.3f},{la + d:.3f},{lo + e:.3f}'
    q = f'''[out:json][timeout:200][bbox:{box}];(
nwr["wikidata"]["name"]["tourism"~"^(museum|attraction|gallery|zoo|theme_park|aquarium)$"];
nwr["wikidata"]["name"]["amenity"~"^(university|hospital|theatre|townhall|marketplace)$"];
nwr["wikidata"]["name"]["leisure"~"^(stadium|park)$"];
nwr["wikidata"]["name"]["historic"~"^(castle|monument|monastery)$"];
nwr["wikidata"]["name"]["shop"="mall"];
nwr["wikidata"]["wikipedia"]["name"]["building"~"^(cathedral|basilica|church|chapel)$"];
nwr["wikidata"]["wikipedia"]["name"]["amenity"="place_of_worship"]["tourism"];
nwr["name"]["amenity"="place_of_worship"]["religion"="christian"]["denomination"~"orthodox"];
);out center tags;'''
    seen, church, rest = set(), [], []
    for x in metro.ask(q) or []:
        t = x['tags']
        p = x.get('center') or x
        # A long walking route has its middle anywhere.
        if 'lat' not in p or len(t['name']) > 70 or abs(p['lat'] - la) > d * 1.1 or abs(p['lon'] - lo) > e * 1.1:
            continue
        n, en = t['name'], t.get('name:en', '')
        key = (n.lower(), round(p['lat'], 2), round(p['lon'], 2))
        if key in seen:
            continue
        seen.add(key)
        row = [n, '' if en == n else en, round(p['lat'], 5), round(p['lon'], 5), kind(t)]
        fame = sum(k.startswith('name:') for k in t) + 6 * ('wikipedia' in t)
        (church if orthodox(t) else rest).append((-fame, row))
    church.sort(key=lambda x: x[0])
    rest.sort(key=lambda x: x[0])
    return [r for _, r in church[:70] + rest[:280]]


if __name__ == '__main__':
    OUT.mkdir(parents=True, exist_ok=True)
    only = sys.argv[1].split(',') if len(sys.argv) > 1 and sys.argv[1] else None
    for c in metro.CITIES:
        if only and c[0] not in only:
            continue
        l = city(c)
        slug = re.sub('[^a-z]+', '-', unicodedata.normalize('NFD', c[0]).lower()).strip('-')
        if len(l) < 5:
            print('MISSING', c[0], len(l), flush=True)
            continue
        (OUT / f'{slug}.json').write_text(json.dumps(l, ensure_ascii=False, separators=(',', ':')) + '\n')
        print(c[0], len(l), l[0][0], '|', l[-1][0], flush=True)
