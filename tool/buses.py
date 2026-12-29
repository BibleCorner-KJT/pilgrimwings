#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
"""All city buses and suburban trains of Montreal for assets/metro/more.

From the open timetables (GTFS) of the Societe de transport de Montreal and of
exo, both CC BY 4.0. The timetable itself is not kept: only the lines, their
stops, how fast they are, how often they come and from when to when."""
import collections, csv, datetime, importlib.util, io, json, math, pathlib, re, statistics, sys, urllib.request, zipfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / 'assets/metro/more'
FEEDS = [('b', 'https://www.stm.info/sites/default/files/gtfs/gtfs_stm.zip', 'https://www.stm.info/sites/default/files/gtfs/gtfs_stm.zip'),
         ('t', 'https://exo.quebec/xdata/trains/google_transit.zip', '')]

# The metro itself comes from OpenStreetMap; only its hours are taken here.
HOURS = {}


# The lines of exo by the numbers on their signs, with quiet colours.
EXO = {'Ligne 11': ('11', 'Vaudreuil / Hudson', 'E0566A'), 'Ligne 12': ('12', 'Saint-Jérôme', 'E0AE3A'), 'Exo3': ('13', 'Mont-Saint-Hilaire', '6A3FA0'),
       'Ligne 14': ('14', 'Candiac', '4FA6A2'), 'exo5': ('15', 'Mascouche', '4B5FB8')}


def exo():
    """The suburban trains from OpenStreetMap, when exo's own file cannot be had."""
    spec = importlib.util.spec_from_file_location('metro', ROOT / 'tool/metro.py')
    metro = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(metro)
    e = metro.ask('''[out:json][timeout:200][bbox:45.1,-74.4,46.0,-73.0];
relation["route"="train"]["name"~"exo|Exo|EXO|Ligne 1[1-5]|Saint-Jérôme|Candiac|Vaudreuil|Hilaire|Mascouche"]->.r;.r out body;node(r.r);out body;''') or []
    nodes = {x['id']: x for x in e if x['type'] == 'node'}
    lines, stops = {}, {}
    for r in e:
        if r['type'] != 'relation':
            continue
        t = r['tags']
        l = [m['ref'] for m in r['members'] if m['type'] == 'node' and m.get('role', '').startswith('stop') and m['ref'] in nodes and nodes[m['ref']].get('tags', {}).get('name')]
        print('  exo', t.get('ref'), t.get('name'), t.get('operator'), t.get('network'), t.get('colour'), [nodes[i]['tags']['name'] for i in l], flush=True)
        if len(l) < 4 or not re.search('exo', ' '.join(t.values()), re.I):
            continue
        for i in l:
            stops[str(i)] = (nodes[i]['tags']['name'], nodes[i]['lat'], nodes[i]['lon'])
        if t.get('ref') not in EXO:
            continue
        no, name, colour = EXO[t['ref']]
        x = lines.setdefault(no, dict(r='exo ' + no, n=name, c=colour, m='t', p=[], o=[[], [], []], v=[45], w=[30]))
        x['p'].append([str(i) for i in l])
    # Both directions have the same stations; the best list of the two counts.
    # Lucien-L'Allier, the end of three lines, has no name there.
    stops['ll'] = ("Lucien-L'Allier", 45.4949, -73.5711)
    for no, x in lines.items():
        first = {'15': 'Mascouche', '13': 'Mont-Saint-Hilaire'}.get(no)
        p = max((p for p in x['p'] if (stops[p[0]][0] == first if first else stops[p[-1]][0] == 'Vendôme')), key=len)
        p = p if first else p + ['ll']
        x['p'] = [p, p[::-1]]
    return lines, stops


def km(a, b):
    return math.hypot((a[0] - b[0]) * 111.2, (a[1] - b[1]) * 111.2 * math.cos(math.radians(a[0])))


def minutes(s):
    h, m, *_ = s.split(':')
    return int(h) * 60 + int(m)


