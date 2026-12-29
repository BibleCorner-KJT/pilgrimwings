#!/usr/bin/env python3
# SPDX-FileCopyrightText: 2026 The KJT team, Knowing Jesus Today
# SPDX-License-Identifier: GPL-2.0-or-later
"""Every city bus and the missing local trains, for assets/metro/more, and the
trains between cities, for assets/metro/more/rail-*.json.

From the open timetables (GTFS) that cities and countries give away freely.
The timetable itself is not kept: only the lines, their stops, how fast they
are, how often they come, and from when to when.

    transit.py city germany            the cities of one source
    transit.py rail germany            its long-distance trains
"""
import collections, datetime, importlib.util, json, math, pathlib, re, statistics, subprocess, sys, unicodedata, urllib.request, zipfile

import duckdb

ROOT = pathlib.Path(__file__).resolve().parent.parent
OUT = ROOT / 'assets/metro/more'
UA = {'User-Agent': 'Mozilla/5.0 PilgrimWings (+https://knowingjesus.today)'}
SWISS = 'https://data.opentransportdata.swiss/en/dataset/timetable-2027-gtfs2020/permalink'
RTM = 'http://tsvc2.pilote3.cityway.fr/api/Export/v1/GetExportedDataFile?ExportFormat=Gtfs&OperatorCode=RTM'
# source: cities, addresses, who is thanked
SOURCES = {
    'germany': (['Berlin', 'Hamburg', 'Munich', 'Frankfurt', 'Cologne', 'Nuremberg', 'Stuttgart'], ['https://download.gtfs.de/germany/free/latest.zip'], 'gtfs.de, DELFI e.V., CC BY 4.0'),
    'holland': (['Amsterdam', 'Rotterdam'], ['http://gtfs.ovapi.nl/nl/gtfs-nl.zip'], 'OVapi, open data'),
    'swiss': (['Zurich', 'Geneva'], [SWISS], 'opentransportdata.swiss'),
    'london': (['London'], ['https://data.bus-data.dft.gov.uk/timetable/download/gtfs-file/london/'], 'Bus Open Data Service, Open Government Licence 3.0'),
    'manchester': (['Manchester'], ['https://data.bus-data.dft.gov.uk/timetable/download/gtfs-file/north_west/'], 'Bus Open Data Service, Open Government Licence 3.0'),
    'newcastle': (['Newcastle'], ['https://data.bus-data.dft.gov.uk/timetable/download/gtfs-file/north_east/'], 'Bus Open Data Service, Open Government Licence 3.0'),
    'paris': (['Paris'], ['https://eu.ftp.opendatasoft.com/stif/GTFS/IDFM-gtfs.zip'], 'Île-de-France Mobilités, Licence Mobilités'),
    'lyon': (['Lyon'], ['gouv:tcl|lyonnais'], 'TCL, SYTRAL Mobilités'),
    'marseille': (['Marseille'], ['gouv:aix-marseille|marseille|rtm>>rtm', RTM], 'RTM, Licence Ouverte'),
    'toulouse': (['Toulouse'], ['gouv:tiss.o', 'https://data.toulouse-metropole.fr/api/v2/catalog/datasets/tisseo-gtfs/files/fc1dda89077cf37e4f7521760e0ef4e9'], 'Tisséo, ODbL'),
    'lille': (['Lille'], ['gouv:il.via'], 'Ilévia, Licence Ouverte'),
    'rome': (['Rome'], ['https://romamobilita.it/sites/default/files/rome_static_gtfs.zip'], 'Roma Servizi per la Mobilità, CC BY'),
    'milan': (['Milan'], ['https://dati.comune.milano.it/gtfs.zip'], 'Comune di Milano, CC BY 4.0'),
    'turin': (['Turin'], ['https://www.gtt.to.it/open_data/gtt_gtfs.zip'], 'GTT'),
    'naples': (['Naples'], ['https://www.anm.it/google/google-transit.zip'], 'ANM'),
    'catania': (['Catania'], ['https://proxy.busone.app/amts/gtfs.zip'], 'AMTS Catania'),
    'madrid': (['Madrid'], ['https://www.arcgis.com/sharing/rest/content/items/868df0e58fca47e79b942902dffd7da0/data', 'https://servicios.emtmadrid.es:8443/gtfs/transitemt.zip'], 'CRTM and EMT Madrid'),
    'valencia': (['Valencia'], ['https://opendata.vlci.valencia.es/dataset/ab058cf8-ad3e-4d9c-ac89-0c6367ecf351/resource/c81b69e6-c082-44dc-acc6-66fc417b4e66/download/google_transit.zip'], 'EMT València'),
    'malaga': (['Malaga'], ['https://gtfs.emtmalaga.es/GTFS/google_transit.zip'], 'EMT Málaga'),
    'bilbao': (['Bilbao'], ['https://baliabideak.bizkaia.eus/Bizkaibus/GTFS/Bizkaibus.zip'], 'Bizkaibus'),
    'barcelona': (['Barcelona'], ['https://www.ambmobilitat.cat/OpenData/google_transit.zip'], 'AMB Barcelona'),
    'hongkong': (['Hong Kong'], ['https://static.data.gov.hk/td/pt-headway-en/gtfs.zip'], 'Transport Department, data.gov.hk'),
    'tokyo': (['Tokyo'], ['https://api-public.odpt.org/api/v4/files/Toei/data/ToeiBus-GTFS.zip'], 'Toei Bus, ODPT, CC BY 4.0'),
}
RAIL = {
    'germanyre': ('https://download.gtfs.de/germany/rv_free/latest.zip', r'^(RE|IRE|MEX|FEX)\s?\d*', 'gtfs.de, DELFI e.V., CC BY 4.0'),
    'germany': ('https://download.gtfs.de/germany/fv_free/latest.zip', '', 'gtfs.de, DELFI e.V., CC BY 4.0'),
    'swiss': (SWISS, r'^(IC|ICE|IR|EC|TGV|RJX|RJ|EN|NJ|RE|PE|VAE|ICN)\d*$', 'opentransportdata.swiss'),
    'holland': ('http://gtfs.ovapi.nl/nl/gtfs-nl.zip', '', 'OVapi, open data'),
    'france': ('https://eu.ftp.opendatasoft.com/sncf/plandata/Export_OpenData_SNCF_GTFS_NewTripId.zip', '', 'SNCF, ODbL'),
    'spain': ('https://ssl.renfe.com/gtransit/Fichero_AV_LD/google_transit.zip', '', 'Renfe Operadora, CC BY 4.0'),
}
# Cities where some bus companies do not share their data.
PART = {'Barcelona', 'Bilbao', 'Tokyo'}
BUS = '(3,11,800) or (route_type between 200 and 299) or (route_type between 700 and 799)'
TRAIN = '(2) or (route_type between 100 and 117)'


