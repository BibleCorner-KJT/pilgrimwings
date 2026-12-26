#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
"""Refreshes the airport ground maps in assets/air from the newest open data.

Taxiways, aprons and gates: Overture Maps (from OpenStreetMap). Terminal
buildings, and the toilets, water, food, lounges and prayer rooms in them: two
questions to OpenStreetMap's Overpass service; passport control, exits,
parking and the like: small questions, some airports at a time. An airport whose
new map lost much of its detail keeps the old one, and nothing at all is
written when the new data looks incomplete.
"""
import collections, datetime, gzip, json, math, pathlib, re, sys, time, urllib.parse, urllib.request

import duckdb
from shapely.geometry import LineString, Point, Polygon
from shapely.ops import unary_union

ROOT = pathlib.Path(__file__).resolve().parent.parent
AIR = ROOT / 'assets/air'
UA = {'User-Agent': f"SafeTravels/{re.search(r'version: ([0-9.]+)', (pathlib.Path(__file__).resolve().parent.parent / 'pubspec.yaml').read_text())[1]} (+https://knowingjesus.today)"}
airports = {a[0]: a for a in json.load(open(ROOT / 'assets/airports.json')) if a[8] >= 2}
grid = collections.defaultdict(list)
for a in airports.values():
    grid[int(a[5] // .5), int(a[6] // .5)].append(a)


def near(la, lo):
    best, m = None, .055
    for i in (-1, 0, 1):
        for j in (-1, 0, 1):
            for a in grid.get((int(la // .5) + i, int(lo // .5) + j), ()):
                d = math.hypot(a[5] - la, (a[6] - lo) * math.cos(math.radians(la)))
                if d < m:
                    m, best = d, a[0]
    return best


def overture(found):
    base = 'https://overturemaps-us-west-2.s3.amazonaws.com/?list-type=2&prefix=release/&delimiter=/'
    page = urllib.request.urlopen(base, timeout=60).read().decode()
    release = sorted(re.findall(r'<Prefix>release/([^/<]+)/</Prefix>', page))[-1]
    print('Overture', release, flush=True)
    c = duckdb.connect()
    c.execute("INSTALL httpfs;LOAD httpfs;INSTALL spatial;LOAD spatial;SET s3_region='us-west-2';SET enable_progress_bar=false")
    rows = c.execute(f"""SELECT class,names.primary,names.common,source_tags,ST_AsGeoJSON(geometry)
        FROM read_parquet('s3://overturemaps-us-west-2/release/{release}/theme=base/type=infrastructure/*',hive_partitioning=1)
        WHERE subtype='airport' AND class IN ('airport_gate','gate','apron','taxiway')""").fetchall()
    for cls, name, common, tags, geo in rows:
        q = json.loads(geo)
        kind, xy = q['type'], q['coordinates']
        rings = ([[xy]] if kind == 'Point' else [xy] if kind == 'LineString' else [xy[0]] if kind == 'Polygon'
                 else [p[0] for p in xy] if kind == 'MultiPolygon' else xy if kind == 'MultiLineString' else [])
        if not rings:
            continue
        a = near(rings[0][0][1], rings[0][0][0])
        if not a:
            continue
        ref = str(dict(tags or {}).get('ref') or '') or name or ''
        if cls in ('airport_gate', 'gate'):
            r = rings[0]
            if ref:
                found[a].append(['g', ref[:6], [[sum(p[1] for p in r) / len(r), sum(p[0] for p in r) / len(r)]]])
            continue
        k = 'x' if cls == 'taxiway' else 'a'
        for i, r in enumerate(rings):
            found[a].append([k, (ref if k == 'x' else name or '') if i == 0 else '', [[p[1], p[0]] for p in r]])
    return release


SERVERS = ['https://overpass.private.coffee/api/interpreter', 'https://overpass-api.de/api/interpreter']


def overpass(q, least, tries=10, wait=30):
    for go in range(tries):
        try:
            r = urllib.request.Request(SERVERS[0 if go < 3 else go % 2], headers=UA,
                                       data=urllib.parse.urlencode({'data': q}).encode())
            e = json.loads(urllib.request.urlopen(r, timeout=300).read())['elements']
            if len(e) > least:
                return e
        except Exception as x:
            print('Overpass:', repr(x)[:120], flush=True)
        time.sleep(wait + wait // 2 * go)
    return None


TERMINAL = '(way["aeroway"="terminal"];relation["aeroway"="terminal"];)'
# What people look for inside an airport, by the tag it has in OpenStreetMap.
KINDS = {'toilets': 'wc', 'drinking_water': 'water', 'place_of_worship': 'pray', 'lounge': 'lounge',
         'restaurant': 'food', 'fast_food': 'food', 'cafe': 'food', 'food_court': 'food', 'bar': 'food', 'pub': 'food',
         'pharmacy': 'help', 'clinic': 'help', 'first_aid': 'help', 'atm': 'cash', 'bureau_de_change': 'cash',
         'taxi': 'taxi', 'bus_station': 'train', 'shower': 'shower'}


def places(found):
    e = overpass(f'[out:json][timeout:280][maxsize:800000000];{TERMINAL}->.t;'
                 f'(nwr(around.t:15)["amenity"~"^({"|".join(KINDS)})$"];nwr(around.t:15)["aeroway"="lounge"];'
                 'nwr(around.t:15)["railway"~"^(station|subway_entrance)$"];);out center tags qt;', 8000)
    n = 0
    for x in e or []:
        t = x.get('tags', {})
        la, lo = (x.get('center') or x).get('lat'), (x.get('center') or x).get('lon')
        if la is None or t.get('access') in ('private', 'no', 'employees') or not (a := near(la, lo)):
            continue
        kind = 'train' if t.get('railway') else KINDS.get(t.get('amenity'), 'lounge')
        name = t.get('name:en') or t.get('name') or t.get('operator') or ''
        if kind in ('wc', 'water', 'cash', 'taxi'):
            name = ''
        level = t.get('level', '')
        found[a].append(['s', kind, [[la, lo]], name[:34], level if re.fullmatch(r'-?\d{1,2}', level) else ''])
        n += 1
    print('places inside', n, flush=True)
    return n > 0


# Where people pass and what is around the terminal. Not everybody draws these
# in the same way, so each is looked for under every tag in use, and by name.
WAYS = {
    'pass': {'barrier': 'border_control', 'amenity': 'immigration|passport_control|border_control',
             'government': 'border_control|immigration', 'airport': '.*(immigration|passport).*',
             'aeroway': '.*(immigration|passport).*', 'name': '(Passport Control|Immigration|Border Control|UK Border).*'},
    'customs': {'government': 'customs', 'amenity': 'customs', 'office': 'customs', 'airport': 'customs', 'aeroway': 'customs', 'name': 'Customs.*'},
    'check': {'amenity': 'security_(control|check|checkpoint)', 'aeroway': '.*security.*', 'airport': '.*security.*', 'barrier': 'security.*',
              'name': '.*(Security (Check|Control|Screening)|TSA).*'},
    'bags': {'amenity': 'baggage_(claim|reclaim)', 'aeroway': '.*baggage_(claim|reclaim).*', 'airport': '.*baggage.*',
             'name': '.*Bag(gage|s)? ([Rr]e)?[Cc]laim.*'},
    'duty': {'shop': 'duty_free', 'duty_free': 'yes', 'name': '.*[Dd]uty.?[Ff]ree.*'},
    'exit': {'entrance': 'yes|main|exit|entrance|entry'},
    'park': {'amenity': 'parking'},
}


def ways(found):
    """The airports that got an answer. Asked airport by airport: that is quick for the service."""
    came, count, seen = set(), collections.Counter(), set()
    halls = {}
    for k, parts in found.items():
        c = 111320 * math.cos(math.radians(airports[k][5]))
        l = [Polygon([(lo * c, la * 111320) for la, lo in p[2]]).buffer(0) for p in parts if p[0] == 't' and len(p[2]) > 3]
        if l:
            halls[k] = (c, unary_union(l))
    # The large ones first; after 40 minutes the rest keeps what it had.
    keys, begun = sorted(halls, key=lambda k: (-airports[k][8], k)), time.time()
    if '--only' in sys.argv:
        keys = [k for k in keys if k in sys.argv[sys.argv.index('--only') + 1].split(',')]
    ask = lambda b: (f'nwr["amenity"~"^(parking|immigration|passport_control|border_control|customs|security_control|security_check|security_checkpoint|baggage_claim|baggage_reclaim)$"]({b});'
                     f'nwr["barrier"~"^(border_control|security.*)$"]({b});nwr["government"~"^(border_control|immigration|customs)$"]({b});'
                     f'nwr["office"="customs"]({b});nwr["airport"]({b});nwr["aeroway"~"security|baggage|immigration|passport|customs"]({b});'
                     f'nwr["shop"="duty_free"]({b});nwr["duty_free"="yes"]({b});node["entrance"~"^(yes|main|exit|entrance|entry)$"]({b});'
                     f'nwr["name"~"Passport Control|Immigration|Border Control|UK Border|Customs|Security Check|Security Control|Security Screening|TSA|Bag.*[Cc]laim|[Dd]uty.?[Ff]ree"]({b});')
    todo = [keys[at:at + 12] for at in range(0, len(keys), 12)]
    while todo and time.time() - begun < 2400:
        part = todo.pop(0)
        q = ''
        for k in part:
            c, hall = halls[k]
            w, so, e, n = hall.buffer(400).bounds
            q += ask(f'{so / 111320:.4f},{w / c:.4f},{n / 111320:.4f},{e / c:.4f}')
        e = overpass(f'[out:json][timeout:60][maxsize:134217728];({q});out center tags qt;', -1, 3, 5)
        if e is None:
            # Too much at once, or a busy hour: again later, in halves.
            if len(part) > 1:
                todo += [part[:len(part) // 2], part[len(part) // 2:]]
            continue
        came |= set(part)
        for x in e:
            t = x.get('tags', {})
            la, lo = (x.get('center') or x).get('lat'), (x.get('center') or x).get('lon')
            if la is None or (x['type'], x['id']) in seen or t.get('access') in ('private', 'no', 'employees', 'permit', 'delivery') or (a := near(la, lo)) not in halls:
                continue
            seen.add((x['type'], x['id']))
            c, hall = halls[a]
            d = hall.distance(Point(lo * c, la * 111320))
            level = t.get('level', '')
            for kind, tags in WAYS.items():
                if d > {'exit': 5, 'park': 400}.get(kind, 20) or not any(re.fullmatch(v, t.get(g, '')) for g, v in tags.items()):
                    continue
                name = t.get('name:en') or t.get('name') or ''
                if kind == 'park':
                    # Kerbs and corners for a few cars are not what a traveller looks for.
                    name = name or t.get('ref', '')
                    if not (name or t.get('parking') in ('multi-storey', 'underground', 'rooftop')) or t.get('parking') in ('street_side', 'lane'):
                        continue
                elif kind == 'exit':
                    name = t.get('ref', '') if len(t.get('ref', '')) < 5 else ''
                elif kind != 'duty':
                    name = ''
                found[a].append(['s', kind, [[la, lo]], name[:34], level if re.fullmatch(r'-?\d{1,2}', level) else ''])
                count[kind] += 1
                break
        print(len(came), len(e), dict(count), flush=True)
        time.sleep(2)
    print('ways', dict(count), 'at', len(came), 'of', len(keys), 'airports', flush=True)
    return came


def rings(parts):
    """Joins the pieces of an outline, in whatever order and direction they come, to closed rings."""
    parts, out = [list(p) for p in parts if len(p) > 1], []
    while parts:
        r = parts.pop()
        while r[0] != r[-1]:
            for i, p in enumerate(parts):
                if r[-1] in (p[0], p[-1]):
                    r += (p if p[0] == r[-1] else p[::-1])[1:]
                    parts.pop(i)
                    break
            else:
                break
        if len(r) > 3 and r[0] == r[-1]:
            # All the same way round, so that overlapping outlines never cancel each other.
            out.append(r if Polygon(r).exterior.is_ccw else r[::-1])
    return out


def terminals(found):
    e = overpass(f'[out:json][timeout:240][maxsize:536870912];{TERMINAL};out body geom qt;', 3000)
    n = 0
    for x in e or []:
        t = x.get('tags', {})
        name = t.get('name:en') or t.get('name') or ('Terminal ' + t['ref'] if t.get('ref') else '')
        parts = ([x.get('geometry', [])] if x['type'] == 'way' else
                 [m['geometry'] for m in x.get('members', []) if m.get('role') in ('outer', 'outline', '') and m.get('geometry')])
        for g in rings([[p['lat'], p['lon']] for p in part if p] for part in parts):
            if a := near(*g[0]):
                found[a].append(['t', name, g])
                n += 1
    print('terminals', n, flush=True)
    return n > 0


def tidy(parts):
    out, seen = [], collections.defaultdict(list)
    for t, name, r, *more in parts:
        if t == 's':
            # The same thing drawn twice, a few steps apart, is one thing.
            if any(q[1] == name and q[3:] == more and math.hypot(q[2][0][0] - r[0][0], q[2][0][1] - r[0][1]) < {'exit': 2.5e-4, 'pass': 2e-4, 'check': 2e-4}.get(name, 8e-5)
                   for q in out if q[0] == 's'):
                continue
            out.append([t, name, [[round(r[0][0], 5), round(r[0][1], 5)]], *more])
            continue
        if t == 'g':
            # Two terminals may both have a gate 4; the same gate drawn twice is close by.
            if any(math.hypot(a - r[0][0], b - r[0][1]) < 7e-4 for a, b in seen[name]):
                continue
            seen[name].append(r[0])
        elif len(r) > 2:
            s = (Polygon(r) if t in 'at' and len(r) > 3 else LineString(r)).simplify(1.2e-5 if t == 't' else 2e-5)
            if s.is_empty:
                continue
            r = list(s.exterior.coords if s.geom_type == 'Polygon' else s.coords)
            if t == 't' and len(r) > 3 and not Polygon(r).exterior.is_ccw:
                r = r[::-1]
        out.append([t, name[:44], [[round(a, 5), round(b, 5)] for a, b in r]])
    # The same order every time, so that only real changes count as changes.
    return sorted(out, key=lambda x: ('axtgs'.index(x[0]), *x[1:]))


def worth(k, c):
    big = airports[k][8] == 3
    return (c['t'] or (big and c['x'] >= 8)) and c['x'] >= 3 and (big or c['x'] + c['g'] >= 25)


old = set(json.load(open(AIR / 'index.json')))
before = {k: json.loads(gzip.open(AIR / f'{k}.gz', 'rt').read()) for k in old}
found = collections.defaultdict(list)
if '--ways' in sys.argv:
    # Only what is around the way through the terminal; all else stays.
    for k in old:
        found[k] = [p for p in before[k] if not (p[0] == 's' and p[1] in WAYS)]
    release = json.load(open(AIR / 'about.json'))['source']
else:
    release = overture(found)
    have = {'t': terminals(found), 's': places(found)}
    # When a question got no answer, what was known about it stays.
    for t, came in have.items():
        for k in () if came else old:
            found[k] += [p for p in before[k] if p[0] == t and (t != 's' or p[1] not in WAYS)]
came = ways(found)
for k in old - came:
    found[k] += [p for p in before[k] if p[0] == 's' and p[1] in WAYS]
new, kept, changed = {}, [], []
for k, parts in found.items():
    c = collections.Counter(p[0] for p in parts)
    if worth(k, c):
        new[k] = tidy(parts)
if len(new) < len(old) * .95:
    sys.exit(f'Only {len(new)} airports instead of {len(old)}: the maps stay as they are.')
gates = inside = 0
for k in sorted(old | set(new)):
    f = AIR / f'{k}.gz'
    was = before.get(k)
    now = new.get(k)
    many = lambda l, t: sum(p[0] == t for p in l)
    if now is None or (was and (any(many(now, t) < .6 * many(was, t) for t in 'xg') or (many(was, 't') and not many(now, 't')))):
        kept.append(k)
        now = was
    elif was is None or sorted(map(json.dumps, was)) != sorted(map(json.dumps, now)):
        changed.append(k)
        f.write_bytes(gzip.compress(json.dumps(now, separators=(',', ':'), ensure_ascii=False).encode(), 9, mtime=0))
    gates += sum(p[0] == 'g' for p in now)
    inside += sum(p[0] == 's' for p in now)
kinds = collections.Counter(p[1] for k in old | set(new) for p in (new.get(k) or before[k]) if p[0] == 's')
print('kinds', dict(kinds))
(AIR / 'index.json').write_text(json.dumps(sorted(old | set(new)), separators=(',', ':')))
(AIR / 'about.json').write_text(json.dumps({'date': datetime.date.today().isoformat(), 'source': release,
                                            'airports': len(old | set(new)), 'gates': gates, 'places': inside}))
print(f'{len(old | set(new))} airports, {gates} gates, {inside} places inside; {len(set(new) - old)} new, {len(changed)} changed, '
      f'{len(kept)} kept as they were {[airports[k][1] for k in kept][:20]}')