def feed(mode, url):
    r = urllib.request.Request(url, headers={'User-Agent': 'Mozilla/5.0 PilgrimWings (+https://knowingjesus.today)'})
    a = urllib.request.urlopen(r, timeout=300)
    b = a.read()
    if b[:2] != b'PK':
        raise SystemError(f'{a.geturl()} {a.headers.get("content-type")} {len(b)} {b[:700]!r}')
    z = zipfile.ZipFile(io.BytesIO(b))
    print(url, len(z.namelist()), 'files', flush=True)

    def table(n):
        if n + '.txt' not in z.namelist():
            return
        yield from csv.DictReader(io.TextIOWrapper(z.open(n + '.txt'), 'utf-8-sig'))
    # Which service runs on an ordinary Wednesday, Saturday and Sunday.
    days = collections.defaultdict(set)
    for c in table('calendar') or []:
        a, b = (datetime.datetime.strptime(c[k], '%Y%m%d').date() for k in ('start_date', 'end_date'))
        d = a
        while d <= b:
            if c[('monday', 'tuesday', 'wednesday', 'thursday', 'friday', 'saturday', 'sunday')[d.weekday()]] == '1':
                days[d].add(c['service_id'])
            d += datetime.timedelta(1)
    for c in table('calendar_dates') or []:
        d = datetime.datetime.strptime(c['date'], '%Y%m%d').date()
        (days[d].add if c['exception_type'] == '1' else days[d].discard)(c['service_id'])
    routes = {r['route_id']: r for r in table('routes')}
    trips = {t['trip_id']: t for t in table('trips') if t['route_id'] in routes}
    per = collections.Counter(t['service_id'] for t in trips.values())
    services = []
    today = datetime.date.today()
    for w in (2, 5, 6):
        # The day with the most ordinary number of runs, not a holiday.
        l = sorted((sum(per[s] for s in days[d]), d) for d in days if d.weekday() == w and d >= today - datetime.timedelta(7)) or sorted((sum(per[s] for s in days[d]), d) for d in days if d.weekday() == w)
        services.append(days[l[len(l) // 2][1]] if l else set())
        print('  ', l[len(l) // 2] if l else None, flush=True)
    stops = {s['stop_id']: (s['stop_name'], float(s['stop_lat']), float(s['stop_lon'])) for s in table('stops')}
    times = collections.defaultdict(list)
    for s in table('stop_times'):
        if s['trip_id'] in trips:
            times[s['trip_id']].append((int(s['stop_sequence']), s['stop_id'], minutes(s['departure_time'] or s['arrival_time'] or '0:0')))
    runs = collections.defaultdict(lambda: ([], [], []))
    for i, t in trips.items():
        l = [x[1:] for x in sorted(times[i])]
        if len(l) < 2:
            continue
        for k, on in enumerate(services):
            if t['service_id'] in on:
                runs[t['route_id'], t.get('direction_id', '0')][k].append(l)
    # The two directions of a line are two paths of it.
    lines = {}
    for (rid, d), three in runs.items():
        r = routes[rid]
        ref = r['route_short_name'].strip()
        if int(r['route_type']) == 1:
            for k, l in enumerate(three):
                if l:
                    HOURS.setdefault(ref, [[], [], []])[k] += [min(x[0][1] for x in l), max(x[0][1] for x in l)]
            continue
        L = lines.setdefault(ref or r['route_long_name'], dict(r=ref, n=r['route_long_name'].strip(), c=r.get('route_color', '').strip(), m=mode, p=[], o=[[], [], []], v=[], w=[]))
        for k, l in enumerate(three):
            if l:
                L['o'][k] += [min(x[0][1] for x in l), max(x[0][1] for x in l)]
        some = max(three, key=len)
        seqs = collections.Counter(tuple(s for s, _ in x) for x in some)
        have = set()
        for seq, n in seqs.most_common():
            names = {stops[s][0] for s in seq}
            if not have or (len(names - have) >= 2 and n >= .08 * len(some) and len(L['p']) < 8):
                L['p'].append(list(seq))
                have |= names
        for x in some[:60]:
            far = sum(km(stops[a][1:], stops[b][1:]) for (a, _), (b, _) in zip(x, x[1:]))
            if x[-1][1] > x[0][1]:
                L['v'].append(far * 1.12 / (x[-1][1] - x[0][1]) * 60)
        mid = sorted(x[0][1] for x in some if 9 * 60 <= x[0][1] < 15 * 60)
        every = 360 / len(mid) if len(mid) > 2 else (max(x[0][1] for x in some) - min(x[0][1] for x in some)) / max(1, len(some) - 1)
        L['w'].append(every / 2)
    return lines, stops


def main():
    S, L, used = [], [], {}
    near = collections.defaultdict(list)

    def station(name, la, lo, mode):
        name = re.sub(r'^(Station|TERMINUS)\s+', '', name).strip()
        for i in near[name, mode]:
            if km(S[i][1:], (la, lo)) < .16:
                return i
        S.append([name, round(la, 5), round(lo, 5)])
        near[name, mode].append(len(S) - 1)
        return len(S) - 1
    for mode, url, _ in FEEDS:
        try:
            lines, stops = feed(mode, url)
        except Exception as e:
            print('NOT READ', e, flush=True)
            if mode == 'b':
                raise
            lines, stops = exo()
        for r in sorted(lines.values(), key=lambda x: (len(x['r']), x['r'])):
            paths = []
            for p in r['p']:
                q = []
                for s in p:
                    i = station(*stops[s], mode)
                    if not q or q[-1] != i:
                        q.append(i)
                if len(q) > 1 and q not in paths:
                    paths.append(q)
            if not paths:
                continue
            L.append(dict(r=r['r'], n=r['n'], c=r['c'], m=mode, p=paths, v=round(min(80, max(8, statistics.median(r['v'] or [16])))), w=round(min(60, max(2, statistics.median(r['w'])))),
                          o=[[min(x), max(x)] if x else 0 for x in r['o']]))
    # Never put half a city in the place of a whole one.
    if sum(x['m'] == 'b' for x in L) < 150 or sum(x['m'] == 't' for x in L) < 5:
        sys.exit(f'too few lines: {len(L)}')
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / 'montreal.json').write_text(json.dumps(dict(d=str(datetime.date.today()), by='Société de transport de Montréal, CC BY 4.0', whole=1, s=S, l=L, h={k: [[min(x), max(x)] if x else 0 for x in v] for k, v in HOURS.items()}), ensure_ascii=False, separators=(',', ':')) + '\n')
    print(len(S), 'stops', len(L), 'lines', (OUT / 'montreal.json').stat().st_size)
    for x in L:
        print(x['m'], x['r'], x['n'], x['v'], x['w'], x['o'], [len(p) for p in x['p']])


main()