def km(a, b):
    return math.hypot((a[0] - b[0]) * 111.2, (a[1] - b[1]) * 111.2 * math.cos(math.radians(a[0])))


def gouv(pattern):
    """The address of a French network in the national list of open data."""
    l = json.loads(urllib.request.urlopen(urllib.request.Request('https://transport.data.gouv.fr/api/datasets', headers=UA), timeout=120).read())
    pattern, _, part = pattern.partition('>>')
    for d in l:
        if re.search(pattern, d.get('title', ''), re.I) and d.get('type') == 'public-transit':
            for r in d.get('resources', []):
                if r.get('format') == 'GTFS' and (not part or re.search(part, f"{r.get('title')} {r.get('url')} {r.get('original_url')}", re.I)):
                    print('  gouv', d['title'], r.get('title'), d.get('licence'), r['url'])
                    return r['url']
    raise LookupError(pattern)


def fetch(addresses):
    err = None
    for n, u in enumerate(addresses):
        try:
            if u.startswith('gouv:'):
                u = gouv(u[5:])
            f = pathlib.Path(f'/tmp/feed{n}.zip')
            with urllib.request.urlopen(urllib.request.Request(u, headers=UA), timeout=600) as r, open(f, 'wb') as o:
                while b := r.read(1 << 20):
                    o.write(b)
            z = zipfile.ZipFile(f)
            print('read', u, f.stat().st_size, flush=True)
            to = pathlib.Path('/tmp/gtfs')
            subprocess.run(['rm', '-rf', to])
            to.mkdir()
            for m in z.namelist():
                if m.endswith('.txt') and m.split('/')[-1] != 'shapes.txt':
                    (to / m.split('/')[-1]).write_bytes(b'')
                    with z.open(m) as i, open(to / m.split('/')[-1], 'wb') as o:
                        while b := i.read(1 << 22):
                            o.write(b)
            return
        except Exception as e:
            err = e
            print('  NOT', u, repr(e)[:200], flush=True)
    raise SystemExit(f'nothing could be read: {err!r}')


def tables():
    q = duckdb.connect()
    q.execute("set preserve_insertion_order=false; set temp_directory='/tmp/duck'")
    cols = {'routes': 'route_id agency_id route_short_name route_long_name route_type route_color route_desc', 'agency': 'agency_id agency_name', 'trips': 'route_id service_id trip_id direction_id trip_headsign trip_short_name',
            'stops': 'stop_id stop_name stop_lat stop_lon parent_station', 'stop_times': 'trip_id arrival_time departure_time stop_id stop_sequence',
            'calendar': 'service_id monday tuesday wednesday thursday friday saturday sunday start_date end_date', 'calendar_dates': 'service_id date exception_type',
            'frequencies': 'trip_id start_time end_time headway_secs', 'translations': 'table_name field_name language translation record_id field_value'}
    for t, c in cols.items():
        f = pathlib.Path(f'/tmp/gtfs/{t}.txt')
        if f.exists() and f.stat().st_size > 10:
            have = [x[0] for x in q.execute(f"describe select * from read_csv('{f}', all_varchar=true, header=true, delim=',', quote='\"', ignore_errors=true, null_padding=true)").fetchall()]
            clean = {h.strip().lstrip('\ufeff').strip('"'): h for h in have}
            q.execute(f'create table {t} as select ' + ', '.join(f'trim("{clean[x]}") as {x}' if x in clean else f"'' as {x}" for x in c.split()) + f" from read_csv('{f}', all_varchar=true, header=true, delim=',', quote='\"', ignore_errors=true, null_padding=true)")
        else:
            q.execute(f'create table {t} (' + ', '.join(f'{x} varchar' for x in c.split()) + ')')
        print('  ', t, q.execute(f'select count(*) from {t}').fetchone()[0], flush=True)
    q.execute('alter table routes alter route_type type integer using try_cast(route_type as integer)')
    q.execute('create table st as select stop_id, stop_name, try_cast(stop_lat as double) la, try_cast(stop_lon as double) lo from stops')
    return q


def days(q):
    """The services of an ordinary Wednesday, Saturday and Sunday."""
    on = collections.defaultdict(set)
    for s, *w, a, b in q.execute('select * from calendar').fetchall():
        try:
            d, e = (datetime.datetime.strptime(x, '%Y%m%d').date() for x in (a, b))
        except ValueError:
            continue
        d = max(d, datetime.date.today() - datetime.timedelta(8))
        e = min(e, datetime.date.today() + datetime.timedelta(120))
        while d <= e:
            if w[d.weekday()] == '1':
                on[d].add(s)
            d += datetime.timedelta(1)
    for s, d, k in q.execute('select * from calendar_dates').fetchall():
        d = datetime.datetime.strptime(d, '%Y%m%d').date()
        (on[d].add if k == '1' else on[d].discard)(s)
    per = dict(q.execute('select service_id, count(*) from trips group by 1').fetchall())
    today, out = datetime.date.today(), []
    for w in ((1, 2, 3), (5,), (6,)):
        l = [(sum(per.get(s, 0) for s in on[d]), d) for d in on if d.weekday() in w]
        l = [x for x in l if x[0]]
        # Not between Christmas and the first week of January, when there is a choice.
        plain = [x for x in l if x[1] >= today and not (x[1].month == 12 and x[1].day > 19 or x[1].month == 1 and x[1].day < 8)] or l
        most = max((x[0] for x in plain), default=0)
        soon = sorted(x for x in plain if x[0] >= .6 * most)
        out.append(soon[len(soon) * 2 // 3] if soon else None)
    print('   days', out, flush=True)
    q.execute('create table svc (service_id varchar, k integer)')
    for k, x in enumerate(out):
        if x:
            q.executemany('insert into svc values (?, ?)', [(s, k) for s in on[x[1]]])


MIN = "(split_part(t, ':', 1)::integer * 60 + split_part(t, ':', 2)::integer)"


def patterns(q, routes, box=None):
    """For each line, direction and row of stops: how many runs on each day,
    the first and the last, and how long one takes."""
    inside = f'join (select stop_id from st where la between {box[0]} and {box[2]} and lo between {box[1]} and {box[3]}) i using (stop_id)' if box else ''
    q.execute('drop table if exists tr; drop table if exists pt')
    q.execute(f'create table tr as select trip_id, route_id, direction_id, k from trips join svc using (service_id) join ({routes}) r using (route_id)')
    q.execute(f"""create table pt as with x as (
        select s.trip_id, s.stop_id, s.stop_sequence::integer n, coalesce(nullif(departure_time, ''), nullif(arrival_time, '')) t
        from stop_times s {inside} where s.trip_id in (select trip_id from tr))
        select trip_id, string_agg(stop_id, '\x01' order by n) seq, count(*) c, min(case when t is not null then {MIN} end) a, max(case when t is not null then {MIN} end) b from x group by 1 having count(*) > 1""")
    fr = dict()
    for t, a, b, h in q.execute('select * from frequencies').fetchall():
        try:
            m = lambda s: int(s.split(':')[0]) * 60 + int(s.split(':')[1])
            fr.setdefault(t, []).append((m(a), m(b), max(1, float(h) / 60)))
        except ValueError:
            pass
    out = collections.defaultdict(lambda: collections.defaultdict(lambda: [[], [], []]))
    took = {}
    for t, r, d, k, seq, a, b in q.execute('select tr.trip_id, route_id, direction_id, k, seq, a, b from tr join pt using (trip_id)').fetchall():
        if a is None or b is None:
            continue
        took.setdefault((r, seq), []).append(b - a)
        starts = [a]
        if t in fr:
            starts = [x0 + i * h for x0, x1, h in fr[t] for i in range(max(1, int((x1 - x0) / h)))]
        out[r][d, seq][k] += starts
    return out, took


def tidy(name, city):
    n = re.sub(r'^\s*\[[^\]]*\]\s*', '', name)
    # Hong Kong writes the names of several companies in one.
    n = re.split(r'\||<br', n)[0]
    n = re.sub(r'^Fermata \d+ - |\s+CAP$|\s*\(\d{2,6}\)$', '', re.sub(r'\s+', ' ', n).strip())
    for c in {city, *{'Munich': ['München'], 'Cologne': ['Köln', 'Düsseldorf'], 'Nuremberg': ['Nürnberg'], 'Frankfurt': ['Frankfurt (Main)', 'Frankfurt am Main'], 'Geneva': ['Genève'], 'Zurich': ['Zürich']}.get(city, [])}:
        e = re.escape(c)
        n = re.sub(rf'^{e}(, | - |\s(?=[A-ZÄÖÜ]))|[ ,]+\(?{e}\)?$', '', n)
    n = re.sub(r'\s*\[[^\]]*\]|\s*\((?:Bus|bus)\)', '', n)
    if len(n) > 4 and (n.isupper() or n.islower()):
        n = ' '.join(w.capitalize() if len(w) > 2 or i == 0 else w.lower() for i, w in enumerate(n.split(' ')))
    return n[:56].strip(' ,') or name[:56]


def line_name(n):
    n = re.sub(r'\s+', ' ', n).strip()
    if len(n) > 5 and n.isupper():
        n = n.title().replace("'S", "'s")
    return n[:60]


def colour(c, mode):
    """Quiet colours. No pink: what is close to it becomes violet."""
    c = c.strip().lstrip('#').upper()
    if not re.fullmatch('[0-9A-F]{6}', c) or c in ('FFFFFF', '000000'):
        return '' if mode != 'b' else '1F6FB2'
    r, g, b = (int(c[i:i + 2], 16) for i in (0, 2, 4))
    if r > 170 and b > 90 and g < min(r, b) * .9:
        return '7A4FA3'
    return c


class City:
    def __init__(self, name):
        self.name, self.S, self.L, self.near = name, [], [], collections.defaultdict(list)

    def station(self, name, la, lo, mode, english=''):
        name = tidy(name, self.name)
        for i in self.near[name, mode]:
            if km(self.S[i][1:3], (la, lo)) < .16:
                return i
        self.S.append([name, round(la, 5), round(lo, 5)] + ([english] if english and english != name else []))
        self.near[name, mode].append(len(self.S) - 1)
        return len(self.S) - 1

    def path(self, ids, stops, mode):
        q = []
        for s in ids:
            i = self.station(stops[s][0], stops[s][1], stops[s][2], mode, stops[s][3])
            if not q or q[-1] != i:
                q.append(i)
        return q


def english(q):
    t = {}
    for r, v, tr in q.execute("select record_id, field_value, translation from translations where table_name in ('stops', '') and field_name in ('stop_name', '') and lower(language) = 'en'").fetchall():
        t[r or v] = tr
    return t


def one(q, city, box, thanks, have):
    """All buses of a box, the trains that the map does not have, and the
    hours of the lines it has."""
    c = City(city)
    en = english(q)
    stops = {i: (n, a, o, en.get(i) or en.get(n) or '') for i, n, a, o in q.execute(f'select * from st where la between {box[0]} and {box[2]} and lo between {box[1]} and {box[3]}').fetchall()}
    rows = {r[0]: r[1:] for r in q.execute('select route_id, route_short_name, route_long_name, route_type, route_color, route_desc from routes').fetchall()}
    got, took = patterns(q, 'select route_id from routes', box)
    lines, hours = {}, {}
    for rid, pats in got.items():
        short, long, kind, col, desc = rows[rid]
        kind = kind if kind is not None else 3
        mode = 'b' if kind in (3, 11, 800) or 200 <= kind < 300 or 700 <= kind < 800 else 't' if kind == 2 or 100 <= kind < 118 else ''
        ref = (short or '').strip()
        if mode != 'b' and ref in have:
            h = hours.setdefault(ref, [[], [], []])
            for three in pats.values():
                for k in range(3):
                    h[k] += [min(three[k]), max(three[k])] if three[k] else []
            continue
        if mode == 't' and (city == 'London' or re.match(r'(ICE|IC|EC|ECE|RJX?|NJ|EN|TGV|FLX|WS|EXT)\b|IC\d', ref)):
            continue
        if not mode or not (ref or (long or '').strip()) or re.search('(?i)school|schul|scolaire|école|escolar|nicht einsteigen|rail replacement|SEV', f'{ref} {long} {desc}'):
            continue
        key = (mode, ref or long)
        L = lines.setdefault(key, dict(r=ref or long[:14], n='' if long == ref else line_name(long or ''), c=colour(col or '', mode), m=mode, pats=collections.defaultdict(lambda: [[], [], []]), took=[]))
        for (d, seq), three in pats.items():
            for k in range(3):
                L['pats'][seq][k] += three[k]
            ids = seq.split('\x01')
            far = sum(km(stops[a][1:3], stops[b][1:3]) for a, b in zip(ids, ids[1:]))
            for m in took.get((rid, seq), [])[:6]:
                if m > 1:
                    L['took'].append(far * 1.12 / m * 60)
    # The same number in two towns is two lines: they share no stop.
    apart = []
    for (mode, _), L in lines.items():
        groups = []
        for seq, three in L['pats'].items():
            ids = {stops[i][0] for i in seq.split('\x01')}
            same = [g for g in groups if g[0] & ids]
            g = (set().union(ids, *(x[0] for x in same)), {seq: three, **{a: b for x in same for a, b in x[1].items()}})
            groups = [x for x in groups if x not in same] + [g]
        apart += [(mode, {**L, 'pats': g[1]}) for g in groups]
    out = []
    for mode, L in apart:
        runs = [sum(len(t[k]) for t in L['pats'].values()) for k in range(3)]
        if max(runs) < (8 if mode == 'b' else 10) or not L['took']:
            continue
        # The rows of stops that most runs take, and others that bring new stops.
        best = sorted(L['pats'].items(), key=lambda x: -(sum(map(len, x[1])) * math.sqrt(x[0].count('\x01') + 1)))
        paths, seen, ends = [], set(), set()
        for seq, t in best:
            ids = seq.split('\x01')
            names = {(stops[i][0], i[:0]) for i in ids}
            back = (stops[ids[0]][0], stops[ids[-1]][0])
            new = len(names - seen)
            if not paths or back[::-1] in ends and back not in ends and len(paths) < 6 or new >= 3 and sum(map(len, t)) >= .1 * sum(runs) / 2 and len(paths) < 6:
                p = c.path(ids, stops, mode)
                if len(p) > 1 and p not in paths:
                    paths.append(p)
                    seen |= names
                    ends.add(back)
        if not paths or mode == 't' and max(map(len, paths)) < 3:
            continue
        o = [[min(x), max(x)] if (x := [s for t in L['pats'].values() for s in t[k]]) else 0 for k in range(3)]
        k = max(range(3), key=lambda i: runs[i] if i == 0 else runs[i] * .6)
        mid = [s for t in L['pats'].values() for s in t[k] if 9 * 60 <= s < 17 * 60]
        span = max(60, o[k][1] - o[k][0])
        wait = 480 / (len(mid) / 2) / 2 if len(mid) > 3 else span / max(1, runs[k] / 2) / 2
        out.append(dict(r=L['r'], n=L['n'], c=L['c'], m=mode, p=paths, v=round(min(130, max(7, statistics.median(L['took'])))), w=round(min(60, max(2, wait))), o=[[round(a) for a in x] if x else 0 for x in o]))
    order = lambda x: (x['m'] == 't', not x['r'][:1].isdigit(), int(re.sub(r'\D', '', x['r'])[:6] or 0), x['r'])
    trains = sorted((x for x in out if x['m'] == 't'), key=lambda x: x['w'])[:30]
    out = sorted([x for x in out if x['m'] == 'b'] + trains, key=order)
    used = sorted({i for l in out for p in l['p'] for i in p})
    no = {i: k for k, i in enumerate(used)}
    for l in out:
        l['p'] = [[no[i] for i in p] for p in l['p']]
    return dict(d=str(datetime.date.today()), by=thanks, **({'part': 1} if city in PART else {}), s=[c.S[i] for i in used], l=out, h={k: [[round(min(x)), round(max(x))] if x else 0 for x in v] for k, v in hours.items()})


def slug(n):
    return re.sub('[^a-z]+', '-', unicodedata.normalize('NFD', n).lower()).strip('-')


def cities(source):
    names, addresses, thanks = SOURCES[source]
    spec = importlib.util.spec_from_file_location('metro', ROOT / 'tool/metro.py')
    metro = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(metro)
    fetch(addresses)
    q = tables()
    days(q)
    OUT.mkdir(parents=True, exist_ok=True)
    for n in names:
        c = next(c for c in metro.CITIES if c[0] == n)
        la, lo, half = float(c[2]), float(c[3]), min(24, float(c[4]) * 1.05)
        d, e = half / 111.2, half / 111.2 / math.cos(math.radians(la))
        old = json.load(open(ROOT / f'assets/metro/{slug(n)}.json'))
        j = one(q, n, (la - d, lo - e, la + d, lo + e), thanks, {l['r'] for l in old['l'] if l['m'] != 'b'})
        buses = [l for l in j['l'] if l['m'] == 'b']
        if len(buses) < 12:
            print('TOO FEW', n, len(buses), flush=True)
            continue
        f = OUT / f'{slug(n)}.json'
        f.write_text(json.dumps(j, ensure_ascii=False, separators=(',', ':')) + '\n')
        print(n, len(buses), 'buses', len(j['l']) - len(buses), 'trains', [l['r'] for l in j['l'] if l['m'] == 't'], len(j['s']), 'stops', f.stat().st_size, 'hours of', list(j['h']), flush=True)
        for l in buses[:3] + buses[len(buses) // 2:len(buses) // 2 + 3]:
            print('   ', l['r'], '|', l['n'], '|', l['c'], l['v'], l['w'], l['o'], [[j['s'][i][0] for i in (p[0], p[len(p) // 2], p[-1])] for p in l['p']], flush=True)


def train_name(short, long, who):
    if m := re.search(r'(?i)inoui|ouigo|intercit.s|eurostar|lyria|thalys|frecciarossa', f'{who} {short} {long}'):
        w = m[0].lower()
        return {'inoui': 'TGV INOUI', 'ouigo': 'OUIGO', 'lyria': 'TGV Lyria', 'eurostar': 'Eurostar'}.get(w, w.capitalize())
    n = re.sub(r'^([A-Z]+) \1', r'\1', short)
    if re.fullmatch(r'[\d ]*|INCONNU', n):
        return 'TER' if re.search('(?i)ter|sncf', who) else ''
    return n[:16]


def rail(source):
    address, only, thanks = RAIL[source]
    fetch([address])
    q = tables()
    days(q)
    kinds = f'(route_type in {TRAIN})'
    rows = {r[0]: r[1:] for r in q.execute(f'select route_id, route_short_name, route_long_name, route_color, route_desc, route_type, agency_name from routes left join (select distinct agency_id, agency_name from agency) using (agency_id) where {kinds}').fetchall()}
    print('  names', collections.Counter((re.sub(r'\d+', '#', r[0] or ''), re.sub(r'\d+', '#', (r[1] or ''))[:24], r[4], r[5]) for r in rows.values()).most_common(40))
    want = [i for i, r in rows.items() if not only or re.search(only, r[0] or '') or re.search(only, r[1] or '')]
    q.execute('create table want (route_id varchar)')
    q.executemany('insert into want values (?)', [(i,) for i in want])
    got, took = patterns(q, 'select route_id from want')
    stops = {i: (n, a, o, '') for i, n, a, o in q.execute('select * from st').fetchall()}
    c = City('')
    lines = {}
    for rid, pats in got.items():
        short, long, col, desc, kind, who = rows[rid]
        for (d, seq), three in pats.items():
            ids = seq.split('\x01')
            far = sum(km(stops[a][1:3], stops[b][1:3]) for a, b in zip(ids, ids[1:]))
            p = c.path(ids, stops, 't')
            if len(p) < 2 or far < 25:
                continue
            m = statistics.median(took[rid, seq])
            name = train_name((short or '').strip(), long or '', who or '')
            L = lines.setdefault((name, tuple(p)), dict(name=name, long=long or '', desc=desc or '', c=colour(col or '', 't'), three=[[], [], []], v=[]))
            for k in range(3):
                L['three'][k] += three[k]
            if m > 5:
                L['v'].append(far * 1.1 / m * 60)
    out = []
    for (name, p), L in lines.items():
        n = [len(x) for x in L['three']]
        if not L['v'] or max(n) == 0:
            continue
        out.append(dict(r=name[:14], n=L['long'][:60], k=L['desc'][:20], c=L['c'], p=[list(p)], v=round(min(300, max(25, statistics.median(L['v'])))), t=max(n), o=[[round(min(x)), round(max(x))] if x else 0 for x in L['three']]))
    write_rail(source, thanks, c, out)


def write_rail(source, thanks, c, out):
    # What another, more frequent line of the same kind does as well is left out.
    out.sort(key=lambda l: (-l['t'], -len(l['p'][0])))
    keep, pairs = [], collections.Counter()
    for l in out:
        e = [(a, b, l['v'] // 40) for a, b in zip(l['p'][0], l['p'][0][1:])]
        ends = (l['p'][0][0], l['p'][0][-1], l['v'] // 40)
        if any(pairs[x] < 2 for x in e) or pairs[ends] < 1:
            keep.append(l)
            for x in e:
                pairs[x] += 1
            pairs[ends] += 1
    used = sorted({i for l in keep for i in l['p'][0]})
    no = {i: k for k, i in enumerate(used)}
    for l in keep:
        l['p'] = [[no[i] for i in l['p'][0]]]
    j = dict(d=str(datetime.date.today()), by=thanks, s=[c.S[i] for i in used], l=keep)
    OUT.mkdir(parents=True, exist_ok=True)
    f = OUT / f'rail-{source}.json'
    f.write_text(json.dumps(j, ensure_ascii=False, separators=(',', ':')) + '\n')
    print('RAIL', source, len(out), '->', len(keep), 'ways', len(used), 'stations', f.stat().st_size, flush=True)
    for l in keep[:12] + keep[len(keep) // 2:len(keep) // 2 + 6]:
        print('   ', l['r'], '|', l['n'], '|', l['k'], l['v'], l['t'], [j['s'][i][0] for i in l['p'][0]], flush=True)


OSM = {
    'italy': ('IT', '["service"~"long_distance|national|high_speed|regional"]', 65),
    'britain': ('GB', '["service"~"long_distance|national|high_speed|international|night|regional"]', 60),
    'japan': ('JP', '["name"~"新幹線|特急|のぞみ|ひかり|こだま|はやぶさ|はやて|やまびこ|つばさ|こまち|とき|かがやき|はくたか|つるぎ|あさま|さくら|みずほ|つばめ|かもめ|はるか|サンダーバード|しらさぎ|エクスプレス"]', 35),
    'china': ('CN', '["name"]', 60),
    'hongkong': ('HK', '["name"]', 20),
}


def osm_speed(land, name, service):
    """Usual speeds with stops, by the kind of train."""
    if land == 'JP':
        return 205 if re.search('のぞみ|みずほ|はやぶさ|かがやき', name) else 165 if re.search('新幹線|ひかり|さくら|はやて|とき|はくたか|やまびこ|つばめ|かもめ|つるぎ|あさま|こまち|つばさ', name) else 140 if 'こだま' in name else 75
    if land in ('CN', 'HK'):
        return 215 if re.search(r'^G|高铁|高速', name) else 150 if re.search('^[DC]|城际', name) else 85
    if re.search(r'(?i)frecciarossa|italo|ave\b|tgv', name):
        return 165
    if land == 'IT':
        return 90 if re.search(r'(?i)freccia|intercity|EC\b|IC\b', name) or 'long' in service or 'national' in service else 62
    return 115 if re.search('long_distance|national|high_speed|international', service) else 72


def osm_rail(source):
    """Long-distance trains of countries without an open timetable of them."""
    land, tags, least = OSM[source]
    spec = importlib.util.spec_from_file_location('metro', ROOT / 'tool/metro.py')
    metro = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(metro)
    area = f'area["ISO3166-1"="{land}"]->.a;' if land != 'HK' else 'area["ISO3166-2"="HK"]->.a;area["ISO3166-2"="CN-HK"]->.b;(.a;.b;)->.a;'
    e = metro.ask(f'[out:json][timeout:280];{area}relation(area.a)["route"="train"]{tags}->.r;.r out body;node(r.r);out body;') or []
    nodes = {x['id']: x for x in e if x['type'] == 'node'}
    c = City('')
    lines = {}
    for x in e:
        if x['type'] != 'relation':
            continue
        t, stops = x['tags'], []
        name, service = t.get('name', ''), t.get('service', '')
        if re.search('京急|京成|阪急|阪神|西日本鉄道|北総|直通特急|通勤|tourism|new rail|市郊|市域', name + service):
            continue
        for m in x['members']:
            n = nodes.get(m['ref']) if m['type'] == 'node' else None
            nt = n.get('tags', {}) if n else {}
            if n and nt.get('name') and (m['role'].startswith('stop') or m['role'] == '' and nt.get('railway') in ('stop', 'station', 'halt') or nt.get('public_transport') == 'stop_position'):
                nm = re.sub(r'\s*(站|駅)$', '', nt['name']) if land in ('CN', 'JP', 'HK') else nt['name']
                stops.append((nm, n['lat'], n['lon'], nt.get('name:en', '')))
        ids = []
        for st in stops:
            i = c.station(st[0], st[1], st[2], 't', st[3])
            if i not in ids:
                ids.append(i)
        far = sum(km(c.S[a][1:3], c.S[b][1:3]) for a, b in zip(ids, ids[1:]))
        # Lists of stops that jump about are not in order.
        if len(ids) < 2 or far < least or far > 2.6 * km(c.S[ids[0]][1:3], c.S[ids[-1]][1:3]) + 60:
            continue
        v = osm_speed(land, t.get('ref', '') + name if land == 'CN' else name, service)
        en = t.get('name:en', '')
        if land == 'JP':
            w = re.search('のぞみ|ひかり|こだま|はやぶさ|はやて|やまびこ|つばさ|こまち|とき|かがやき|はくたか|つるぎ|あさま|さくら|みずほ|つばめ|かもめ|はるか|サンダーバード|しらさぎ|成田エクスプレス|北斗|おおぞら|宗谷|ひのとり|しまかぜ|アーバンライナー|ラピート|サザン', name)
            jp = dict(zip('のぞみ ひかり こだま はやぶさ はやて やまびこ つばさ こまち とき かがやき はくたか つるぎ あさま さくら みずほ つばめ かもめ はるか サンダーバード しらさぎ 成田エクスプレス 北斗 おおぞら 宗谷 ひのとり しまかぜ アーバンライナー ラピート サザン'.split(),
                          'Nozomi Hikari Kodama Hayabusa Hayate Yamabiko Tsubasa Komachi Toki Kagayaki Hakutaka Tsurugi Asama Sakura Mizuho Tsubame Kamome Haruka Thunderbird Shirasagi Narita-Express Hokuto Ozora Soya Hinotori Shimakaze Urban-Liner Rapi:t Southern'.split()))
            who = jp[w[0]].replace('-', ' ') if w else 'Shinkansen' if '新幹線' in name else 'Express'
        elif land in ('CN', 'HK'):
            k = (t.get('ref') or name)[:1]
            who = {'G': 'G (high-speed)', 'D': 'D (fast)', 'C': 'C (city to city)'}.get(k, 'Train')
        else:
            m = re.search(r'(?i)frecciarossa|frecciargento|frecciabianca|italo|intercity|crosscountry|eurostar|lner|avanti|gwr|tgv|enterprise|\bEC\b|\bIC\b|\bRJ\b|transpennine|lumo|scotrail|hull trains|grand central', name + ' ' + t.get('operator', ''))
            who = m[0] if m else (t.get('ref') or t.get('operator') or '')[:14]
            who = who.title() if who.islower() or len(who) > 5 and who.isupper() else who
        for q in (ids, ids[::-1]):
            L = lines.setdefault((who, tuple(q)), dict(v=v, n=0, c=colour(t.get('colour', ''), 't')))
            L['n'] += 1
    out = [dict(r=who, n='', k='', c=L['c'], p=[list(p)], v=L['v'], t=0, o=0) for (who, p), L in lines.items()]
    out.sort(key=lambda l: (-l['v'], -len(l['p'][0])))
    write_rail(source, '© OpenStreetMap contributors, ODbL', c, out)


# So that these are found by their English names too.
ENGLISH = {'Firenze': 'Florence', 'Venezia': 'Venice', 'Napoli': 'Naples', 'Roma ': 'Rome ', 'Milano': 'Milan', 'Torino': 'Turin', 'Genova': 'Genoa', 'Padova': 'Padua', 'Siracusa': 'Syracuse', 'Köln': 'Cologne', 'München': 'Munich', 'Nürnberg': 'Nuremberg', 'Hannover': 'Hanover', 'Genève': 'Geneva', 'Luzern': 'Lucerne', 'Sevilla': 'Seville', 'Zaragoza': 'Saragossa', 'Bruxelles': 'Brussels', 'Brussel': 'Brussels', 'Den Haag': 'The Hague', 'Antwerpen': 'Antwerp', 'Gent': 'Ghent', 'Wien': 'Vienna', 'Praha': 'Prague', 'Warszawa': 'Warsaw', 'København': 'Copenhagen', 'Zürich': 'Zurich', 'Lisboa': 'Lisbon', 'Livorno': 'Leghorn', 'Mantova': 'Mantua'}


def merge():
    """All trains between cities in one file, with stations that several
    countries share only once."""
    S, L, near, by, days = [], [], collections.defaultdict(list), [], []
    plain = lambda n: re.sub(r'[^a-z0-9\u0080-\uffff]', '', re.sub(r'(?i)\b(hbf|hauptbahnhof|hb|gare|de|la|ville|centraal|centrale|central|station|railway)\b', '', unicodedata.normalize('NFD', n).lower()))
    # A country's own names come first; the French timetable has French names for all.
    order = ['germany', 'swiss', 'holland', 'spain', 'italy', 'britain', 'japan', 'china', 'hongkong', 'france', 'germanyre']
    for f in sorted(pathlib.Path(sys.argv[2] if len(sys.argv) > 2 else OUT).glob('rail-*.json'), key=lambda f: order.index(f.stem[5:])):
        j = json.load(open(f))
        for x in j['s']:
            x[0] = re.sub(r'\s*-\s*Voie \d+.*$|\s+Hall \d.*$|\s*\(tief\)$', '', x[0])
            if m := re.match(r'([\u3000-\u9fff]+)\s+([A-Z][A-Za-z ]+)$', x[0]):
                x[0] = m[1]
                x[3:] = [m[2]]
            x[0] = x[0].replace(' (superficie)', '')
            if x[0] == 'Hauptbahnhof' and abs(x[1] - 50.97) < .02:
                x[0] = 'Erfurt Hbf'
            for a, b in ENGLISH.items():
                if x[0].startswith(a) and len(x) == 3:
                    x.append(b + x[0][len(a):])
                    break
            if f.stem in ('rail-china', 'rail-hongkong') and len(x) == 3 and re.search('[\u4e00-\u9fff]', x[0]):
                from pypinyin import lazy_pinyin
                w = x[0]
                side = {'东': 'East', '西': 'West', '南': 'South', '北': 'North'}.get(w[-1], '') if len(w) > 2 else ''
                x.append((''.join(lazy_pinyin(w[:-1] if side else w)).capitalize() + ' ' + side).strip())
        for l in j['l']:
            if f.stem == 'rail-france':
                l['r'] = l['r'] if l['r'] in ('Eurostar', 'OUIGO', 'TGV INOUI', 'TGV Lyria') else 'TGV' if l['v'] > 125 or re.match(r'\d+[A-Z]?$', l['r']) and l['v'] > 100 else 'Intercités' if re.match(r'\d', l['r']) else ('TER ' + l['r']).strip().replace('TER TER', 'TER')
            if f.stem == 'rail-italy':
                l['r'] = 'Regionale' if re.match(r'(?i)r[ev]?\b|trenit|\d', l['r']) else l['r']
        to = {}
        for i, s in enumerate(j['s']):
            cell, best = (round(s[1] * 50), round(s[2] * 50)), None
            for a in (-1, 0, 1):
                for b in (-1, 0, 1):
                    for k in near[cell[0] + a, cell[1] + b]:
                        d = km(S[k][1:3], s[1:3])
                        if d < .3 or d < 1.1 and (plain(S[k][0]) == plain(s[0]) or plain(s[0]) and plain(s[0]) in plain(S[k][0])):
                            if best is None or d < best[0]:
                                best = (d, k)
            if best is None:
                S.append(s)
                near[cell].append(len(S) - 1)
                best = (0, len(S) - 1)
            to[i] = best[1]
        for l in j['l']:
            p = [x for x, _ in __import__('itertools').groupby(to[i] for i in l['p'][0])]
            if len(p) > 1:
                L.append({**{k: v for k, v in l.items() if v or k in 'rv'}, 'p': [p]})
        by.append(j['by'])
        days.append(j['d'])
        print(f.stem, len(j['l']), 'ways', len(j['s']), 'stations')
    # What adds no new stretch and no new long way without a change is left out.
    L.sort(key=lambda l: (-l.get('t', 0), -l['v'], -len(l['p'][0])))
    done, ends, keep = set(), collections.Counter(), []
    for l in L:
        p = l['p'][0]
        fast = l['v'] // 45
        e = {(a, b, fast) for a, b in zip(p, p[1:])}
        far = km(S[p[0]][1:3], S[p[-1]][1:3])
        if e - done or far > 160 and ends[p[0], p[-1], fast] < 1:
            keep.append(l)
            done |= e
            ends[p[0], p[-1], fast] += 1
    L = keep
    used = sorted({i for l in L for i in l['p'][0]})
    no = {i: k for k, i in enumerate(used)}
    S = [S[i] for i in used]
    for l in L:
        l['p'] = [[no[i] for i in l['p'][0]]]
        if l.get('n', '') and (re.search('<->', l['n']) or l['n'] == l['r']):
            l.pop('n')
        l.pop('k', None)
    print('places', sum(len(l['p'][0]) for l in L))
    out = dict(d=max(days), by=sorted(set(by)), s=S, l=L)
    (ROOT / 'assets/metro/rail.json').write_text(json.dumps(out, ensure_ascii=False, separators=(',', ':')) + '\n')
    print('all', len(L), 'ways', len(S), 'stations', (ROOT / 'assets/metro/rail.json').stat().st_size)


def take(folder):
    """The freshly read data into the app, but only what is not much smaller
    than what is there: half a timetable must never replace a whole one."""
    folder = pathlib.Path(folder)
    for f in sorted(folder.glob('*.json')):
        old = OUT / f.name
        if f.name.startswith('rail-') or not old.exists():
            continue
        a, b = json.load(open(f)), json.load(open(old))
        if len(a['l']) >= .85 * len(b['l']) and len(a['s']) >= .85 * len(b['s']):
            old.write_text(f.read_text())
            print('new', f.stem)
        else:
            print('KEPT', f.stem, len(a['l']), 'of', len(b['l']))
    if len(list(folder.glob('rail-*.json'))) == len(RAIL) + len(OSM):
        file = ROOT / 'assets/metro/rail.json'
        before = file.read_text()
        sys.argv[1:] = ['merge', str(folder)]
        merge()
        a, b = json.loads(file.read_text()), json.loads(before)
        if len(a['l']) < .85 * len(b['l']) or len(a['s']) < .85 * len(b['s']):
            file.write_text(before)
            print('KEPT the trains between cities')


if __name__ == '__main__':
    if sys.argv[1] == 'take':
        take(sys.argv[2])
        sys.exit()
    if sys.argv[1] == 'merge':
        merge()
    for x in sys.argv[2].split(',') if len(sys.argv) > 2 else []:
        {'city': cities, 'rail': rail, 'osm': osm_rail}.get(sys.argv[1], lambda _: 0)(x)
